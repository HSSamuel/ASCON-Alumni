import 'dart:typed_data';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart'; 
import 'package:hive/hive.dart';
import '../services/data_service.dart'; 
import '../viewmodels/profile_view_model.dart'; 
import '../viewmodels/dashboard_view_model.dart'; 

class EditProfileScreen extends ConsumerStatefulWidget { 
  final Map<String, dynamic> userData;
  final bool isFirstTime;

  const EditProfileScreen({
    super.key, 
    required this.userData,
    this.isFirstTime = false, 
  });

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final DataService _dataService = DataService(); 
  bool _isLoading = false;
  bool _isSuccess = false;

  late TextEditingController _nameController;
  late TextEditingController _bioController;
  late TextEditingController _jobController;
  late TextEditingController _orgController;
  late TextEditingController _yearController;
  late TextEditingController _otherProgrammeController;
  final TextEditingController _skillInputController = TextEditingController();
  final List<String> _skills = [];

  String? _selectedProgramme;
  
  Uint8List? _selectedImageBytes; 
  XFile? _pickedFile; 
  String? _currentUrl;

  bool get _isYearLocked {
    final raw = widget.userData['yearOfAttendance']?.toString().trim() ?? '';
    final parsed = int.tryParse(raw);
    return parsed != null && parsed >= 1973;
  }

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
    _nameController = TextEditingController(text: widget.userData['fullName'] ?? '');
    _bioController = TextEditingController(text: widget.userData['bio'] ?? '');
    _jobController = TextEditingController(text: widget.userData['jobTitle'] ?? '');
    _orgController = TextEditingController(text: widget.userData['organization'] ?? '');
    _yearController = TextEditingController(text: widget.userData['yearOfAttendance']?.toString() ?? '');
    _otherProgrammeController = TextEditingController(text: widget.userData['customProgramme'] ?? '');

    String existingProg = (widget.userData['programmeTitle'] ?? '').toString().trim();
    if (_programmeOptions.contains(existingProg)) {
      _selectedProgramme = existingProg;
    } else if (existingProg.isNotEmpty) {
      // Preserve legacy/custom programme titles instead of wiping selection to null
      _selectedProgramme = "Other";
      if (_otherProgrammeController.text.isEmpty) {
        _otherProgrammeController.text = existingProg;
      }
    } else {
      _selectedProgramme = null;
    }

    if (existingProg == "Other" ||
        (existingProg.isEmpty &&
            widget.userData['customProgramme'] != null &&
            widget.userData['customProgramme'].toString().trim().isNotEmpty)) {
      _selectedProgramme = "Other";
    }

    final rawSkills = widget.userData['skills'];
    if (rawSkills is List) {
      for (final s in rawSkills) {
        final trimmed = s?.toString().trim() ?? '';
        if (trimmed.isNotEmpty &&
            !_skills.any((e) => e.toLowerCase() == trimmed.toLowerCase()) &&
            _skills.length < 20) {
          _skills.add(trimmed);
        }
      }
    }

