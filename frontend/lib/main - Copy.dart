// lib/main.dart
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

/// =============================
/// CONFIG
/// =============================

const bool ENABLE_LOGIN = false;

/// Detect localhost properly (Android emulator vs iOS/simulator/desktop).
String get baseUrl {
  if (Platform.isAndroid) return 'http://10.0.2.2:8000/api';
  return 'http://127.0.0.1:8000/api';
}

/// API paths (keep these in sync with your Django urls)
class ApiPaths {
  static const sendEmailOtp = '/register/sendemailotp/';
  static const verifyEmailOtp = '/register/verifyemail/';
  static const register = '/register/';
  static const login = '/login/'; // only if you add it to urls.py
}

/// Structured API result container
class ApiResult {
  final bool ok;
  final String message;
  final dynamic data;
  final int status;

  ApiResult({
    required this.ok,
    required this.message,
    this.data,
    required this.status,
  });

  @override
  String toString() => 'ApiResult(ok: $ok, status: $status, message: $message, data: $data)';
}

/// Very small API client using http
class ApiService {
  final _headers = const {'Content-Type': 'application/json'};

  Uri _u(String path) => Uri.parse('$baseUrl$path');

  Future<ApiResult> post(String path, Map<String, dynamic> body) async {
    try {
      final res = await http
          .post(_u(path), headers: _headers, body: jsonEncode(body))
          .timeout(const Duration(seconds: 20));

      dynamic decoded;
      try {
        decoded = jsonDecode(res.body);
      } catch (_) {
        decoded = {'message': res.body};
      }

      String msg = '';
      if (decoded is Map && decoded['message'] != null) {
        msg = decoded['message'].toString();
      } else if (decoded is Map && decoded['detail'] != null) {
        msg = decoded['detail'].toString();
      } else {
        msg = 'HTTP ${res.statusCode}';
      }

      final ok = res.statusCode >= 200 && res.statusCode < 300;
      return ApiResult(ok: ok, message: msg, data: decoded, status: res.statusCode);
    } catch (e) {
      return ApiResult(ok: false, message: 'Network error: $e', status: -1);
    }
  }

  Future<ApiResult> sendEmailOtp(String email) => post(ApiPaths.sendEmailOtp, {'email': email});

  Future<ApiResult> verifyEmailOtp(String email, String otp) =>
      post(ApiPaths.verifyEmailOtp, {'email': email, 'otp': otp});

  /// NOTE: This register does NOT include phone_number. Backend must accept registration without phone.
  Future<ApiResult> registerUser({
    required String email,
    required String password,
    required String fullName,
  }) =>
      post(ApiPaths.register, {
        'email': email,
        'password': password,
        'full_name': fullName,
      });

  Future<ApiResult> login(String email) => post(ApiPaths.login, {'email': email});
}

/// Simple snackbar helper
void showSnack(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}

/// =============================
/// APP ENTRY
/// =============================
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Django Auth Flow',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
        ),
      ),
      home: const EmailOtpScreen(),
    );
  }
}

/// =============================
/// EMAIL OTP SCREEN
/// =============================
class EmailOtpScreen extends StatefulWidget {
  const EmailOtpScreen({super.key});

  @override
  State<EmailOtpScreen> createState() => _EmailOtpScreenState();
}

