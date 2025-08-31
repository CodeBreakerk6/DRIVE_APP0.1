from django.shortcuts import render
from rest_framework.decorators import api_view
from rest_framework import status
from rest_framework_simplejwt.tokens import RefreshToken
from django.contrib.auth import get_user_model
from django.core.cache import cache
from random import randint
import traceback

from .serializers import CustomUserModelSerializer
from .utils import create_response, send_mail_worker, verifyFirebaseToken

User = get_user_model()


# -------------------- LOGIN --------------------
@api_view(['POST'])
def loginUser(request):
    """Login user and return JWT access token"""
    email = request.data.get("email")
    password = request.data.get("password")

    if not email or not password:
        return create_response(
            False,
            message="Email and Password are required",
            http_status=status.HTTP_400_BAD_REQUEST
        )

    try:
        user = User.objects.get(email=email)
        if not user.check_password(password):
            return create_response(
                False,
                message="Invalid credentials",
                http_status=status.HTTP_401_UNAUTHORIZED
            )

        token = RefreshToken.for_user(user)
        return create_response(
            True,
            message="Login successful",
            data={
                "access_token": str(token.access_token),
                "refresh_token": str(token),
                "user": CustomUserModelSerializer(user).data
            },
            http_status=status.HTTP_200_OK
        )
    except User.DoesNotExist:
        return create_response(
            False,
            message="User not found",
            http_status=status.HTTP_404_NOT_FOUND
        )


# -------------------- REGISTER --------------------
@api_view(['POST'])
def registerUser(request):
    """Register a new user (requires email + phone OTP verification)"""
    email = request.data.get("email")
    password = request.data.get("password")
    phone_number = request.data.get("phone_number")
    full_name = request.data.get("full_name")

    if not all([email, password, phone_number, full_name]):
        return create_response(
            False,
            message="All fields are required",
            http_status=status.HTTP_400_BAD_REQUEST
        )

    if User.objects.filter(email=email).exists():
        return create_response(
            False,
            message="Email already exists",
            http_status=status.HTTP_409_CONFLICT
        )

    if User.objects.filter(phone_number=phone_number).exists():
        return create_response(
            False,
            message="Phone number already exists",
            http_status=status.HTTP_409_CONFLICT
        )

    is_email_verified = cache.get(f"verified_{email}", False)
    is_phone_verified = cache.get(f"verified_{phone_number}", False)

    if not is_email_verified:
        return create_response(
            False,
            message="User email not verified",
            http_status=status.HTTP_400_BAD_REQUEST
        )

    if not is_phone_verified:
        return create_response(
            False,
            message="User phone number not verified",
            http_status=status.HTTP_400_BAD_REQUEST
        )

    try:
        user = User.objects.create_user(
            email=email,
            password=password,
            full_name=full_name,
            phone_number=phone_number,
            is_email_verified=True,
            is_phone_verified=True
        )
        user_data = CustomUserModelSerializer(user).data

        # cleanup cache
        cache.delete(f"verified_{email}")
        cache.delete(f"verified_{phone_number}")

        return create_response(
            True,
            message="Successfully registered",
            data={"user": user_data},
            http_status=status.HTTP_201_CREATED
        )

    except Exception as e:
        return create_response(
            False,
            message=f"Failed to create user: {str(e)}",
            http_status=status.HTTP_500_INTERNAL_SERVER_ERROR
        )


# -------------------- GENERATE EMAIL OTP --------------------
@api_view(['POST'])
def generateOTP(request):
    """Generate and send OTP to user email"""
    try:
        email = request.data.get("email")
        if not email:
            return create_response(
                False,
                message="Email is required",
                http_status=status.HTTP_400_BAD_REQUEST
            )

        otp = randint(100000, 999999)
        cache.set(f"otp_{email}", otp, 3600)  # expires in 1 hour

        send_mail_worker.delay("OTP Verification", f"Your OTP is {otp}", [email])

        return create_response(
            True,
            message="OTP sent successfully",
            http_status=status.HTTP_200_OK
        )
    except Exception as e:
        traceback.print_exc()
        return create_response(
            False,
            message=str(e),
            http_status=status.HTTP_500_INTERNAL_SERVER_ERROR
        )


# -------------------- VERIFY EMAIL OTP --------------------
@api_view(['POST'])
def verifyOTP(request):
    """Verify the OTP sent to user's email"""
    email = request.data.get("email")
    otp = request.data.get("otp")

    if not email or not otp:
        return create_response(
            False,
            message="Email and OTP are required",
            http_status=status.HTTP_400_BAD_REQUEST
        )

    cached_otp = cache.get(f"otp_{email}")

    if not cached_otp:
        return create_response(
            False,
            message="OTP expired or not found",
            http_status=status.HTTP_400_BAD_REQUEST
        )

    if str(cached_otp) != str(otp):
        return create_response(
            False,
            message="Invalid OTP",
            http_status=status.HTTP_400_BAD_REQUEST
        )

    # OTP verified → mark email as verified
    cache.delete(f"otp_{email}")
    cache.set(f"verified_{email}", True, 3600)

    return create_response(
        True,
        message="Email verified successfully",
        http_status=status.HTTP_200_OK
    )


# -------------------- VERIFY PHONE NUMBER (Firebase OTP) --------------------
@api_view(['POST'])
def verifySMSOtp(request):
    """Verify phone number using Firebase token"""
    token = request.data.get("token")

    if not token:
        return create_response(
            False,
            message="Firebase token is required",
            http_status=status.HTTP_400_BAD_REQUEST
        )

    results = verifyFirebaseToken(token)

    if not results.get("success"):
        return create_response(
            False,
            message="Invalid Firebase token",
            http_status=status.HTTP_400_BAD_REQUEST
        )

    phone_number = results["data"].get("phone_number")

    if not phone_number:
        return create_response(
            False,
            message="Phone number missing in Firebase token",
            http_status=status.HTTP_400_BAD_REQUEST
        )

    if User.objects.filter(phone_number=phone_number).exists():
        return create_response(
            False,
            message="User already exists with this phone number",
            http_status=status.HTTP_409_CONFLICT
        )

    cache.set(f"verified_{phone_number}", True, 3600)

    return create_response(
        True,
        message="Phone number verified successfully",
        data={"phone_number": phone_number},
        http_status=status.HTTP_200_OK
    )
