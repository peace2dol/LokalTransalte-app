import uuid
from datetime import datetime
from sqlalchemy import Column, String, Boolean, DateTime, Integer
from database import Base

class User(Base):
    __tablename__ = "users"

    id = Column(String, primary_key=True, default=lambda: str(uuid.uuid4()))
    full_name = Column(String, nullable=False)
    email = Column(String, unique=True, index=True, nullable=False)
    password_hash = Column(String, nullable=False)
    profile_picture_url = Column(String, nullable=True)
    role = Column(String, default="user")  # 'user' atau 'admin'
    is_email_verified = Column(Boolean, default=False)
    pending_email = Column(String, nullable=True)
    email_verification_code = Column(String, nullable=True)
    email_code_expires_at = Column(DateTime, nullable=True)
    reset_password_code = Column(String, nullable=True)
    reset_code_expires_at = Column(DateTime, nullable=True)

    # Penjejak aktiviti untuk keperluan automasi 5 tahun
    last_active_at = Column(DateTime, default=datetime.utcnow, nullable=False)
    inactivity_warning_sent_at = Column(DateTime, nullable=True)
    is_deleted = Column(Boolean, default=False)
    created_at = Column(DateTime, default=datetime.utcnow, nullable=False)

class RetentionPolicy(Base):
    __tablename__ = "retention_policies"

    id = Column(Integer, primary_key=True, index=True, default=1)
    retention_days = Column(Integer, default=1825, nullable=False)
    warning_days_before = Column(Integer, default=10, nullable=False)