import 'dart:convert';
import 'package:http/http.dart' as http;

class AuthService {
  static const String baseUrl = "http://127.0.0.1:8000/api"; // change for device/production

  // Step 1: Send OTP
  Future<bool> sendEmailOtp(String email) async {
    final url = Uri.parse("$baseUrl/register/sendemailotp/");
    final response = await http.post(url, body: {"email": email});

    if (response.statusCode == 200) {
      return true;
    }
    return false;
  }

  // Step 2: Verify OTP
  Future<bool> verifyEmailOtp(String email, String otp) async {
    final url = Uri.parse("$baseUrl/register/verifyemail/");
    final response = await http.post(url, body: {"email": email, "otp": otp});

    if (response.statusCode == 200) {
      return true;
    }
    return false;
  }

  // Step 3: Register user
  Future<bool> registerUser(String email, String password, String fullName, String phoneNumber) async {
    final url = Uri.parse("$baseUrl/register/");
    final response = await http.post(url, body: {
      "email": email,
      "password": password,
      "full_name": fullName,
      "phone_number": phoneNumber,
    });

    if (response.statusCode == 201) {
      return true;
    }
    return false;
  }

  // Login
  Future<Map<String, dynamic>?> login(String email) async {
    final url = Uri.parse("$baseUrl/login/");
    final response = await http.post(url, body: {"email": email});

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    }
    return null;
  }
}
