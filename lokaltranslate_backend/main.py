import os
import uuid
import shutil
import random
import smtplib
import asyncio
from email.message import EmailMessage
from datetime import datetime, timedelta

import requests
from fastapi import FastAPI, Depends, HTTPException, status, Header, UploadFile, File
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from sqlalchemy.orm import Session
from jose import jwt, JWTError

from database import engine, Base, get_db, SessionLocal
import models
import schemas
import auth_utils

# Bina jadual dalam SQLite secara automatik semasa mula dijalankan
Base.metadata.create_all(bind=engine)

app = FastAPI(title="LokalTranslate Auth & Admin Backend")

# Benarkan Flutter (Chrome/Web/Mobile) pada sebarang port localhost memanggil API ini tanpa ralat CORS
app.add_middleware(
    CORSMiddleware,
    allow_origin_regex=r"http://(localhost|127\.0\.0\.1)(:\d+)?",
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

os.makedirs("static/avatars", exist_ok=True)
app.mount("/static", StaticFiles(directory="static"), name="static")

# ==========================================
# TETAPAN GMAIL SMTP & POLISI 5 TAHUN
# ==========================================
SMTP_SERVER = "smtp-relay.brevo.com"
SMTP_PORT = 587
SENDER_EMAIL = "lokaltranslateadmin@gmail.com" 
SMTP_LOGIN = "e-mel-akaun-brevo-anda@gmail.com"
SENDER_APP_PASSWORD = "kunci-smtp-brevo-anda"

RETENTION_DAYS = 365 * 5        # 5 tahun (1,825 hari)
WARNING_BEFORE_DAYS = 10        # Notis amaran 10 hari sebelum auto-delete


def send_verification_email(to_email: str, code: str):
    print(f"\n[EMAIL PENGESAHAN] Menghantar kod OTP {code} ke {to_email}...\n")

    msg = EmailMessage()
    msg["Subject"] = f"{code} ialah kod pengesahan LokalTranslate anda"
    msg["From"] = f"LokalTranslate <{SENDER_EMAIL}>"
    msg["To"] = to_email

    msg.set_content(
        f"Kod pengesahan anda untuk menukar alamat e-mel di LokalTranslate ialah: {code}\n\n"
        f"Kod ini akan tamat tempoh dalam masa 10 minit. Jika anda tidak meminta pertukaran ini, sila abaikan e-mel ini."
    )

    msg.add_alternative(
        f"""
        <html>
          <body style="font-family: Arial, sans-serif; background-color: #F8F4FF; padding: 24px;">
            <div style="max-width: 480px; margin: auto; background: #FFFFFF; border-radius: 12px; padding: 24px; border: 1px solid #EDE3FF;">
              <h2 style="color: #7652B5; margin-top: 0;">Pengesahan Alamat E-mel</h2>
              <p style="color: #30204F; font-size: 14px;">
                Gunakan kod 6-digit di bawah untuk mengesahkan pertukaran alamat e-mel akaun <strong>LokalTranslate</strong> anda:
              </p>
              <div style="background: #F3ECFF; color: #30204F; font-size: 28px; font-weight: bold; letter-spacing: 6px; text-align: center; padding: 14px; border-radius: 8px; margin: 20px 0;">
                {code}
              </div>
              <p style="color: #666666; font-size: 12px;">
                Kod ini sah selama <strong>10 minit</strong>. Jika anda tidak membuat permintaan ini, sila abaikan e-mel ini.
              </p>
            </div>
          </body>
        </html>
        """,
        subtype="html",
    )

    try:
        with smtplib.SMTP(SMTP_SERVER, SMTP_PORT, timeout=15) as smtp:
            smtp.ehlo()
            smtp.starttls()
            smtp.ehlo()
            smtp.login(SENDER_EMAIL, SENDER_APP_PASSWORD.replace(" ", ""))
            smtp.send_message(msg)
        print(f"[BERJAYA] E-mel pengesahan berjaya dihantar ke {to_email}")
    except Exception as e:
        print(f"[RALAT SMTP] Gagal menghantar e-mel: {e}")
        raise HTTPException(
            status_code=500,
            detail="Gagal menghantar e-mel pengesahan. Sila semak tetapan pelayan e-mel."
        )


def send_password_reset_email(to_email: str, code: str):
    msg = EmailMessage()
    msg["Subject"] = f"{code} ialah kod tetapan semula kata laluan LokalTranslate anda"
    msg["From"] = f"LokalTranslate <{SENDER_EMAIL}>"
    msg["To"] = to_email

    msg.set_content(
        f"Kod pengesahan anda untuk menetapkan semula kata laluan LokalTranslate ialah: {code}\n\n"
        f"Kod ini sah selama 10 minit. Jika anda tidak meminta tetapan semula ini, sila abaikan e-mel ini."
    )

    try:
        with smtplib.SMTP(SMTP_SERVER, SMTP_PORT, timeout=15) as smtp:
            smtp.ehlo()
            smtp.starttls()
            smtp.ehlo()
            smtp.login(SENDER_EMAIL, SENDER_APP_PASSWORD.replace(" ", ""))
            smtp.send_message(msg)
    except Exception as e:
        print(f"[RALAT SMTP] Gagal menghantar e-mel reset: {e}")
        raise HTTPException(
            status_code=500,
            detail="Gagal menghantar e-mel pengesahan. Sila cuba sebentar lagi."
        )


def send_inactivity_warning_email(
    to_email: str,
    full_name: str,
    deletion_date: datetime,
    retention_days: int,
    warning_days_before: int,
):
    formatted_date = deletion_date.strftime("%d %B %Y")
    msg = EmailMessage()
    msg["Subject"] = f"Notis Penting: Akaun LokalTranslate anda akan dipadam dalam masa {warning_days_before} hari"
    msg["From"] = f"LokalTranslate <{SENDER_EMAIL}>"
    msg["To"] = to_email

    msg.set_content(
        f"Hi {full_name},\n\n"
        f"Kami mendapati akaun LokalTranslate anda tidak mempunyai sebarang aktiviti menghampiri tempoh {retention_days} hari.\n"
        f"Akaun anda akan dipadam secara automatik dalam masa {warning_days_before} hari "
        f"(pada {formatted_date}) sekiranya tiada sebarang aktiviti log masuk dilakukan.\n\n"
        f"Untuk mengekalkan akaun anda, sila log masuk semula ke aplikasi LokalTranslate sebelum tarikh tersebut.\n\n"
        f"Terima kasih,\nLokal Translate"
    )

    msg.add_alternative(
        f"""
        <html>
          <body style="font-family: Arial, sans-serif; background-color: #F8F4FF; padding: 24px;">
            <div style="max-width: 520px; margin: auto; background: #FFFFFF; border-radius: 12px; padding: 24px; border: 1px solid #EDE3FF;">
              <h2 style="color: #B54747; margin-top: 0;">Notis Pemadaman Akaun Automatik ({warning_days_before} Hari Lagi)</h2>
              <p style="color: #30204F; font-size: 14px;">Salam <strong>{full_name}</strong>,</p>
              <p style="color: #30204F; font-size: 14px; line-height: 1.5;">
                Akaun <strong>LokalTranslate</strong> anda didapati tidak aktif menghampiri tempoh <strong>{retention_days} hari</strong>.
                Selaras dengan polisi keselamatan dan pengekalan data sistem kami, akaun anda dijadualkan untuk
                <strong>dipadam secara automatik dalam masa {warning_days_before} hari</strong> pada:
              </p>
              <div style="background: #FFF2F2; color: #B54747; font-size: 18px; font-weight: bold; text-align: center; padding: 12px; border-radius: 8px; margin: 18px 0; border: 1px solid #F5C2C2;">
                {formatted_date}
              </div>
              <p style="color: #30204F; font-size: 14px; line-height: 1.5;">
                Jika anda masih ingin mengekalkan akaun ini, sila <strong>log masuk semula</strong> ke aplikasi
                LokalTranslate sebelum tarikh di atas untuk menetapkan semula tempoh aktif akaun anda.
              </p>
              <p style="color: #777777; font-size: 12px; margin-top: 24px;">
                E-mel ini dijana secara automatik oleh sistem LokalTranslate.
              </p>
            </div>
          </body>
        </html>
        """,
        subtype="html",
    )

    try:
        with smtplib.SMTP(SMTP_SERVER, SMTP_PORT, timeout=15) as smtp:
            smtp.ehlo()
            smtp.starttls()
            smtp.ehlo()
            smtp.login(SENDER_EMAIL, SENDER_APP_PASSWORD.replace(" ", ""))
            smtp.send_message(msg)
        print(f"[POLISI RETENSI] E-mel amaran {warning_days_before} hari berjaya dihantar ke {to_email}")
        return True
    except Exception as e:
        print(f"[RALAT SMTP AMARAN] Gagal menghantar e-mel amaran ke {to_email}: {e}")
        return False


def execute_retention_policy(db: Session) -> dict:
    """
    Menyemak semua akaun aktif:
    1. Jika tidak aktif >= 5 tahun (1,825 hari) -> Auto-delete (is_deleted = True)
    2. Jika tidak aktif >= (5 tahun - 10 hari) dan belum diberi amaran -> Hantar e-mel notis 10 hari
    """
    now = datetime.utcnow()
    delete_cutoff = now - timedelta(days=RETENTION_DAYS)
    warning_cutoff = now - timedelta(days=(RETENTION_DAYS - WARNING_BEFORE_DAYS))

    warnings_sent = 0
    auto_deleted = 0

    active_users = db.query(models.User).filter(
        models.User.is_deleted == False,
        models.User.role != "admin"
    ).all()

    for user in active_users:
        last_active = user.last_active_at or user.created_at or now

        # 1. Auto Delete
        if last_active <= delete_cutoff:
            user.is_deleted = True
            auto_deleted += 1
            print(f"[AUTO-DELETE] Akaun {user.email} telah dipadam secara automatik.")

        # 2. Notis Amaran
        elif last_active <= warning_cutoff and user.inactivity_warning_sent_at is None:
            deletion_date = last_active + timedelta(days=retention_days)
            sent = send_inactivity_warning_email(
                user.email,
                user.full_name,
                deletion_date,
                retention_days,
                warning_days_before,
            )
            if sent:
                user.inactivity_warning_sent_at = now
                warnings_sent += 1

    if warnings_sent > 0 or auto_deleted > 0:
        db.commit()

    return {
        "warnings_sent_count": warnings_sent,
        "auto_deleted_count": auto_deleted,
        "checked_at": now,
    }


async def periodic_retention_worker():
    """Tugas latar belakang yang menjalankan semakan polisi 5 tahun setiap 24 jam."""
    while True:
        try:
            db = SessionLocal()
            try:
                execute_retention_policy(db)
            finally:
                db.close()
        except Exception as e:
            print(f"[RALAT WORKER POLISI] {e}")
        await asyncio.sleep(86400)  # Semak setiap 24 jam


@app.on_event("startup")
async def on_startup():
    asyncio.create_task(periodic_retention_worker())


def get_current_user(authorization: str = Header(None), db: Session = Depends(get_db)):
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Token pengesahan tidak sah.")
    token = authorization.split(" ")[1]
    try:
        payload = jwt.decode(token, auth_utils.SECRET_KEY, algorithms=[auth_utils.ALGORITHM])
        sub_value = payload.get("sub")
        email_value = payload.get("email")

        if not sub_value and not email_value:
            raise HTTPException(status_code=401, detail="Token tidak sah.")
    except JWTError:
        raise HTTPException(status_code=401, detail="Sesi tamat tempoh. Sila log masuk semula.")

    user = None
    if email_value:
        user = db.query(models.User).filter(models.User.email == email_value).first()
    if not user and sub_value:
        user = db.query(models.User).filter(
            (models.User.email == sub_value) | (models.User.id == sub_value)
        ).first()

    if user is None:
        raise HTTPException(status_code=404, detail="Pengguna tidak ditemui.")
    if user.is_deleted:
        raise HTTPException(status_code=403, detail="Akaun ini telah dipadam atau dinyahaktifkan.")
    return user


def get_current_admin(current_user: models.User = Depends(get_current_user)):
    if current_user.role != "admin":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Akses ditolak. Hanya pentadbir (Admin) dibenarkan mengakses halaman ini."
        )
    return current_user