class _EmailOtpScreenState extends State<EmailOtpScreen> {
  final _api = ApiService();
  final _emailCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  bool _sending = false;
  bool _verifying = false;
  bool _otpSent = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty) {
      showSnack(context, 'Please enter your email');
      return;
    }
    setState(() => _sending = true);
    final res = await _api.sendEmailOtp(email);
    setState(() {
      _sending = false;
      _otpSent = res.ok || res.status == 201; // treat 201 Created as success too
    });
    showSnack(context, res.message);
  }

  Future<void> _verifyOtp() async {
    final email = _emailCtrl.text.trim();
    final otp = _otpCtrl.text.trim();
    if (email.isEmpty || otp.isEmpty) {
      showSnack(context, 'Email and OTP are required');
      return;
    }
    setState(() => _verifying = true);
    final res = await _api.verifyEmailOtp(email, otp);
    setState(() => _verifying = false);
    if (res.ok) {
      showSnack(context, 'Email verified! Continue to Register.');
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => RegisterScreen(prefilledEmail: email),
        ),
      );
    } else {
      showSnack(context, res.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Email Verification')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _sending ? null : _sendOtp,
                    child: _sending
                        ? const SizedBox(
                            height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Send OTP'),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _otpCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Enter OTP'),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonal(
                    onPressed: (!_otpSent || _verifying) ? null : _verifyOtp,
                    child: _verifying
                        ? const SizedBox(
                            height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Verify OTP'),
                  ),
                ),
                const SizedBox(height: 16),
                if (ENABLE_LOGIN)
                  TextButton(
                    onPressed: () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
                    },
                    child: const Text('Already have an account? Login'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// =============================
/// REGISTER SCREEN (NO PHONE)
/// =============================
class RegisterScreen extends StatefulWidget {
  final String prefilledEmail;
  const RegisterScreen({super.key, required this.prefilledEmail});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _api = ApiService();

  final _fullNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  bool _registering = false;

  @override
  void initState() {
    super.initState();
    _emailCtrl.text = widget.prefilledEmail;
  }

  @override
  void dispose() {
    _fullNameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    final fullName = _fullNameCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text.trim();

    if (fullName.isEmpty || email.isEmpty || password.isEmpty) {
      showSnack(context, 'All fields are required');
      return;
    }

    setState(() => _registering = true);
    final res = await _api.registerUser(
      email: email,
      password: password,
      fullName: fullName,
    );
    setState(() => _registering = false);

    if (res.ok) {
      showSnack(context, 'Registered successfully!');
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => SuccessScreen(payload: res.data)),
        (_) => false,
      );
    } else {
      showSnack(context, res.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Register')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            TextField(controller: _fullNameCtrl, decoration: const InputDecoration(labelText: 'Full Name')),
            const SizedBox(height: 12),
            TextField(controller: _emailCtrl, readOnly: true, decoration: const InputDecoration(labelText: 'Email')),
            const SizedBox(height: 12),
            TextField(controller: _passwordCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Password')),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _registering ? null : _register,
                child: _registering
                    ? const SizedBox(
                        height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Create Account'),
              ),
            ),
            const SizedBox(height: 12),
            if (ENABLE_LOGIN)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Have an account?'),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
                    },
                    child: const Text('Login'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// =============================
/// SUCCESS SCREEN
/// =============================
class SuccessScreen extends StatelessWidget {
  final dynamic payload;
  const SuccessScreen({super.key, this.payload});

  @override
  Widget build(BuildContext context) {
    final pretty = const JsonEncoder.withIndent('  ').convert(payload);
    return Scaffold(
      appBar: AppBar(title: const Text('Success')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: SelectableText(pretty),
      ),
    );
  }
}

/// =============================
/// OPTIONAL LOGIN (if you enable /login/ on backend)
/// =============================
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _api = ApiService();
  final _emailCtrl = TextEditingController();
  bool _loading = false;
  Map<String, dynamic>? _result;

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty) {
      showSnack(context, 'Email is required');
      return;
    }
    setState(() => _loading = true);
    final res = await _api.login(email);
    setState(() {
      _loading = false;
      _result = {
        'ok': res.ok,
        'status': res.status,
        'message': res.message,
        'data': res.data,
      };
    });
    showSnack(context, res.message);
  }

  @override
  Widget build(BuildContext context) {
    final jsonPretty = _result == null ? '' : const JsonEncoder.withIndent('  ').convert(_result);
    return Scaffold(
      appBar: AppBar(title: const Text('Login')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _loading ? null : _login,
                    child: _loading
                        ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Login'),
                  ),
                ),
                const SizedBox(height: 16),
                if (jsonPretty.isNotEmpty)
                  Expanded(child: SingleChildScrollView(child: SelectableText(jsonPretty))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
