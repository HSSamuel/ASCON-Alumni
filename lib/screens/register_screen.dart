import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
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

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).primaryColor;
    final subTextColor = Theme.of(context).textTheme.bodyMedium?.color;
    final textColor = Theme.of(context).textTheme.bodyLarge?.color;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor = isDark ? Colors.green[300]! : primaryColor;
    final cardColor = Theme.of(context).cardColor;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : Colors.white,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF121212) : Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: accentColor),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            } else {
              context.go('/login');
            }
          },
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 10.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: GestureDetector(
                    onTap: _pickImage,
                    child: Stack(
                      alignment: Alignment.bottomRight,
                      children: [
                        Container(
                          height: 110, 
                          width: 110,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle, 
                            color: isDark ? Colors.grey[900] : Colors.grey[100], 
                            border: Border.all(color: primaryColor.withValues(alpha: 0.4), width: 2.5),
                          ),
                          child: ClipOval(
                            child: _pickedImage != null
                                ? (kIsWeb 
                                    ? Image.network(  
                                        _pickedImage!.path, 
                                        fit: BoxFit.cover,
                                        width: 110,
                                        height: 110,
                                      )
                                    : Image.file(     
                                        File(_pickedImage!.path), 
                                        fit: BoxFit.cover,
                                        width: 110,
                                        height: 110,
                                      ))
                                : Icon(
                                    Icons.person, 
                                    size: 70, 
                                    color: primaryColor.withValues(alpha: 0.5)
                                  ),
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: primaryColor,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isDark ? const Color(0xFF121212) : Colors.white, 
                                width: 3
                              ),
                            ),
                            child: const Icon(Icons.camera_alt, color: Colors.white, size: 18),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text("Tap to Upload Photo", textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: subTextColor, fontWeight: FontWeight.w500)),
                const SizedBox(height: 20),
                
                Text("Create Account",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: accentColor,
                        letterSpacing: -0.5)),
                const SizedBox(height: 4),
                Text("Join the ASCON Alumni Network",
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: subTextColor)),
                const SizedBox(height: 30),

                Text("Account Details",
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: accentColor)),
                const SizedBox(height: 10),
                _buildTextField(
                    "Full Name", _nameController, Icons.person_outline,
                    maxLength: 100),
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
                    "Password", _passwordController, Icons.lock_outline,
                    isPassword: true, maxLength: 72),
                const SizedBox(height: 12),
                _buildTextField("Confirm Password", _confirmPasswordController,
                    Icons.lock_outline,
                    isPassword: true, maxLength: 72),

                const SizedBox(height: 24),
                Text("Professional Profile",
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: accentColor)),
                const SizedBox(height: 10),

                DropdownButtonFormField<String>(
                  initialValue: _selectedProgramme,
                  isExpanded: true,
                  isDense: true,
                  dropdownColor: cardColor,
                  decoration: InputDecoration(
                    labelText: "Programme Attended",
                    labelStyle: TextStyle(fontSize: 13, color: subTextColor),
                    prefixIcon:
                        Icon(Icons.school_outlined, color: accentColor, size: 20),
                    filled: true,
                    fillColor: isDark ? Colors.grey[900] : Colors.grey[100],
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 12),
                  ),
                  items: _programmeOptions.map((String value) {
                    return DropdownMenuItem<String>(
                      value: value,
                      child: Text(value,
                          style: TextStyle(fontSize: 14, color: textColor),
                          overflow: TextOverflow.ellipsis),
                    );
                  }).toList(),
                  onChanged: (newValue) =>
                      setState(() => _selectedProgramme = newValue),
                  validator: (value) =>
                      value == null ? 'Please select a programme' : null,
                ),

                if (_selectedProgramme == "Other") ...[
                  const SizedBox(height: 12),
                  _buildTextField("Specify Programme Name",
                      _otherProgrammeController, Icons.edit_note,
                      maxLength: 200),
                ],
                const SizedBox(height: 12),
                _buildTextField("Class Year (e.g. 2023)", _yearController,
                    Icons.calendar_today_outlined,
                    isNumber: true, maxLength: 4),
                const SizedBox(height: 12),
                _buildTextField(
                    "Job Title", _jobController, Icons.work_outline,
                    maxLength: 150),
                const SizedBox(height: 12),
                _buildTextField(
                    "Organization", _orgController, Icons.business_outlined,
                    maxLength: 200),
                const SizedBox(height: 12),
                _buildTextField(
                  "Short Bio",
                  _bioController,
                  Icons.person_outline,
                  maxLines: 3,
                  maxLength: 1000,
                  textInputAction: TextInputAction.newline,
                ),

                const SizedBox(height: 32),

                SizedBox(
                  height: 45,
                  child: ElevatedButton(
                    onPressed: _isSubmitting ? null : _handleRegister,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryColor,
                      foregroundColor: Colors.white,
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text("REGISTER",
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2)),
                  ),
                ),

                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text("Already a member? ",
                        style: TextStyle(fontSize: 14, color: subTextColor)),
                    GestureDetector(
                      onTap: () => context.go('/login'),
                      child: Text("Login",
                          style: TextStyle(
                              color: accentColor,
                              fontSize: 14,
                              fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ✅ ADDED: textInputAction and onSubmitted parameters to support dynamic enter keys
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
    final subTextColor = Theme.of(context).textTheme.bodyMedium?.color;
    final textColor = Theme.of(context).textTheme.bodyLarge?.color;
    final primaryColor = Theme.of(context).primaryColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor = isDark ? Colors.green[300]! : primaryColor;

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
      style: TextStyle(fontSize: 14, color: textColor),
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
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(fontSize: 13, color: subTextColor),
        prefixIcon: Icon(icon, color: accentColor, size: 20),
        counterText: maxLines == 1 ? "" : null,
        filled: true,
        fillColor: isDark ? Colors.grey[900] : Colors.grey[100],
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none),
        suffixIcon: isPassword
            ? IconButton(
                icon: Icon(
                  _obscurePassword ? Icons.visibility_off : Icons.visibility,
                  color: Colors.grey,
                  size: 20,
                ),
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              )
            : null,
      ),
    );
  }
}