# ==========================================
# ENDPOINT UTAMA & PENGESAHAN (AUTH)
# ==========================================

@app.get("/")
def root():
    return {"status": "Pelayan LokalTranslate sedang berjalan dengan baik."}


@app.post("/api/register", response_model=schemas.AuthSuccessResponse, status_code=status.HTTP_201_CREATED)
def register_user(payload: schemas.UserRegisterInput, db: Session = Depends(get_db)):
    existing_user = db.query(models.User).filter(models.User.email == payload.email.lower()).first()
    if existing_user:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Alamat e-mel ini telah pun didaftarkan."
        )

    now = datetime.utcnow()
    new_user = models.User(
        full_name=payload.full_name,
        email=payload.email.lower(),
        password_hash=auth_utils.hash_password(payload.password),
        last_active_at=now,
        created_at=now,
    )

    db.add(new_user)
    db.commit()
    db.refresh(new_user)

    token = auth_utils.create_access_token({"sub": new_user.id, "email": new_user.email})

    return {
        "message": "Pendaftaran akaun berjaya!",
        "access_token": token,
        "user": new_user
    }


@app.post("/api/login", response_model=schemas.AuthSuccessResponse)
def login_user(payload: schemas.UserLoginInput, db: Session = Depends(get_db)):
    user = db.query(models.User).filter(
        models.User.email == payload.email.lower(),
        models.User.is_deleted == False
    ).first()

    if not user or not auth_utils.verify_password(payload.password, user.password_hash):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="E-mel atau kata laluan tidak sah."
        )

    # Kemas kini aktiviti terakhir & reset amaran 10 hari jika pengguna aktif semula
    user.last_active_at = datetime.utcnow()
    user.inactivity_warning_sent_at = None
    db.commit()

    token = auth_utils.create_access_token({"sub": user.id, "email": user.email})

    return {
        "message": "Log masuk berjaya!",
        "access_token": token,
        "user": user
    }