    _currentUrl = widget.userData['profilePicture'];
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    _jobController.dispose();
    _orgController.dispose();
    _yearController.dispose();
    _otherProgrammeController.dispose();
    _skillInputController.dispose();
    super.dispose();
  }

  void _addSkill([String? raw]) {
    final value = (raw ?? _skillInputController.text).trim();
    if (value.isEmpty) return;
    if (_skills.length >= 20) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Maximum of 20 skills reached.")),
      );
      return;
    }
    final safeVal = value.length > 50 ? value.substring(0, 50) : value;
    if (!_skills.any((s) => s.toLowerCase() == safeVal.toLowerCase())) {
      setState(() => _skills.add(safeVal));
    }
    _skillInputController.clear();
  }

  Future<void> _pickImage() async {
    try {
      final ImagePicker picker = ImagePicker();
      final XFile? pickedFile = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 50,
        maxWidth: 800,
      );

      if (pickedFile != null) {
        final bytes = await pickedFile.readAsBytes();
        if (!mounted) return;
        if (bytes.length > 5 * 1024 * 1024) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Profile photo must be under 5 MB."),
              backgroundColor: Colors.red,
            ),
          );
          return;
        }
        setState(() {
          _pickedFile = pickedFile;
          _selectedImageBytes = bytes;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text("Could not pick image."),
              backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _updateLocalCache(
    Map<String, String> fields,
    Map<String, dynamic> serverProfile,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? resolvedName =
          serverProfile['fullName']?.toString() ?? fields['fullName'];
      if (resolvedName != null && resolvedName.isNotEmpty) {
        await prefs.setString('user_name', resolvedName);
      }
      final String? resolvedAlumniId = serverProfile['alumniId']?.toString();
      if (resolvedAlumniId != null && resolvedAlumniId.isNotEmpty) {
        await prefs.setString('alumni_id', resolvedAlumniId);
      }

      if (Hive.isBoxOpen('ascon_cache')) {
        final cacheBox = Hive.box('ascon_cache');
        final String? userJson = cacheBox.get('user_profile_cache');

        Map<String, dynamic> userMap = {};
        if (userJson != null) {
          userMap = Map<String, dynamic>.from(jsonDecode(userJson) as Map);
        } else {
          userMap = Map<String, dynamic>.from(widget.userData);
        }

        fields.forEach((key, value) {
          if (key == 'yearOfAttendance') {
            userMap[key] = int.tryParse(value) ?? value;
          } else if (key == 'skills') {
            userMap[key] = List<String>.from(_skills);
          } else {
            userMap[key] = value;
          }
        });

        // Overlay authoritative server fields (new Cloudinary profilePicture, alumniId, skills, etc.)
        userMap.addAll(serverProfile);

        await cacheBox.put('user_profile_cache', jsonEncode(userMap));
        debugPrint("✅ Local Cache successfully updated in Hive");
      }
    } catch (e) {
      debugPrint("❌ Cache Update Failed: $e");
    }
  }

  Future<void> saveProfile() async {
    if (_isLoading) return;
    if (_skillInputController.text.trim().isNotEmpty) {
      _addSkill();
    }
    if (!_formKey.currentState!.validate()) return;

    if (_yearController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("Year of Attendance is required."),
            backgroundColor: Colors.red),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final Map<String, String> fields = {
        'fullName': _nameController.text.trim(),
        'bio': _bioController.text.trim(),
        'jobTitle': _jobController.text.trim(),
        'organization': _orgController.text.trim(),
        if (!_isYearLocked) 'yearOfAttendance': _yearController.text.trim(),
        'skills': jsonEncode(_skills),
      };

      if (_selectedProgramme == "Other") {
        fields['programmeTitle'] = "Other";
        fields['customProgramme'] = _otherProgrammeController.text.trim();
      } else if (_selectedProgramme != null) {
        fields['programmeTitle'] = _selectedProgramme!;
        fields['customProgramme'] = "";
      }

      final Map<String, dynamic>? updatedProfile =
          await _dataService.updateProfile(fields, _pickedFile);

      if (!mounted) return;

      if (updatedProfile != null) {
        await _updateLocalCache(fields, updatedProfile);
        ref.read(profileProvider.notifier).loadProfile(isRefresh: true);
        ref.read(dashboardProvider.notifier).loadData(isRefresh: true);

        if (!mounted) return;

        setState(() {
          _isSuccess = true;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Profile Updated Successfully!")),
        );

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (widget.isFirstTime) {
            context.go('/home');
          } else {
            Navigator.pop(context, true);
          }
        });
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Failed to update profile. Please try again."),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        final cleanMsg = e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(cleanMsg), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _buildProfileImage(double radius) {
    if (_selectedImageBytes != null) {
      return CircleAvatar(
        radius: radius,
        backgroundImage: MemoryImage(_selectedImageBytes!),
        backgroundColor: Colors.grey[200],
      );
    }

    if (_currentUrl != null && _currentUrl!.startsWith('http')) {
      return ClipOval(
        child: SizedBox(
          width: radius * 2,
          height: radius * 2,
          child: Image.network(
            _currentUrl!,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) {
              return Container(
                color: Theme.of(context).primaryColor,
                child: const Icon(Icons.person, size: 60, color: Colors.white),
              );
            },
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              return Container(
                color: Colors.grey[200],
                child: const Center(child: CircularProgressIndicator()),
              );
            },
          ),
        ),
      );
    }

    return CircleAvatar(
      radius: radius,
      backgroundColor: Theme.of(context).primaryColor,
      child: const Icon(Icons.person, size: 60, color: Colors.white),
    );
  }

  Widget _buildTextField(
    String label,
    TextEditingController controller,
    IconData icon, {
    int maxLines = 1,
    int? maxLength,
    bool isNumber = false,
    bool readOnly = false,
    VoidCallback? onTap,
  }) {
    final subTextColor = Theme.of(context).textTheme.bodyMedium?.color;
    final textColor = Theme.of(context).textTheme.bodyLarge?.color;
    final primaryColor = Theme.of(context).primaryColor;

    return TextFormField(
      controller: controller,
      enabled: !_isLoading,
      maxLines: maxLines,
      maxLength: maxLength,
      readOnly: readOnly,
      onTap: onTap,
      keyboardType: isNumber ? TextInputType.number : TextInputType.text,
      style: TextStyle(fontSize: 14, color: textColor),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(fontSize: 13, color: subTextColor),
        prefixIcon: Icon(icon, color: primaryColor, size: 20),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        isDense: true,
        counterText: maxLength != null && maxLines == 1 ? "" : null,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        alignLabelWithHint: maxLines > 1,
      ),
      validator: (value) {
        final trimmed = value?.trim() ?? '';
        if (label == "Full Name") {
          if (trimmed.isEmpty) return "Name cannot be empty";
          if (trimmed.length < 2) return "Enter at least 2 characters";
        }
        if (label == "Specify Programme Name" &&
            _selectedProgramme == "Other" &&
            trimmed.isEmpty) {
          return "Please specify";
        }
        if (label == "Class Year") {
          if (trimmed.isEmpty) return "Required";
          final year = int.tryParse(trimmed);
          final maxYear = DateTime.now().year + 1;
          if (year == null || year < 1973 || year > maxYear) {
            return "Enter a valid year (1973–$maxYear)";
          }
        }
        return null;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).primaryColor;
    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;
    final textColor = Theme.of(context).textTheme.bodyLarge?.color;
    final subTextColor = Theme.of(context).textTheme.bodyMedium?.color;
    final cardColor = Theme.of(context).cardColor;

    return PopScope(
      canPop: !_isLoading && (!widget.isFirstTime || _isSuccess),
      onPopInvokedWithResult: (didPop, result) {
        if (didPop || _isLoading) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Please complete your profile to continue.")),
        );
      },
      child: Scaffold(
        backgroundColor: scaffoldBg,
        appBar: AppBar(
          title: Text(widget.isFirstTime ? "Complete Profile" : "Edit Profile"),
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
          automaticallyImplyLeading: !widget.isFirstTime,
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                if (widget.isFirstTime)
                  Container(
                    margin: const EdgeInsets.only(bottom: 20),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade100,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.amber),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.info_outline, color: Colors.brown),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            "Please review your details and set your Class Year to join the community.",
                            style: TextStyle(color: Colors.brown, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),

                Center(
                  child: Stack(
                    children: [
                      _buildProfileImage(50),
                      
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: GestureDetector(
                          onTap: _isLoading ? null : _pickImage,
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: const BoxDecoration(
                              color: Color(0xFFD4AF37),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.camera_alt, color: Colors.white, size: 20),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                _buildTextField("Full Name", _nameController, Icons.person,
                    maxLength: 255),
                const SizedBox(height: 12),

                _buildTextField("Job Title", _jobController, Icons.work,
                    maxLength: 150),
                const SizedBox(height: 12),
                _buildTextField("Organization", _orgController, Icons.business,
                    maxLength: 200),
                const SizedBox(height: 12),

                DropdownButtonFormField<String>(
                  initialValue: _selectedProgramme,
                  isExpanded: true,
                  isDense: true,
                  dropdownColor: cardColor,
                  decoration: InputDecoration(
                    labelText: "Programme Attended",
                    labelStyle: TextStyle(fontSize: 13, color: subTextColor),
                    prefixIcon:
                        Icon(Icons.school, color: primaryColor, size: 20),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 12),
                  ),
                  items: _programmeOptions.map((String value) {
                    return DropdownMenuItem<String>(
                      value: value,
                      child: Text(
                        value,
                        style: TextStyle(fontSize: 13, color: textColor),
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: _isLoading
                      ? null
                      : (newValue) {
                          setState(() {
                            _selectedProgramme = newValue;
                          });
                        },
                  validator: (value) =>
                      value == null ? 'Please select a programme' : null,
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
                  "Class Year",
                  _yearController,
                  _isYearLocked ? Icons.lock_outline : Icons.calendar_today,
                  isNumber: true,
                  maxLength: 4,
                  readOnly: _isYearLocked,
                  onTap: _isYearLocked
                      ? () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                "Class Year is locked once set. Contact an administrator if a correction is needed.",
                              ),
                            ),
                          );
                        }
                      : null,
                ),

                const SizedBox(height: 12),

                // Skills & Expertise Editor (powers Smart Matches)
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _skillInputController,
                        enabled: !_isLoading,
                        maxLength: 50,
                        textInputAction: TextInputAction.done,
                        onSubmitted: _isLoading ? null : _addSkill,
                        style: TextStyle(fontSize: 14, color: textColor),
                        decoration: InputDecoration(
                          labelText: "Skills (e.g. Policy Analysis, ICT)",
                          labelStyle:
                              TextStyle(fontSize: 13, color: subTextColor),
                          prefixIcon: Icon(Icons.workspace_premium_outlined,
                              color: primaryColor, size: 20),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                          isDense: true,
                          counterText: "",
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: _isLoading ? null : _addSkill,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      child: const Text("Add"),
                    ),
                  ],
                ),
                if (_skills.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: _skills.map((skill) {
                        return InputChip(
                          label: Text(skill, style: const TextStyle(fontSize: 12)),
                          onDeleted: _isLoading
                              ? null
                              : () => setState(() => _skills.remove(skill)),
                        );
                      }).toList(),
                    ),
                  ),
                ],

                const SizedBox(height: 12),
                _buildTextField("Short Bio", _bioController, Icons.person,
                    maxLines: 3, maxLength: 1000),

                const SizedBox(height: 24),

                SafeArea(
                  top: false,
                  child: SizedBox(
                    width: double.infinity,
                    height: 45,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : saveProfile,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2))
                          : const Text("SAVE CHANGES"),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}