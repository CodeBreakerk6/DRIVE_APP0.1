from rest_framework.response import Response
from rest_framework import status
from celery import shared_task
from django.core.mail import send_mail
from django.conf import settings
from dotenv import load_dotenv
import firebase_admin
import os

# Load environment variables
load_dotenv()

# ----------------------------
# Standardized API Response
# ----------------------------
def create_response(success, message=None, data=None, http_status=status.HTTP_200_OK):
    return Response({
        "status": "success" if success else "error",
        "message": message,
        "data": data
    }, status=http_status)

# ----------------------------
# Celery Email Task
# ----------------------------
@shared_task
def send_mail_worker(subject, message, recipient_list):
    """
    Background task to send emails asynchronously using Celery.
    Returns a serializable dict (not a DRF Response).
    """
    try:
        send_mail(
            subject,
            message,
            settings.EMAIL_HOST_USER,
            recipient_list,
            fail_silently=False,
        )
        return {"success": True, "message": "Email sent successfully"}
    except Exception as e:
        return {"success": False, "error": str(e)}


# ----------------------------
# Firebase Token Verification
# ----------------------------
def verifyFirebaseToken(token):
    """
    Verifies Firebase ID token and extracts user details.
    Returns a plain dict that can be safely serialized.
    """
    try:
        decoded_token = firebase_admin.auth.verify_id_token(token)
        return {
            "success": True,
            "data": {
                "uid": decoded_token.get("uid"),
                "phone_number": decoded_token.get("phone_number"),
            },
        }
    except Exception:
        return {"success": False, "message": "Invalid Firebase token"}