GOOGLE_CLIENT_ID = "417980484611-004r8r13qa89d6eqh7smvd3ncm76hp5m.apps.googleusercontent.com"


@app.post("/api/auth/google")
def google_auth(data: schemas.GoogleAuthRequest, db: Session = Depends(get_db)):
    try:
        resp = requests.get(
            "https://www.googleapis.com/oauth2/v3/userinfo",
            headers={"Authorization": f"Bearer {data.token}"}
        )

        if resp.status_code != 200:
            raise HTTPException(status_code=401, detail="Token Google tidak sah atau tamat tempoh")

        user_info = resp.json()
        email = user_info.get("email")
        name = user_info.get("name", email.split("@")[0])

        if not email:
            raise HTTPException(status_code=400, detail="E-mel tidak ditemui daripada akaun Google")

        user = db.query(models.User).filter(models.User.email == email.lower()).first()
        now = datetime.utcnow()

        if not user:
            user = models.User(
                email=email.lower(),
                full_name=name,
                password_hash=auth_utils.hash_password("GOOGLE_OAUTH_USER"),
                profile_picture_url=user_info.get("picture"),
                is_email_verified=True,
                last_active_at=now,
                created_at=now,
            )
            db.add(user)
            db.commit()
            db.refresh(user)
        else:
            if user.is_deleted:
                raise HTTPException(status_code=403, detail="Akaun ini telah dipadam.")
            user.last_active_at = now
            user.inactivity_warning_sent_at = None
            db.commit()

        access_token = auth_utils.create_access_token(data={"sub": user.id, "email": user.email})

        return {
            "access_token": access_token,
            "token_type": "bearer",
            "message": f"Selamat datang, {user.full_name}!",
            "user": {
                "id": user.id,
                "full_name": user.full_name,
                "email": user.email,
                "role": user.role,
                "profile_picture_url": user.profile_picture_url
            }
        }

    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=400, detail=f"Ralat pengesahan: {str(e)}")


