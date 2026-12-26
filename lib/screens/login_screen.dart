import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/theme.dart';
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

  InputDecoration _buildFieldDecoration({
    required String label,
    required IconData icon,
    required bool isDark,
    required Color accentColor,
    Widget? suffixIcon,
  }) {
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : const Color(0xFFE2E8F0);
    final fillColor =
        isDark ? const Color(0xFF1D2622) : const Color(0xFFF8FAFC);

    return InputDecoration(
      labelText: label,
      labelStyle: AppFonts.bodyCopy(
        color: isDark ? const Color(0xFF9CA3AF) : const Color(0xFF666666),
      ),
      floatingLabelStyle: AppFonts.body(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: accentColor,
      ),
      isDense: true,
      prefixIcon: Icon(icon, color: accentColor, size: 19),
      prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 38),
      suffixIcon: suffixIcon,
      suffixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 38),
      filled: true,
      fillColor: fillColor,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: borderColor, width: 1),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: borderColor, width: 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: accentColor, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const Color deepEmerald = Color(0xFF0B3521);
    const Color brandEmerald = AppTheme.primaryGreen;
    const Color brightEmerald = Color(0xFF257048);
    const Color champagneGold = Color(0xFFE6C367);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor = isDark ? const Color(0xFF34D399) : brandEmerald;
    final surfaceBg = isDark ? const Color(0xFF0F1412) : const Color(0xFFF4F7F6);
    final cardColor = Theme.of(context).cardColor;
    final primaryText =
        isDark ? const Color(0xFFF3F4F6) : const Color(0xFF191919);
    final secondaryText =
        isDark ? const Color(0xFF9CA3AF) : const Color(0xFF666666);
    final bool isAnyLoading = _isEmailLoading;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: surfaceBg,
        body: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    children: [
                      // 1. EXECUTIVE EMERALD BRAND HEADER
                      Container(
                        width: double.infinity,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [deepEmerald, brandEmerald, brightEmerald],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.vertical(
                            bottom: Radius.circular(32),
                          ),
                        ),
                        child: Stack(
                          alignment: Alignment.topCenter,
                          children: [
                            Positioned(
                              top: -40,
                              right: -30,
                              child: Container(
                                width: 170,
                                height: 170,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: RadialGradient(
                                    colors: [
                                      champagneGold.withValues(alpha: 0.22),
                                      Colors.transparent,
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            SafeArea(
                              bottom: false,
                              child: Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(24, 24, 24, 34),
                                child: Column(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: champagneGold.withValues(
                                              alpha: 0.8),
                                          width: 1.8,
                                        ),
                                      ),
                                      child: Container(
                                        width: 72,
                                        height: 72,
                                        padding: const EdgeInsets.all(4),
                                        decoration: const BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: Colors.white,
                                        ),
                                        child: ClipOval(
                                          child: Image.asset(
                                            'assets/logo.png',
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, __, ___) =>
                                                const Icon(
                                              Icons.school_rounded,
                                              size: 38,
                                              color: brandEmerald,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    Text(
                                      'ASCON ALUMNI NETWORK',
                                      style: AppFonts.text(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 1.5,
                                        color: champagneGold,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'Welcome Back',
                                      style: AppFonts.display(
                                        fontSize: 24,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Sign in to access your alumni network',
                                      textAlign: TextAlign.center,
                                      style: AppFonts.bodyCopy(
                                        color: Colors.white
                                            .withValues(alpha: 0.82),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // 2. STRUCTURED SIGN-IN FORM CARD
                      Expanded(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420),
                            child: Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(20, 20, 20, 20),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.fromLTRB(
                                        20, 22, 20, 20),
                                    decoration: BoxDecoration(
                                      color: cardColor,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: isDark
                                            ? Colors.white
                                                .withValues(alpha: 0.08)
                                            : const Color(0xFFE2E8F0),
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: isDark ? 0.25 : 0.05,
                                          ),
                                          blurRadius: 20,
                                          offset: const Offset(0, 8),
                                        ),
                                      ],
                                    ),
                                    child: AutofillGroup(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          TextFormField(
                                            controller: _emailController,
                                            enabled: !isAnyLoading,
                                            keyboardType:
                                                TextInputType.emailAddress,
                                            autofillHints: const [
                                              AutofillHints.email,
                                            ],
                                            textInputAction:
                                                TextInputAction.next,
                                            style: AppFonts.bodyCopy(
                                              color: primaryText,
                                            ),
                                            decoration: _buildFieldDecoration(
                                              label: 'Email Address',
                                              icon: Icons.email_outlined,
                                              isDark: isDark,
                                              accentColor: accentColor,
                                            ),
                                          ),
                                          const SizedBox(height: 14),
                                          TextFormField(
                                            controller: _passwordController,
                                            enabled: !isAnyLoading,
                                            obscureText: _obscurePassword,
                                            autofillHints: const [
                                              AutofillHints.password,
                                            ],
                                            textInputAction:
                                                TextInputAction.done,
                                            onFieldSubmitted: (_) {
                                              if (!isAnyLoading) loginUser();
                                            },
                                            style: AppFonts.bodyCopy(
                                              color: primaryText,
                                            ),
                                            decoration: _buildFieldDecoration(
                                              label: 'Password',
                                              icon: Icons.lock_outline,
                                              isDark: isDark,
                                              accentColor: accentColor,
                                              suffixIcon: IconButton(
                                                padding: EdgeInsets.zero,
                                                visualDensity:
                                                    VisualDensity.compact,
                                                constraints:
                                                    const BoxConstraints(
                                                  minWidth: 38,
                                                  minHeight: 38,
                                                ),
                                                icon: Icon(
                                                  _obscurePassword
                                                      ? Icons.visibility_off
                                                      : Icons.visibility,
                                                  color: secondaryText,
                                                  size: 19,
                                                ),
                                                onPressed: () => setState(() =>
                                                    _obscurePassword =
                                                        !_obscurePassword),
                                              ),
                                            ),
                                          ),
                                          Align(
                                            alignment: Alignment.centerRight,
                                            child: TextButton(
                                              style: TextButton.styleFrom(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 4,
                                                  vertical: 8,
                                                ),
                                                minimumSize: Size.zero,
                                                tapTargetSize:
                                                    MaterialTapTargetSize
                                                        .shrinkWrap,
                                              ),
                                              onPressed: isAnyLoading
                                                  ? null
                                                  : () => Navigator.push(
                                                        context,
                                                        MaterialPageRoute(
                                                          builder: (_) =>
                                                              const ForgotPasswordScreen(),
                                                        ),
                                                      ),
                                              child: Text(
                                                "Forgot Password?",
                                                style: AppFonts.body(
                                                  color: accentColor,
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 12),

                                          // 3. COHESIVE CTA ROW
                                          Row(
                                            children: [
                                              Expanded(
                                                child: SizedBox(
                                                  height: 48,
                                                  child: ElevatedButton(
                                                    onPressed: isAnyLoading
                                                        ? null
                                                        : loginUser,
                                                    style: ElevatedButton
                                                        .styleFrom(
                                                      backgroundColor:
                                                          brandEmerald,
                                                      foregroundColor:
                                                          Colors.white,
                                                      elevation: 0,
                                                      shape:
                                                          RoundedRectangleBorder(
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(14),
                                                      ),
                                                    ),
                                                    child: _isEmailLoading
                                                        ? const SizedBox(
                                                            height: 20,
                                                            width: 20,
                                                            child:
                                                                CircularProgressIndicator(
                                                              color:
                                                                  Colors.white,
                                                              strokeWidth: 2,
                                                            ),
                                                          )
                                                        : Text(
                                                            'Sign In',
                                                            style:
                                                                AppFonts.display(
                                                              fontSize: 15,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                              color:
                                                                  Colors.white,
                                                            ),
                                                          ),
                                                  ),
                                                ),
                                              ),
                                              if (_canCheckBiometrics) ...[
                                                const SizedBox(width: 10),
                                                SizedBox(
                                                  height: 48,
                                                  width: 48,
                                                  child: OutlinedButton(
                                                    onPressed: isAnyLoading
                                                        ? null
                                                        : _handleBiometricLogin,
                                                    style: OutlinedButton
                                                        .styleFrom(
                                                      padding: EdgeInsets.zero,
                                                      backgroundColor:
                                                          accentColor
                                                              .withValues(
                                                        alpha:
                                                            isDark ? 0.14 : 0.08,
                                                      ),
                                                      side: BorderSide(
                                                        color: accentColor
                                                            .withValues(
                                                          alpha: 0.45,
                                                        ),
                                                        width: 1.5,
                                                      ),
                                                      shape:
                                                          RoundedRectangleBorder(
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(14),
                                                      ),
                                                    ),
                                                    child: Icon(
                                                      Icons.fingerprint_rounded,
                                                      color: accentColor,
                                                      size: 24,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),

                                  // 4. BOTTOM SIGN-UP & INSTITUTIONAL ANCHOR
                                  Padding(
                                    padding: const EdgeInsets.only(
                                        top: 14, bottom: 8),
                                    child: Column(
                                      children: [
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              "New here? ",
                                              style: AppFonts.bodyCopy(
                                                color: secondaryText,
                                              ),
                                            ),
                                            GestureDetector(
                                              onTap: () {
                                                if (!isAnyLoading) {
                                                  Navigator.push(
                                                    context,
                                                    MaterialPageRoute(
                                                      builder: (_) =>
                                                          const RegisterScreen(),
                                                    ),
                                                  );
                                                }
                                              },
                                              child: Text(
                                                "Create Account",
                                                style: AppFonts.bodyCopy(
                                                  color: accentColor,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 12),
                                        Text(
                                          'Administrative Staff College of Nigeria',
                                          textAlign: TextAlign.center,
                                          style: AppFonts.meta(
                                            color: secondaryText.withValues(
                                                alpha: 0.75),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}