import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'; 
import 'package:go_router/go_router.dart'; 
import 'package:shared_preferences/shared_preferences.dart';

import '../services/auth_service.dart';
import '../services/notification_service.dart'; 
import '../services/socket_service.dart'; 
import '../services/biometric_service.dart'; 
import 'register_screen.dart';
import 'forgot_password_screen.dart';

class LoginScreen extends StatefulWidget {
  final Map<String, dynamic>? pendingNavigation;

  const LoginScreen({super.key, this.pendingNavigation});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final AuthService _authService = AuthService();
  final BiometricService _biometricService = BiometricService(); 
  
  bool _isEmailLoading = false;
  bool _obscurePassword = true; 
  bool _canCheckBiometrics = false;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _checkBiometrics();
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _checkBiometrics() async {
    bool available = await _biometricService.isBiometricAvailable;
    if (mounted) setState(() => _canCheckBiometrics = available);
  }

  // ✅ Centralized error sanitizer for both returned messages and thrown exceptions
  String _getFriendlyErrorMessage(String error) {
    String rawError = error.toLowerCase();
    
    if (rawError.contains('failed to fetch') || 
        rawError.contains('xmlhttprequest') || 
        rawError.contains('socketexception') ||
        rawError.contains('connection refused') ||
        rawError.contains('status 503') ||
        rawError.contains('status 502') ||
        rawError.contains('status 500') ||
        rawError.contains('clientexception')) {
      return "Service is currently unavailable. Please try again later.";
    }
    
    return error.replaceAll(RegExp(r'^Exception:\s*'), '');
  }

  void _showBiometricOptInDialog(
      Map<String, dynamic> user, String email, String password) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text("Enable Biometric Login?"),
          content: const Text(
              "Would you like to use FaceID/Fingerprint for faster access next time?"),
          actions: [
            TextButton(
              onPressed: () async {
                final prefs = await SharedPreferences.getInstance();
                await prefs.setBool('biometric_opt_in_dismissed', true);
                if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                if (mounted) _handleLoginSuccess(user);
              },
              child: const Text("SKIP"),
            ),
            ElevatedButton(
              onPressed: () async {
                await _authService.enableBiometrics(email, password);
                if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                if (mounted) _handleLoginSuccess(user);
              },
              child: const Text("ENABLE"),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleBiometricLogin() async {
    bool hasConsent = await _authService.isBiometricEnabled();
    if (!mounted) return;
    if (!hasConsent) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text(
                "Please log in with your password once to enable Biometrics.")),
      );
      return;
    }

    bool authenticated = await _biometricService.authenticate();
    if (!mounted || !authenticated) return;

    setState(() => _isEmailLoading = true);