@app.post("/api/auth/forgot-password")
def forgot_password(request: schemas.ForgotPasswordRequest, db: Session = Depends(get_db)):
    user = db.query(models.User).filter(
        models.User.email == request.email.lower(),
        models.User.is_deleted == False
    ).first()

    if not user:
        return {"message": "Jika e-mel tersebut berdaftar, kod pengesahan 6-digit telah dihantar."}

    otp_code = f"{random.randint(100000, 999999)}"
    user.reset_password_code = otp_code
    user.reset_code_expires_at = datetime.utcnow() + timedelta(minutes=10)
    db.commit()

    send_password_reset_email(user.email, otp_code)
    return {"message": "Kod pengesahan 6-digit telah dihantar ke e-mel anda."}


@app.post("/api/auth/reset-password")
def reset_password(request: schemas.ResetPasswordRequest, db: Session = Depends(get_db)):
    user = db.query(models.User).filter(
        models.User.email == request.email.lower(),
        models.User.is_deleted == False
    ).first()

    if not user or not user.reset_password_code:
        raise HTTPException(status_code=400, detail="Permintaan tetapan semula tidak sah atau tidak wujud.")

    if datetime.utcnow() > user.reset_code_expires_at:
        raise HTTPException(status_code=400, detail="Kod pengesahan telah tamat tempoh. Sila minta kod baharu.")

    if request.code.strip() != user.reset_password_code:
        raise HTTPException(status_code=400, detail="Kod pengesahan tidak tepat.")

    if len(request.new_password.strip()) < 6:
        raise HTTPException(status_code=400, detail="Kata laluan baharu mestilah sekurang-kurangnya 6 aksara.")

    user.password_hash = auth_utils.hash_password(request.new_password.strip())
    user.reset_password_code = None
    user.reset_code_expires_at = None
    user.last_active_at = datetime.utcnow()
    user.inactivity_warning_sent_at = None
    db.commit()

    return {"message": "Kata laluan berjaya ditetapkan semula! Sila log masuk dengan kata laluan baharu."}


