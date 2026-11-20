from pydantic import BaseModel, EmailStr, Field
from typing import Optional, List
from datetime import datetime


class UserProfileResponse(BaseModel):
    id: str
    full_name: str
    email: str
    profile_picture_url: Optional[str] = None
    role: Optional[str] = "user"
    is_email_verified: Optional[bool] = False
    pending_email: Optional[str] = None
    created_at: Optional[datetime] = None

    class Config:
        from_attributes = True


class UpdateProfileRequest(BaseModel):
    full_name: str = Field(..., min_length=2, max_length=100)


class ChangePasswordRequest(BaseModel):
    current_password: str
    new_password: str = Field(..., min_length=8)


class RequestEmailChangeSchema(BaseModel):
    new_email: EmailStr
    current_password: str


class ConfirmEmailChangeSchema(BaseModel):
    otp_code: str = Field(..., min_length=6, max_length=6)


class DeleteAccountRequest(BaseModel):
    password: str


class UserRegisterInput(BaseModel):
    full_name: str
    email: EmailStr
    password: str


class UserLoginInput(BaseModel):
    email: EmailStr
    password: str


class UserResponse(BaseModel):
    id: str
    full_name: str
    email: str
    role: str
    is_email_verified: bool
    created_at: datetime

    class Config:
        from_attributes = True


class AuthSuccessResponse(BaseModel):
    message: str
    access_token: str
    user: UserResponse


class GoogleAuthRequest(BaseModel):
    token: str


class ProfileUpdateRequest(BaseModel):
    full_name: str
    new_email: Optional[EmailStr] = None


class VerifyEmailChangeRequest(BaseModel):
    code: str


class ForgotPasswordRequest(BaseModel):
    email: EmailStr


class ResetPasswordRequest(BaseModel):
    email: EmailStr
    code: str
    new_password: str


# ==========================================
# SKEMA ADMIN DASHBOARD (SPRINT 2)
# ==========================================

class AdminUserRecord(BaseModel):
    id: str
    full_name: str
    email: str
    role: str
    is_email_verified: bool
    is_deleted: bool
    created_at: datetime
    last_active_at: datetime
    inactivity_warning_sent_at: Optional[datetime] = None
    days_inactive: int
    days_until_auto_delete: int
    account_status: str  # "active", "warning_10_days", "deleted"

    class Config:
        from_attributes = True


class AdminStatsSummary(BaseModel):
    total_accounts_created: int
    active_accounts: int
    warning_10_days_accounts: int
    deleted_accounts: int


class AdminDashboardResponse(BaseModel):
    stats: AdminStatsSummary
    users: List[AdminUserRecord]


class RetentionPolicyResult(BaseModel):
    message: str
    warnings_sent_count: int
    auto_deleted_count: int
    checked_at: datetime

class RetentionPolicyUpdate(BaseModel):
    retention_days: int
    warning_days_before: int


class RetentionPolicyResponse(BaseModel):
    retention_days: int
    warning_days_before: int

class Config:
    from_attributes = True