import 'package:flutter/material.dart';
import '../auth_services.dart';

class VerifyEmailScreen extends StatefulWidget {
  @override
  _VerifyEmailScreenState createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  final _otpController = TextEditingController();
  final AuthService _authService = AuthService();

  void _verifyOTP(String email, String password) async {
    String otp = _otpController.text;
    bool verified = await _authService.verifyOTP(email, otp);
    if (verified) {
      bool registered = await _authService.register(email, password);
      if (registered) {
        Navigator.pushReplacementNamed(context, '/login');
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Registration failed")),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Invalid OTP")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final args = ModalRoute.of(context)!.settings.arguments as Map;
    String email = args['email'];
    String password = args['password'];

    return Scaffold(
      appBar: AppBar(title: Text("Verify Email")),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          children: [
            Text("Enter OTP sent to $email"),
            TextField(controller: _otpController, decoration: InputDecoration(labelText: "OTP")),
            SizedBox(height: 20),
            ElevatedButton(
              onPressed: () => _verifyOTP(email, password),
              child: Text("Verify & Register"),
            ),
          ],
        ),
      ),
    );
  }
}