# ==========================================
# ENDPOINT EDIT PROFILE LENGKAP (/api/users/me)
# ==========================================

@app.get("/api/users/me", response_model=schemas.UserProfileResponse)
def get_my_profile(
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    current_user.last_active_at = datetime.utcnow()
    current_user.inactivity_warning_sent_at = None
    db.commit()
    db.refresh(current_user)
    return current_user


@app.put("/api/users/me", response_model=schemas.UserProfileResponse)
def update_my_profile(
    payload: schemas.UpdateProfileRequest,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    current_user.full_name = payload.full_name.strip()
    current_user.last_active_at = datetime.utcnow()
    db.commit()
    db.refresh(current_user)
    return current_user


@app.post("/api/users/me/avatar", response_model=schemas.UserProfileResponse)
async def upload_avatar(
    file: UploadFile = File(...),
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    allowed_types = ["image/jpeg", "image/png", "image/webp"]
    if file.content_type not in allowed_types:
        raise HTTPException(
            status_code=400,
            detail="Format fail tidak disokong. Sila muat naik imej JPG, PNG, atau WEBP."
        )

    if current_user.profile_picture_url and "/static/avatars/" in current_user.profile_picture_url:
        old_filename = current_user.profile_picture_url.split("/static/avatars/")[-1]
        old_path = os.path.join("static", "avatars", old_filename)
        if os.path.exists(old_path):
            os.remove(old_path)

    ext = os.path.splitext(file.filename)[1] or ".jpg"
    new_filename = f"user_{current_user.id}_{uuid.uuid4().hex[:8]}{ext}"
    file_path = os.path.join("static", "avatars", new_filename)

    with open(file_path, "wb") as buffer:
        shutil.copyfileobj(file.file, buffer)

    current_user.profile_picture_url = f"http://127.0.0.1:8000/static/avatars/{new_filename}"
    current_user.last_active_at = datetime.utcnow()
    db.commit()
    db.refresh(current_user)
    return current_user


@app.put("/api/users/me/change-password")
def change_password(
    payload: schemas.ChangePasswordRequest,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    if not current_user.password_hash:
        raise HTTPException(
            status_code=400,
            detail="Akaun ini menggunakan log masuk Google dan tidak mempunyai kata laluan tempatan."
        )

    if not auth_utils.verify_password(payload.current_password, current_user.password_hash):
        raise HTTPException(status_code=400, detail="Kata laluan semasa tidak tepat.")

    if payload.current_password == payload.new_password:
        raise HTTPException(status_code=400, detail="Kata laluan baharu mestilah berbeza daripada kata laluan lama.")

    current_user.password_hash = auth_utils.hash_password(payload.new_password)
    current_user.last_active_at = datetime.utcnow()
    db.commit()
    return {"message": "Kata laluan berjaya dikemas kini."}


@app.post("/api/users/me/request-email-change")
def request_email_change(
    payload: schemas.RequestEmailChangeSchema,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    if current_user.password_hash and not auth_utils.verify_password(payload.current_password, current_user.password_hash):
        raise HTTPException(status_code=400, detail="Kata laluan semasa tidak tepat.")

    existing_user = db.query(models.User).filter(models.User.email == payload.new_email).first()
    if existing_user:
        raise HTTPException(status_code=400, detail="Alamat e-mel ini telah digunakan oleh akaun lain.")

    otp = f"{random.randint(100000, 999999)}"
    current_user.pending_email = payload.new_email
    current_user.email_verification_code = otp
    current_user.email_code_expires_at = datetime.utcnow() + timedelta(minutes=15)
    db.commit()

    send_verification_email(payload.new_email, otp)
    return {"message": "Kod pengesahan 6-digit telah dihantar ke e-mel baharu anda."}


@app.post("/api/users/me/confirm-email-change", response_model=schemas.UserProfileResponse)
def confirm_email_change(
    payload: schemas.ConfirmEmailChangeSchema,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    if not current_user.pending_email or not current_user.email_verification_code:
        raise HTTPException(status_code=400, detail="Tiada permintaan penukaran e-mel yang aktif.")

    if current_user.email_code_expires_at and datetime.utcnow() > current_user.email_code_expires_at:
        raise HTTPException(status_code=400, detail="Kod pengesahan telah tamat tempoh.")

    if current_user.email_verification_code != payload.otp_code:
        raise HTTPException(status_code=400, detail="Kod pengesahan tidak sah.")

    current_user.email = current_user.pending_email
    current_user.is_email_verified = True
    current_user.pending_email = None
    current_user.email_verification_code = None
    current_user.email_code_expires_at = None
    current_user.last_active_at = datetime.utcnow()
    db.commit()
    db.refresh(current_user)
    return current_user


@app.delete("/api/users/me")
def delete_my_account(
    payload: schemas.DeleteAccountRequest,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    if current_user.password_hash and not auth_utils.verify_password(payload.password, current_user.password_hash):
        raise HTTPException(status_code=400, detail="Kata laluan pengesahan tidak tepat.")

    current_user.is_deleted = True
    db.commit()
    return {"message": "Akaun anda telah berjaya dinyahaktifkan."}


# ==========================================
# ENDPOINT ADMIN DASHBOARD & POLISI 5 TAHUN (SPRINT 2)
# ==========================================

@app.get("/api/admin/dashboard", response_model=schemas.AdminDashboardResponse)
def get_admin_dashboard(
    db: Session = Depends(get_db),
    admin_user: models.User = Depends(get_current_admin)
):
    policy = get_or_create_policy(db)
    retention_days = policy.retention_days
    warning_days_before = policy.warning_days_before

    now = datetime.utcnow()
    all_users = db.query(models.User).order_by(models.User.created_at.desc()).all()

    total_created = len(all_users)
    active_count = 0
    warning_count = 0
    deleted_count = 0
    user_records = []

    for u in all_users:
        last_active = u.last_active_at or u.created_at or now
        days_inactive = max(0, (now - last_active).days)
        days_remaining = max(0, retention_days - days_inactive)

        if u.is_deleted:
            status_label = "deleted"
            deleted_count += 1
        elif days_inactive >= (retention_days - warning_days_before):
            status_label = "warning_10_days"
            warning_count += 1
            active_count += 1
        else:
            status_label = "active"
            active_count += 1

        user_records.append(
            schemas.AdminUserRecord(
                id=u.id,
                full_name=u.full_name,
                email=u.email,
                role=u.role or "user",
                is_email_verified=bool(u.is_email_verified),
                is_deleted=bool(u.is_deleted),
                created_at=u.created_at or now,
                last_active_at=last_active,
                inactivity_warning_sent_at=u.inactivity_warning_sent_at,
                days_inactive=days_inactive,
                days_until_auto_delete=days_remaining,
                account_status=status_label,
            )
        )

    return schemas.AdminDashboardResponse(
        stats=schemas.AdminStatsSummary(
            total_accounts_created=total_created,
            active_accounts=active_count,
            warning_10_days_accounts=warning_count,
            deleted_accounts=deleted_count,
        ),
        users=user_records,
    )


@app.post("/api/admin/run-retention-check", response_model=schemas.RetentionPolicyResult)
def trigger_retention_check(
    db: Session = Depends(get_db),
    admin_user: models.User = Depends(get_current_admin)
):
    result = execute_retention_policy(db)
    return schemas.RetentionPolicyResult(
        message="Semakan polisi ketidakaktifan 5 tahun dan notis amaran 10 hari selesai dijalankan.",
        warnings_sent_count=result["warnings_sent_count"],
        auto_deleted_count=result["auto_deleted_count"],
        checked_at=result["checked_at"],
    )


@app.post("/api/admin/simulate-inactivity/{user_id}")
def simulate_user_inactivity(
    user_id: str,
    days_inactive: int = 1815,
    db: Session = Depends(get_db),
    admin_user: models.User = Depends(get_current_admin)
):
    """
    Endpoint khas untuk tujuan ujian/demo:
    - days_inactive=1815 (5 tahun - 10 hari) -> Menguji penghantaran e-mel amaran 10 hari
    - days_inactive=1826 (lebih 5 tahun) -> Menguji auto-delete akaun
    """
    target_user = db.query(models.User).filter(models.User.id == user_id).first()
    if not target_user:
        raise HTTPException(status_code=404, detail="Pengguna tidak ditemui.")
    if target_user.role == "admin":
        raise HTTPException(status_code=400, detail="Akaun pentadbir tidak boleh disimulasikan untuk pemadaman.")

    target_user.last_active_at = datetime.utcnow() - timedelta(days=days_inactive)
    target_user.inactivity_warning_sent_at = None
    target_user.is_deleted = False
    db.commit()

    result = execute_retention_policy(db)
    return {
        "message": f"Simulasi {days_inactive} hari tidak aktif dijalankan untuk {target_user.email}.",
        "warnings_sent_count": result["warnings_sent_count"],
        "auto_deleted_count": result["auto_deleted_count"],
    }

def get_or_create_policy(db: Session) -> models.RetentionPolicy:
    policy = db.query(models.RetentionPolicy).filter(models.RetentionPolicy.id == 1).first()
    if not policy:
        policy = models.RetentionPolicy(id=1, retention_days=1825, warning_days_before=10)
        db.add(policy)
        db.commit()
        db.refresh(policy)
    return policy


@app.get("/api/admin/policy", response_model=schemas.RetentionPolicyResponse)
def get_retention_policy(
    db: Session = Depends(get_db),
    current_admin: models.User = Depends(get_current_admin),
):
    return get_or_create_policy(db)


@app.put("/api/admin/policy", response_model=schemas.RetentionPolicyResponse)
def update_retention_policy(
    payload: schemas.RetentionPolicyUpdate,
    db: Session = Depends(get_db),
    current_admin: models.User = Depends(get_current_admin),
):
    if payload.retention_days < 1:
        raise HTTPException(status_code=400, detail="Tempoh pemadaman mestilah sekurang-kurangnya 1 hari.")
    if payload.warning_days_before < 1 or payload.warning_days_before >= payload.retention_days:
        raise HTTPException(
            status_code=400,
            detail="Tempoh peringatan mestilah sekurang-kurangnya 1 hari dan kurang daripada tempoh pemadaman.",
        )

    policy = get_or_create_policy(db)
    policy.retention_days = payload.retention_days
    policy.warning_days_before = payload.warning_days_before
    db.commit()
    db.refresh(policy)

    # Terus jalankan semakan retensi dan hantar e-mel jika ada akaun yang layak
    execute_retention_policy(db)

    return policy