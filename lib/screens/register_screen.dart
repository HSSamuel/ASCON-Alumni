import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../config/theme.dart';
import '../services/auth_service.dart';
import '../widgets/loading_dialog.dart';

class RegisterScreen extends StatefulWidget {
  final String? prefilledName;
  final String? prefilledEmail;
  final String? googleToken;

  const RegisterScreen({
    super.key, 
    this.prefilledName, 
    this.prefilledEmail, 
    this.googleToken
  });

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  
  late TextEditingController _nameController;
  late TextEditingController _emailController;
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  
  // Profile Fields
  final _jobController = TextEditingController();
  final _orgController = TextEditingController();
  final _yearController = TextEditingController();
  final _otherProgrammeController = TextEditingController();
  final _bioController = TextEditingController();

  // Profile Image State
  XFile? _pickedImage; 
  final ImagePicker _picker = ImagePicker();

  bool _obscurePassword = true;
  bool _isSubmitting = false;
  String? _selectedProgramme;

  final List<String> _programmeOptions = [
    "Management Programme",
    "Computer Programme",
    "Financial Management",
    "Leadership Development Programme",
    "Public Administration and Management",
    "Public Administration and Policy (Advanced)",
    "Public Sector Management Course",
    "Performance Improvement Course",
    "Creativity and Innovation Course",
    "Mandatory & Executive Programmes",
    "Postgraduate Diploma in Public Administration and Management",
    "Other"
  ];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.prefilledName ?? '');
    _emailController = TextEditingController(text: widget.prefilledEmail ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _jobController.dispose();
    _orgController.dispose();
    _yearController.dispose();
    _otherProgrammeController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 70,
        maxWidth: 800,
      );

      if (pickedFile != null && mounted) {
        setState(() {
          _pickedImage = pickedFile;
        });
      }
    } catch (e) {
      debugPrint("Error picking image: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Failed to select image."), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _showSuccessDialog() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = Theme.of(context).cardColor;
    final primaryColor = Theme.of(context).primaryColor;

    showDialog(
      context: context,
      barrierDismissible: false, 
      builder: (dialogContext) {
        return PopScope(
          canPop: false,
          child: Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          backgroundColor: bgColor,
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(color: isDark ? Colors.green[900] : Colors.green[50], shape: BoxShape.circle),
                  child: const Icon(Icons.check_circle, color: Colors.green, size: 60),
                ),
                const SizedBox(height: 20),
                
                Text("Registration Successful!", textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: primaryColor)),
                const SizedBox(height: 10),
                
                Text(
                  "Welcome to the ASCON Alumni Network! Your account is ready.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 14,
                      color: Theme.of(context).textTheme.bodyMedium?.color),
                ),
                const SizedBox(height: 25),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(dialogContext);
                      if (!mounted) return;
                      context.go('/home');
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    child: const Text("GET STARTED",
                        style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
          ),
        );
      },
    );
  }

  Future<void> _handleRegister() async {
    if (_isSubmitting) return;
    if (!_formKey.currentState!.validate()) return;

    if (_passwordController.text != _confirmPasswordController.text) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Passwords do not match"),
          backgroundColor: Colors.red));
      return;
    }

    setState(() => _isSubmitting = true);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const LoadingDialog(message: "Creating Account..."),
    );

    try {
      Uint8List? imageBytes;
      String? imageName;
      if (_pickedImage != null) {
        imageBytes = await _pickedImage!.readAsBytes();
        imageName = _pickedImage!.name;
        if (imageBytes.length > 5 * 1024 * 1024) {
          if (mounted) {
            Navigator.of(context, rootNavigator: true).pop();
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text("Profile photo must be under 5 MB."),
                backgroundColor: Colors.red,
              ),
            );
          }
          return;
        }
      }

      final AuthService authService = AuthService();
      final result = await authService.register(
        fullName: _nameController.text.trim(),
        email: _emailController.text.trim(),
        password: _passwordController.text,
        programmeTitle:
            _selectedProgramme == "Other" ? "Other" : _selectedProgramme!,
        customProgramme: _selectedProgramme == "Other"
            ? _otherProgrammeController.text.trim()
            : "",
        yearOfAttendance: _yearController.text.trim(),
        jobTitle: _jobController.text.trim(),
        organization: _orgController.text.trim(),
        bio: _bioController.text.trim(),
        googleToken: widget.googleToken,
        profileImageBytes: imageBytes,
        profileImageName: imageName,
      );

      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();

      if (result['success'] == true) {
        _showSuccessDialog();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(result['message']?.toString() ?? "Registration Failed"),
          backgroundColor: Colors.red,
        ));
      }
    } catch (e) {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text("Error: ${e.toString()}"),
          backgroundColor: Colors.red,
        ));
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  InputDecoration _buildFieldDecoration({
    required String label,
    required IconData icon,
    required bool isDark,
    required Color accentColor,
    Widget? suffixIcon,
    String? counterText,
    bool alignLabelWithHint = false,
    bool isCompact = true,
  }) {
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : const Color(0xFFE2E8F0);
    final fillColor =
        isDark ? const Color(0xFF1D2622) : const Color(0xFFF8FAFC);

    return InputDecoration(
      isDense: isCompact,
      labelText: label,
      alignLabelWithHint: alignLabelWithHint,
      labelStyle: AppFonts.bodyCopy(
        color: isDark ? const Color(0xFF9CA3AF) : const Color(0xFF666666),
      ),
      floatingLabelStyle: AppFonts.body(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: accentColor,
      ),
      prefixIcon: Icon(icon, color: accentColor, size: isCompact ? 19 : 20),
      prefixIconConstraints: isCompact
          ? const BoxConstraints(minWidth: 40, minHeight: 38)
          : null,
      suffixIcon: suffixIcon,
      suffixIconConstraints: isCompact
          ? const BoxConstraints(minWidth: 40, minHeight: 38)
          : null,
      counterText: counterText,
      filled: true,
      fillColor: fillColor,
      contentPadding: isCompact
          ? const EdgeInsets.symmetric(horizontal: 14, vertical: 11)
          : const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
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
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.coralAccent, width: 1),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.coralAccent, width: 1.5),
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required bool isDark,
    required Color accentColor,
    required Color cardColor,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: isDark ? 0.16 : 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 17, color: accentColor),
              ),
              const SizedBox(width: 10),
              Text(
                title,
                style: AppFonts.cardTitle(color: accentColor),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...children,
        ],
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

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: surfaceBg,
        body: SingleChildScrollView(
          child: Column(
            children: [
              // 1. EXECUTIVE EMERALD BRAND HEADER + AVATAR PICKER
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
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 28),
                        child: Column(
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: IconButton(
                                icon: const Icon(
                                  Icons.arrow_back_rounded,
                                  color: Colors.white,
                                ),
                                onPressed: () {
                                  if (Navigator.canPop(context)) {
                                    Navigator.pop(context);
                                  } else {
                                    context.go('/login');
                                  }
                                },
                              ),
                            ),
                            GestureDetector(
                              onTap: _pickImage,
                              child: Stack(
                                alignment: Alignment.bottomRight,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(3),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: champagneGold.withValues(
                                            alpha: 0.85),
                                        width: 2,
                                      ),
                                    ),
                                    child: Container(
                                      height: 86,
                                      width: 86,
                                      decoration: const BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.white,
                                      ),
                                      child: ClipOval(
                                        child: _pickedImage != null
                                            ? (kIsWeb
                                                ? Image.network(
                                                    _pickedImage!.path,
                                                    fit: BoxFit.cover,
                                                    width: 86,
                                                    height: 86,
                                                  )
                                                : Image.file(
                                                    File(_pickedImage!.path),
                                                    fit: BoxFit.cover,
                                                    width: 86,
                                                    height: 86,
                                                  ))
                                            : Icon(
                                                Icons.person_rounded,
                                                size: 52,
                                                color: brandEmerald.withValues(
                                                    alpha: 0.45),
                                              ),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    bottom: 2,
                                    right: 2,
                                    child: Container(
                                      padding: const EdgeInsets.all(7),
                                      decoration: BoxDecoration(
                                        color: champagneGold,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: deepEmerald,
                                          width: 2.5,
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.camera_alt_rounded,
                                        color: deepEmerald,
                                        size: 16,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              _pickedImage == null
                                  ? 'Tap to Upload Photo'
                                  : 'Change Profile Photo',
                              style: AppFonts.meta(
                                color: champagneGold,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Create Account',
                              textAlign: TextAlign.center,
                              style: AppFonts.display(
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Join the ASCON Alumni Network',
                              textAlign: TextAlign.center,
                              style: AppFonts.bodyCopy(
                                color: Colors.white.withValues(alpha: 0.82),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // 2. STRUCTURED REGISTRATION CARDS
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
                    child: Form(
                      key: _formKey,
                      child: AutofillGroup(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildSectionCard(
                              title: 'Account Details',
                              icon: Icons.badge_outlined,
                              isDark: isDark,
                              accentColor: accentColor,
                              cardColor: cardColor,
                              children: [
                                _buildTextField(
                                  "Full Name",
                                  _nameController,
                                  Icons.person_outline,
                                  maxLength: 100,
                                ),
                                const SizedBox(height: 12),
                                _buildTextField(
                                  "Email Address",
                                  _emailController,
                                  Icons.email_outlined,
                                  isEmail: true,
                                  readOnly: widget.googleToken != null,
                                  maxLength: 255,
                                ),
                                const SizedBox(height: 12),
                                _buildTextField(
                                  "Password",
                                  _passwordController,
                                  Icons.lock_outline,
                                  isPassword: true,
                                  maxLength: 72,
                                ),
                                const SizedBox(height: 12),
                                _buildTextField(
                                  "Confirm Password",
                                  _confirmPasswordController,
                                  Icons.lock_outline,
                                  isPassword: true,
                                  maxLength: 72,
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            _buildSectionCard(
                              title: 'Professional Profile',
                              icon: Icons.school_outlined,
                              isDark: isDark,
                              accentColor: accentColor,
                              cardColor: cardColor,
                              children: [
                                DropdownButtonFormField<String>(
                                  initialValue: _selectedProgramme,
                                  isExpanded: true,
                                  isDense: true,
                                  dropdownColor: cardColor,
                                  decoration: _buildFieldDecoration(
                                    label: "Programme Attended",
                                    icon: Icons.school_outlined,
                                    isDark: isDark,
                                    accentColor: accentColor,
                                  ),
                                  items: _programmeOptions.map((String value) {
                                    return DropdownMenuItem<String>(
                                      value: value,
                                      child: Text(
                                        value,
                                        style: AppFonts.bodyCopy(
                                            color: primaryText),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    );
                                  }).toList(),
                                  onChanged: (newValue) => setState(
                                      () => _selectedProgramme = newValue),
                                  validator: (value) => value == null
                                      ? 'Please select a programme'
                                      : null,
                                ),
                                if (_selectedProgramme == "Other") ...[
                                  const SizedBox(height: 12),
                                  _buildTextField(
                                    "Specify Programme Name",
                                    _otherProgrammeController,
                                    Icons.edit_note,
                                    maxLength: 200,
                                  ),
                                ],
                                const SizedBox(height: 12),
                                _buildTextField(
                                  "Class Year (e.g. 2023)",
                                  _yearController,
                                  Icons.calendar_today_outlined,
                                  isNumber: true,
                                  maxLength: 4,
                                ),
                                const SizedBox(height: 12),
                                _buildTextField(
                                  "Job Title",
                                  _jobController,
                                  Icons.work_outline,
                                  maxLength: 150,
                                ),
                                const SizedBox(height: 12),
                                _buildTextField(
                                  "Organization",
                                  _orgController,
                                  Icons.business_outlined,
                                  maxLength: 200,
                                ),
                                const SizedBox(height: 12),
                                _buildTextField(
                                  "Short Bio",
                                  _bioController,
                                  Icons.notes_rounded,
                                  maxLines: 3,
                                  maxLength: 1000,
                                  textInputAction: TextInputAction.newline,
                                ),
                              ],
                            ),
                            const SizedBox(height: 22),

                            // 3. PRIMARY CTA
                            SizedBox(
                              height: 42,
                              child: ElevatedButton(
                                onPressed:
                                    _isSubmitting ? null : _handleRegister,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: brandEmerald,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  padding: EdgeInsets.zero,
                                  minimumSize: const Size.fromHeight(42),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: Text(
                                  "Create Account",
                                  style: AppFonts.display(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 20),

                            // 4. SIGN-IN LINK & FOOTER
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  "Already a member? ",
                                  style: AppFonts.bodyCopy(
                                      color: secondaryText),
                                ),
                                GestureDetector(
                                  onTap: () {
                                    if (_isSubmitting) return;
                                    if (Navigator.canPop(context)) {
                                      Navigator.pop(context);
                                    } else {
                                      context.go('/login');
                                    }
                                  },
                                  child: Text(
                                    "Sign In",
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
                                color: secondaryText.withValues(alpha: 0.75),
                              ),
                            ),
                          ],
                        ),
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
  }

  Widget _buildTextField(
    String label,
    TextEditingController controller,
    IconData icon, {
    bool isPassword = false,
    bool isNumber = false,
    bool isEmail = false,
    bool readOnly = false,
    int maxLines = 1,
    int? maxLength,
    TextInputAction? textInputAction,
    ValueChanged<String>? onSubmitted,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor =
        isDark ? const Color(0xFF34D399) : AppTheme.primaryGreen;
    final primaryText =
        isDark ? const Color(0xFFF3F4F6) : const Color(0xFF191919);
    final secondaryText =
        isDark ? const Color(0xFF9CA3AF) : const Color(0xFF666666);

    return TextFormField(
      controller: controller,
      enabled: !_isSubmitting,
      readOnly: readOnly,
      obscureText: isPassword ? _obscurePassword : false,
      keyboardType: isNumber
          ? TextInputType.number
          : isEmail
              ? TextInputType.emailAddress
              : (maxLines > 1 || textInputAction == TextInputAction.newline
                  ? TextInputType.multiline
                  : TextInputType.text),
      maxLines: maxLines,
      maxLength: maxLength,
      style: AppFonts.bodyCopy(color: primaryText),
      textInputAction: textInputAction ?? TextInputAction.next,
      onFieldSubmitted: onSubmitted,
      validator: (value) {
        final trimmed = value?.trim() ?? '';
        if (label.contains("Optional") || label == "Short Bio") return null;
        if (label == "Specify Programme Name" &&
            _selectedProgramme == "Other" &&
            trimmed.isEmpty) {
          return "Please specify";
        }
        if (trimmed.isEmpty) return 'Field required';
        if (label == "Full Name" && trimmed.length < 2) {
          return "Enter at least 2 characters";
        }
        if (label == "Email Address" &&
            !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(trimmed)) {
          return "Enter a valid email address";
        }
        if (label == "Password" && (value?.length ?? 0) < 6) {
          return "Password must be at least 6 characters";
        }
        if (label == "Confirm Password" && value != _passwordController.text) {
          return "Passwords do not match";
        }
        if (label.startsWith("Class Year")) {
          final year = int.tryParse(trimmed);
          final maxYear = DateTime.now().year + 1;
          if (year == null || year < 1973 || year > maxYear) {
            return "Enter a valid year (1973–$maxYear)";
          }
        }
        return null;
      },
      decoration: _buildFieldDecoration(
        label: label,
        icon: icon,
        isDark: isDark,
        accentColor: accentColor,
        counterText: maxLines == 1 ? "" : null,
        alignLabelWithHint: maxLines > 1,
        isCompact: maxLines == 1,
        suffixIcon: isPassword
            ? IconButton(
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(
                  minWidth: 38,
                  minHeight: 38,
                ),
                icon: Icon(
                  _obscurePassword ? Icons.visibility_off : Icons.visibility,
                  color: secondaryText,
                  size: 19,
                ),
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              )
            : null,
      ),
    );
  }
}