    try {
      final creds = await _authService.getBiometricCredentials();
      if (!mounted) return;

      if (creds != null) {
        final result =
            await _authService.login(creds['email']!, creds['password']!);
        if (!mounted) return;

        if (result['success'] == true &&
            result['data'] is Map &&
            result['data']['user'] is Map) {
          _handleLoginSuccess(
            Map<String, dynamic>.from(result['data']['user'] as Map),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(_getFriendlyErrorMessage(
                  (result['message'] ?? 'Login failed.').toString())),
              backgroundColor: Colors.red,
            ),
          );
        }
      } else {
        final String? validToken = await _authService.getToken();
        if (!mounted) return;

        if (validToken != null) {
          final user = await _authService.getCachedUser();
          if (!mounted) return;
          if (user != null) {
            _handleLoginSuccess(user);
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                  content:
                      Text("Profile data missing. Please log in manually.")),
            );
          }
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text("Session expired. Please log in manually.")),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_getFriendlyErrorMessage(e.toString())),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isEmailLoading = false);
    }
  }

  Future<void> _handleLoginSuccess(Map<String, dynamic> user) async {
    if (user['id'] != null || user['_id'] != null) {
      final String userId = (user['id'] ?? user['_id']).toString();
      if (SocketService().socket == null ||
          !SocketService().socket!.connected) {
        SocketService().connectUser(userId);
      }
    }

    if (widget.pendingNavigation != null) {
      context.go('/home');
      Future.delayed(const Duration(milliseconds: 600), () {
        NotificationService().handleNavigation(widget.pendingNavigation!);
      });
      return;
    }

    _navigateToHome();
  }

  Future<void> _navigateToHome() async {
    if (!mounted) return;
    context.go('/home');
  }

  Future<void> loginUser() async {
    if (_isEmailLoading) return;
    if (_emailController.text.trim().isEmpty ||
        _passwordController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Please fill in all fields"),
          backgroundColor: Colors.orange));
      return;
    }
    FocusScope.of(context).unfocus();
    
    setState(() => _isEmailLoading = true);
    
    try {
      final email = _emailController.text.trim();
      final password = _passwordController.text;
      final result = await _authService.login(email, password);
      
      if (!mounted) return;

      if (result['success'] == true &&
          result['data'] is Map &&
          result['data']['user'] is Map) {
        setState(() => _isEmailLoading = false);
        final userMap =
            Map<String, dynamic>.from(result['data']['user'] as Map);

        bool shouldPromptBiometrics = false;
        if (!kIsWeb) {
          try {
            final prefs = await SharedPreferences.getInstance();
            final dismissed =
                prefs.getBool('biometric_opt_in_dismissed') ?? false;
            final alreadyEnabled = await _authService.isBiometricEnabled();
            final hardwareAvailable =
                await _biometricService.isBiometricAvailable;
            shouldPromptBiometrics =
                !dismissed && !alreadyEnabled && hardwareAvailable;
          } catch (_) {
            shouldPromptBiometrics = false;
          }
        }

        if (shouldPromptBiometrics && mounted) {
          _showBiometricOptInDialog(userMap, email, password);
        } else if (mounted) {
          _handleLoginSuccess(userMap);
        }
      } else {
        setState(() => _isEmailLoading = false);
        // ✅ SANITIZE RETURNED ERRORS FROM THE SERVICE
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_getFriendlyErrorMessage(
                (result['message'] ?? 'Login failed.').toString())),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isEmailLoading = false);

      // ✅ SANITIZE THROWN EXCEPTIONS
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_getFriendlyErrorMessage(e.toString())), 
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        )
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;
    final accentColor = isDark ? Colors.green[300]! : primaryColor;
    final subTextColor = Theme.of(context).textTheme.bodyMedium?.color;
    final bool isAnyLoading = _isEmailLoading; 

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : Colors.white,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                children: [
                  Center(
                    child: Container(
                      height: 90, width: 90,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle, color: Colors.white, 
                      ),
                      child: ClipOval(child: Image.asset('assets/logo.png', fit: BoxFit.cover, errorBuilder: (c, o, s) => Icon(Icons.school, size: 70, color: primaryColor))),
                    ),
                  ),
                  const SizedBox(height: 16), 
                  Text('Welcome Back', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: accentColor, letterSpacing: -0.5)),
                  const SizedBox(height: 4),
                  Text('Sign in to access your alumni network', style: TextStyle(fontSize: 14, color: subTextColor)),
                  const SizedBox(height: 28), 

                  TextFormField(
                    controller: _emailController, 
                    enabled: !isAnyLoading,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next, // Push to the next field
                    decoration: InputDecoration(
                      labelText: 'Email Address', prefixIcon: Icon(Icons.email_outlined, color: accentColor, size: 20),
                      filled: true, 
                      fillColor: isDark ? Colors.grey[900] : Colors.grey[100], 
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    )
                  ),
                  const SizedBox(height: 12), 
                  TextFormField(
                    controller: _passwordController, 
                    enabled: !isAnyLoading, 
                    obscureText: _obscurePassword,
                    textInputAction: TextInputAction.done, // Converts enter key to done/submit
                    onFieldSubmitted: (_) { // Execute Login on Enter
                      if (!isAnyLoading) loginUser();
                    },
                    decoration: InputDecoration(
                      labelText: 'Password', prefixIcon: Icon(Icons.lock_outline, color: accentColor, size: 20),
                      filled: true, 
                      fillColor: isDark ? Colors.grey[900] : Colors.grey[100],
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      suffixIcon: IconButton(icon: Icon(_obscurePassword ? Icons.visibility_off : Icons.visibility, color: Colors.grey, size: 20), onPressed: () => setState(() => _obscurePassword = !_obscurePassword)),
                    ),
                  ),
                  
                  Align(alignment: Alignment.centerRight, child: TextButton(onPressed: isAnyLoading ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ForgotPasswordScreen())), child: Text("Forgot Password?", style: TextStyle(color: accentColor, fontWeight: FontWeight.bold, fontSize: 13)))),
                  const SizedBox(height: 8),

                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 45, 
                          child: ElevatedButton(
                            onPressed: isAnyLoading ? null : loginUser, 
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryColor, foregroundColor: Colors.white, 
                              elevation: 2, 
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
                            ), 
                            child: _isEmailLoading 
                              ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) 
                              : const Text('LOGIN', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, letterSpacing: 1.2)) 
                          )
                        ),
                      ),
                      if (_canCheckBiometrics) ...[
                        const SizedBox(width: 12),
                        Container(
                          height: 45, width: 45, 
                          decoration: BoxDecoration(
                            color: isDark ? Colors.grey[900] : Colors.grey[100],
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: IconButton(icon: Icon(Icons.fingerprint, color: accentColor, size: 24), onPressed: isAnyLoading ? null : _handleBiometricLogin),
                        )
                      ]
                    ],
                  ),
                  const SizedBox(height: 16), 

                  Row(
                    mainAxisAlignment: MainAxisAlignment.center, 
                    children: [
                      Text("New here? ", style: TextStyle(fontSize: 14, color: subTextColor)), 
                      GestureDetector(
                        onTap: () { if (!isAnyLoading) Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterScreen())); }, 
                        child: Text("Create Account", style: TextStyle(color: accentColor, fontWeight: FontWeight.bold, fontSize: 14))
                      )
                    ]
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}