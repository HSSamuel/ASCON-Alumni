import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ascon_mobile/config/theme.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';

import '../config.dart';
import '../services/auth_service.dart';
import '../services/biometric_service.dart';
import '../services/notification_service.dart';
import '../viewmodels/profile_view_model.dart';
import '../utils/presence_formatter.dart';
import '../widgets/shimmer_utils.dart';
import '../widgets/full_screen_image.dart';

import 'edit_profile_screen.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  final String? userName;
  const ProfileScreen({super.key, this.userName});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen>
    with WidgetsBindingObserver {
  static const Color _deepEmerald = Color(0xFF0B3521);
  static const Color _brandEmerald = Color(0xFF1B5E3A);
  static const Color _brightEmerald = Color(0xFF2B7A50);
  static const Color _champagneGold = Color(0xFFE6C367);

  late ScrollController _scrollController;
  Timer? _copyResetTimer;

  bool _isScrolled = false;
  bool _copiedAlumniId = false;
  bool _notificationsEnabled = true;
  bool _biometricsAvailable = false;
  bool _biometricsEnabled = false;
  bool _isLoggingOut = false;
  bool _isDeletingAccount = false;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addObserver(this);
    _checkNotificationStatus();
    _checkBiometricStatus();
  }

  Future<void> _checkBiometricStatus() async {
    if (kIsWeb) return;
    final available = await BiometricService().isBiometricAvailable;
    final enabled = await AuthService().isBiometricEnabled();
    if (mounted) {
      setState(() {
        _biometricsAvailable = available;
        _biometricsEnabled = enabled;
      });
    }
  }

  Future<void> _toggleBiometrics(bool nextValue) async {
    if (!nextValue) {
      await AuthService().disableBiometrics();
      if (mounted) {
        setState(() => _biometricsEnabled = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Biometric login disabled.")),
        );
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "Sign out and log in with your password to enable biometric login.",
            ),
          ),
        );
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkNotificationStatus();
      ref.read(profileProvider.notifier).refreshPresence();
    }
  }

  Future<void> _checkNotificationStatus() async {
    if (kIsWeb) return;
    final status = await Permission.notification.status;
    if (mounted) {
      setState(() {
        _notificationsEnabled = status.isGranted;
      });
    }
  }

  Future<void> _handleNotificationPermission() async {
    if (kIsWeb) return;
    final status = await Permission.notification.status;
    if (status.isPermanentlyDenied || status.isGranted) {
      await openAppSettings();
    } else {
      final result = await Permission.notification.request();
      if (result.isGranted) {
        NotificationService().syncToken(retry: true);
      }
    }
    _checkNotificationStatus();
  }

  void _onScroll() {
    if (_scrollController.offset > 96 && !_isScrolled) {
      setState(() => _isScrolled = true);
    } else if (_scrollController.offset <= 96 && _isScrolled) {
      setState(() => _isScrolled = false);
    }
  }

  @override
  void dispose() {
    _copyResetTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _openEditProfile(Map<String, dynamic>? userProfile) async {
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => EditProfileScreen(userData: userProfile ?? {}),
      ),
    );
  }

  Future<void> _copyToClipboard(
    String value, {
    required String label,
    bool isAlumniId = false,
  }) async {
    if (value.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value));
    if (!kIsWeb) {
      HapticFeedback.lightImpact();
    }
    if (!mounted) return;

    if (isAlumniId) {
      _copyResetTimer?.cancel();
      setState(() => _copiedAlumniId = true);
      _copyResetTimer = Timer(const Duration(seconds: 2), () {
        if (mounted) {
          setState(() => _copiedAlumniId = false);
        }
      });
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text("$label copied to clipboard"),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _shareProfile({
    required String userId,
    required String fullName,
  }) async {
    final String link = userId.isNotEmpty
        ? AppConfig.shareUrl('alumni', userId)
        : AppConfig.webAppUrl;
    final String shareText = link;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: shareText,
          title: '$fullName — ASCON Alumni',
        ),
      );
    } catch (_) {
      await _copyToClipboard(shareText, label: 'Profile link');
    }
  }

  Future<void> _logout() async {
    if (_isLoggingOut) return;
    final dialogBg = Theme.of(context).cardColor;
    final textColor = Theme.of(context).textTheme.bodyLarge?.color;

    final bool confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: dialogBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Text(
              "Sign Out",
              style: AppFonts.text(
                fontWeight: FontWeight.w800,
                color: textColor,
              ),
            ),
            content: Text(
              "Are you sure you want to sign out of your ASCON Alumni account?",
              style: TextStyle(color: textColor, height: 1.4),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text("Cancel"),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
                child: const Text("Sign Out"),
              ),
            ],
          ),
        ) ??
        false;

    if (confirm && mounted) {
      setState(() => _isLoggingOut = true);
      try {
        await ref.read(profileProvider.notifier).logout();
      } finally {
        if (mounted) {
          setState(() => _isLoggingOut = false);
        }
      }
    }
  }

  Future<void> _deleteAccount() async {
    if (_isDeletingAccount || _isLoggingOut) return;
    final dialogBg = Theme.of(context).cardColor;
    final textColor = Theme.of(context).textTheme.bodyLarge?.color;
    final subTextColor = Theme.of(context).textTheme.bodyMedium?.color;
    final passwordCtrl = TextEditingController();

    String? enteredPassword;
    bool confirmed = false;

    try {
      confirmed = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              backgroundColor: dialogBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: const Text(
                "Delete Account Permanently?",
                style: TextStyle(
                  color: Colors.red,
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "This will permanently delete your profile, posts, messages, and call history. This action cannot be undone.",
                    style: TextStyle(
                      color: textColor,
                      fontSize: 13.5,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: passwordCtrl,
                    obscureText: true,
                    style: TextStyle(color: textColor),
                    decoration: InputDecoration(
                      labelText: "Confirm Password",
                      helperText:
                          "Leave blank only if you signed up with Google",
                      helperStyle: TextStyle(color: subTextColor, fontSize: 11),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text("Cancel"),
                ),
                ElevatedButton(
                  onPressed: () {
                    enteredPassword = passwordCtrl.text;
                    Navigator.pop(ctx, true);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text("Delete Permanently"),
                ),
              ],
            ),
          ) ??
          false;
    } finally {
      passwordCtrl.dispose();
    }

    if (!confirmed || !mounted) return;

    setState(() => _isDeletingAccount = true);
    try {
      final result = await AuthService().deleteAccount(
        password: enteredPassword,
        confirmDelete: true,
      );
      if (!mounted) return;
      if (result['success'] != true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result['message']?.toString() ?? "Failed to delete account.",
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isDeletingAccount = false);
      }
    }
  }

  ImageProvider? getProfileImage(String? imagePath) {
    if (imagePath == null || imagePath.trim().isEmpty) return null;

    final trimmed = imagePath.trim();
    final cleanPath = trimmed.toLowerCase();
    if (cleanPath.contains('profile/picture') ||
        cleanPath.contains('default-user')) {
      return null;
    }

    if (cleanPath.startsWith('http')) {
      return CachedNetworkImageProvider(trimmed);
    }
    try {
      final cleanBase64 =
          trimmed.contains(',') ? trimmed.split(',').last : trimmed;
      return MemoryImage(base64Decode(cleanBase64));
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final profileState = ref.watch(profileProvider);
    final userProfile = profileState.userProfile;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;
    final cardColor = Theme.of(context).cardColor;
    final primaryColor = Theme.of(context).primaryColor;
    final accentColor = isDark ? Colors.green[300]! : _brandEmerald;
    final textColor =
        Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black87;
    final subTextColor =
        Theme.of(context).textTheme.bodyMedium?.color ?? Colors.grey;

    if (profileState.isLoading &&
        (userProfile == null || userProfile.isEmpty)) {
      return Scaffold(
        backgroundColor: scaffoldBg,
        body: const ProfileSkeleton(),
      );
    }

    final String fullName =
        userProfile?['fullName']?.toString().trim().isNotEmpty == true
            ? userProfile!['fullName'].toString().trim()
            : (widget.userName ?? "Alumni");
    final String jobTitle = userProfile?['jobTitle']?.toString().trim() ?? '';
    final String org = userProfile?['organization']?.toString().trim() ?? '';
    final String headline = jobTitle.isNotEmpty && org.isNotEmpty
        ? "$jobTitle • $org"
        : (jobTitle.isNotEmpty ? jobTitle : org);

    final String rawProg =
        userProfile?['programmeTitle']?.toString().trim() ?? '';
    final String customProg =
        userProfile?['customProgramme']?.toString().trim() ?? '';
    final String programme = (rawProg == 'Other' && customProg.isNotEmpty)
        ? customProg
        : (rawProg.isNotEmpty ? rawProg : 'Add Programme');
    final String year =
        userProfile?['yearOfAttendance']?.toString().trim().isNotEmpty == true
            ? userProfile!['yearOfAttendance'].toString().trim()
            : 'N/A';
    final String email = userProfile?['email']?.toString().trim() ?? 'No Email';
    final String bio = userProfile?['bio']?.toString().trim() ?? '';
    final String myUserId =
        (userProfile?['userId'] ?? userProfile?['_id'] ?? '').toString().trim();
    final String alumniId = userProfile?['alumniId']?.toString().trim() ?? '';
    final bool isAdmin = userProfile?['isAdmin'] == true;
    final bool isVerified = userProfile?['isVerified'] == true;

    final List<String> skills = userProfile?['skills'] is List
        ? (userProfile!['skills'] as List)
            .map((e) => e?.toString().trim() ?? '')
            .where((e) => e.isNotEmpty)
            .toList()
        : const [];

    final String statusText = PresenceFormatter.getStatusText(
      isOnline: profileState.isOnline,
      lastSeen: profileState.lastSeen,
    );
    final Color statusColor =
        PresenceFormatter.getStatusColor(profileState.isOnline);

    final String? profilePicString = userProfile?['profilePicture']?.toString();
    final ImageProvider? profileImgProvider = getProfileImage(profilePicString);
    final double completion = profileState.completionPercent.clamp(0.0, 1.0);
    final int completionInt = (completion * 100).round();

    final List<String> missingItems = [
      if (profileImgProvider == null) 'Add Photo',
      if (bio.isEmpty) 'Add Bio',
      if (skills.isEmpty) 'Add Skills',
      if (jobTitle.isEmpty || org.isEmpty) 'Add Career Role',
      if (programme == 'Add Programme') 'Add Programme',
      if (year == 'N/A') 'Add Class Year',
    ];

    final double topPadding = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: scaffoldBg,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: _isScrolled ? cardColor : Colors.transparent,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: _isScrolled
            ? (isDark
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark)
            : SystemUiOverlayStyle.light,
        bottom: _isScrolled
            ? PreferredSize(
                preferredSize: const Size.fromHeight(1),
                child: Container(
                  height: 1,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.06),
                ),
              )
            : null,
        titleSpacing: 16,
        title: AnimatedOpacity(
          opacity: _isScrolled ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 200),
          child: Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: isDark ? Colors.grey[800] : Colors.grey[200],
                backgroundImage: profileImgProvider,
                onBackgroundImageError:
                    profileImgProvider != null ? (_, __) {} : null,
                child: profileImgProvider == null
                    ? Icon(Icons.person, size: 18, color: Colors.grey[400])
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      fullName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.text(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                      ),
                    ),
                    Text(
                      statusText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          if (_isScrolled)
            _buildAppBarCircleAction(
              icon: Icons.edit_outlined,
              tooltip: "Edit Profile",
              isScrolled: true,
              isDark: isDark,
              onTap: () => _openEditProfile(userProfile),
            ),
          _buildAppBarCircleAction(
            icon: Icons.share_outlined,
            tooltip: "Share Profile",
            isScrolled: _isScrolled,
            isDark: isDark,
            onTap: () => _shareProfile(
              userId: myUserId,
              fullName: fullName,
            ),
          ),
          _buildAppBarCircleAction(
            icon: Icons.logout_rounded,
            tooltip: "Sign Out",
            isScrolled: _isScrolled,
            isDark: isDark,
            onTap: _logout,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final bool isWide = constraints.maxWidth >= 860;
          final double heroHeight = topPadding + (isWide ? 164 : 148);

          final Widget identityCard = _buildIdentityCard(
            context: context,
            isDark: isDark,
            cardColor: cardColor,
            textColor: textColor,
            subTextColor: subTextColor,
            accentColor: accentColor,
            fullName: fullName,
            headline: headline,
            programme: programme,
            year: year,
            statusText: statusText,
            statusColor: statusColor,
            isAdmin: isAdmin,
            isVerified: isVerified,
            completion: completion,
            completionInt: completionInt,
            profilePicString: profilePicString,
            profileImgProvider: profileImgProvider,
            onEdit: () => _openEditProfile(userProfile),
            onShare: () => _shareProfile(
              userId: myUserId,
              fullName: fullName,
            ),
          );

          final Widget digitalPassCard = _buildDigitalAlumniPass(
            fullName: fullName,
            programme: programme,
            year: year,
            alumniId: alumniId,
            isAdmin: isAdmin,
            isVerified: isVerified,
            onCopyId: alumniId.isNotEmpty
                ? () => _copyToClipboard(
                      alumniId,
                      label: 'Alumni ID',
                      isAlumniId: true,
                    )
                : null,
            onShare: () => _shareProfile(
              userId: myUserId,
              fullName: fullName,
            ),
          );

          final Widget? strengthCard = completionInt < 100
              ? _buildProfileStrengthCard(
                  isDark: isDark,
                  cardColor: cardColor,
                  textColor: textColor,
                  subTextColor: subTextColor,
                  accentColor: accentColor,
                  completion: completion,
                  completionInt: completionInt,
                  missingItems: missingItems,
                  onTapAction: () => _openEditProfile(userProfile),
                )
              : null;

          final Widget aboutCard = _buildAboutCard(
            isDark: isDark,
            cardColor: cardColor,
            textColor: textColor,
            subTextColor: subTextColor,
            accentColor: accentColor,
            bio: bio,
            onEdit: () => _openEditProfile(userProfile),
          );

          final Widget skillsCard = _buildSkillsCard(
            isDark: isDark,
            cardColor: cardColor,
            textColor: textColor,
            subTextColor: subTextColor,
            accentColor: accentColor,
            skills: skills,
            onEdit: () => _openEditProfile(userProfile),
          );

          final Widget careerCard = _buildCareerJourneyCard(
            isDark: isDark,
            cardColor: cardColor,
            textColor: textColor,
            subTextColor: subTextColor,
            accentColor: accentColor,
            jobTitle: jobTitle,
            org: org,
            programme: programme,
            year: year,
            onEdit: () => _openEditProfile(userProfile),
          );

          final Widget contactCard = _buildContactCard(
            isDark: isDark,
            cardColor: cardColor,
            textColor: textColor,
            subTextColor: subTextColor,
            accentColor: accentColor,
            email: email,
          );

          final Widget settingsCard = _buildSettingsCard(
            isDark: isDark,
            cardColor: cardColor,
            textColor: textColor,
            subTextColor: subTextColor,
            accentColor: accentColor,
          );

          return RefreshIndicator(
            onRefresh: () async => ref
                .read(profileProvider.notifier)
                .loadProfile(isRefresh: true),
            color: primaryColor,
            edgeOffset: topPadding + 40,
            child: SingleChildScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              child: Stack(
                children: [
                  _buildHeroBanner(height: heroHeight),
                  Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: isWide ? 1080 : 680,
                      ),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          isWide ? 24 : 16,
                          topPadding + (isWide ? 76 : 64),
                          isWide ? 24 : 16,
                          120,
                        ),
                        child: isWide
                            ? Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    flex: 42,
                                    child: Column(
                                      children: [
                                        identityCard,
                                        const SizedBox(height: 18),
                                        digitalPassCard,
                                        const SizedBox(height: 18),
                                        contactCard,
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 22),
                                  Expanded(
                                    flex: 58,
                                    child: Column(
                                      children: [
                                        if (strengthCard != null) ...[
                                          strengthCard,
                                          const SizedBox(height: 18),
                                        ],
                                        aboutCard,
                                        const SizedBox(height: 18),
                                        skillsCard,
                                        const SizedBox(height: 18),
                                        careerCard,
                                        const SizedBox(height: 18),
                                        settingsCard,
                                      ],
                                    ),
                                  ),
                                ],
                              )
                            : Column(
                                children: [
                                  identityCard,
                                  const SizedBox(height: 16),
                                  digitalPassCard,
                                  const SizedBox(height: 16),
                                  if (strengthCard != null) ...[
                                    strengthCard,
                                    const SizedBox(height: 16),
                                  ],
                                  aboutCard,
                                  const SizedBox(height: 16),
                                  skillsCard,
                                  const SizedBox(height: 16),
                                  careerCard,
                                  const SizedBox(height: 16),
                                  contactCard,
                                  const SizedBox(height: 16),
                                  settingsCard,
                                ],
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildAppBarCircleAction({
    required IconData icon,
    required String tooltip,
    required bool isScrolled,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    final Color bgColor = isScrolled
        ? (isDark
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.black.withValues(alpha: 0.05))
        : Colors.black.withValues(alpha: 0.22);
    final Color iconColor = isScrolled
        ? (isDark ? Colors.white : const Color(0xFF111827))
        : Colors.white;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: bgColor,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 38,
              height: 38,
              child: Icon(icon, size: 19, color: iconColor),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroBanner({required double height}) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      child: Container(
        height: height,
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [_deepEmerald, _brandEmerald, _brightEmerald],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              top: -55,
              right: -35,
              child: Container(
                width: 210,
                height: 210,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      _champagneGold.withValues(alpha: 0.22),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -75,
              left: -40,
              child: Container(
                width: 230,
                height: 230,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Colors.white.withValues(alpha: 0.14),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              right: 28,
              bottom: 18,
              child: Icon(
                Icons.account_balance_rounded,
                size: 86,
                color: Colors.white.withValues(alpha: 0.06),
              ),
            ),
          ],
        ),
      ),
    );
  }

  BoxDecoration _surfaceCardDecoration({
    required bool isDark,
    required Color cardColor,
    double radius = 20,
  }) {
    return BoxDecoration(
      color: cardColor,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: isDark
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.black.withValues(alpha: 0.06),
      ),
      boxShadow: [
        if (!isDark)
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.045),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
      ],
    );
  }

  Widget _buildIdentityCard({
    required BuildContext context,
    required bool isDark,
    required Color cardColor,
    required Color textColor,
    required Color subTextColor,
    required Color accentColor,
    required String fullName,
    required String headline,
    required String programme,
    required String year,
    required String statusText,
    required Color statusColor,
    required bool isAdmin,
    required bool isVerified,
    required double completion,
    required int completionInt,
    required String? profilePicString,
    required ImageProvider? profileImgProvider,
    required VoidCallback onEdit,
    required VoidCallback onShare,
  }) {
    final bool hasViewablePhoto = () {
      final cleanPic = (profilePicString ?? '').toLowerCase().trim();
      return cleanPic.isNotEmpty &&
          !cleanPic.contains('profile/picture') &&
          !cleanPic.contains('default-user');
    }();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      decoration: _surfaceCardDecoration(
        isDark: isDark,
        cardColor: cardColor,
        radius: 24,
      ),
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 112,
                height: 112,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.0, end: completion),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (_, value, __) => CircularProgressIndicator(
                    value: value,
                    strokeWidth: 4,
                    strokeCap: StrokeCap.round,
                    backgroundColor: isDark
                        ? Colors.white.withValues(alpha: 0.1)
                        : _brandEmerald.withValues(alpha: 0.12),
                    color: completionInt >= 100
                        ? _champagneGold
                        : const Color(0xFFF59E0B),
                  ),
                ),
              ),
              GestureDetector(
                onTap: () {
                  if (hasViewablePhoto) {
                    Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute(
                        builder: (_) => FullScreenImage(
                          imageUrl: profilePicString,
                          heroTag: 'my_profile_pic',
                        ),
                      ),
                    );
                  } else {
                    onEdit();
                  }
                },
                child: Hero(
                  tag: 'my_profile_pic',
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: cardColor,
                    ),
                    child: CircleAvatar(
                      radius: 47,
                      backgroundColor:
                          isDark ? Colors.grey[800] : Colors.grey[200],
                      backgroundImage: profileImgProvider,
                      onBackgroundImageError:
                          profileImgProvider != null ? (_, __) {} : null,
                      child: profileImgProvider == null
                          ? Icon(
                              Icons.person_rounded,
                              size: 52,
                              color: Colors.grey[400],
                            )
                          : null,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 6,
                bottom: 6,
                child: Tooltip(
                  message: statusText,
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                      border: Border.all(color: cardColor, width: 3),
                      boxShadow: [
                        BoxShadow(
                          color: statusColor.withValues(alpha: 0.45),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 2,
                bottom: 2,
                child: Material(
                  color: _brandEmerald,
                  shape: CircleBorder(
                    side: BorderSide(color: cardColor, width: 2.5),
                  ),
                  elevation: 2,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: onEdit,
                    child: const SizedBox(
                      width: 32,
                      height: 32,
                      child: Icon(
                        Icons.camera_alt_rounded,
                        size: 15,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  fullName,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.text(
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                    color: textColor,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              if (isVerified) ...[
                const SizedBox(width: 6),
                const Tooltip(
                  message: "Verified ASCON Alumnus",
                  child: Icon(
                    Icons.verified_rounded,
                    size: 20,
                    color: Color(0xFF16A34A),
                  ),
                ),
              ],
            ],
          ),
          if (headline.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              headline,
              textAlign: TextAlign.center,
              style: AppFonts.text(
                fontSize: 13.5,
                color: subTextColor,
                fontWeight: FontWeight.w500,
                height: 1.35,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: statusColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
              if (isAdmin)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.shield_rounded,
                        size: 12,
                        color: Color(0xFFD97706),
                      ),
                      SizedBox(width: 4),
                      Text(
                        "Executive Admin",
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFD97706),
                        ),
                      ),
                    ],
                  ),
                ),
              if (completionInt >= 100)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _champagneGold.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.workspace_premium_rounded,
                        size: 13,
                        color: isDark
                            ? _champagneGold
                            : const Color(0xFFB45309),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        "100% Complete",
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? _champagneGold
                              : const Color(0xFFB45309),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildBadge(
                Icons.school_rounded,
                programme,
                isPlaceholder: programme == 'Add Programme',
                isDark: isDark,
                accentColor: accentColor,
                onTap: programme == 'Add Programme' ? onEdit : null,
              ),
              _buildBadge(
                Icons.calendar_month_rounded,
                year == 'N/A' ? 'Add Class Year' : 'Class of $year',
                isPlaceholder: year == 'N/A',
                isDark: isDark,
                accentColor: accentColor,
                onTap: year == 'N/A' ? onEdit : null,
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: FilledButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_rounded, size: 17),
                  label: const Text(
                    "Edit Profile",
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: _brandEmerald,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: OutlinedButton.icon(
                  onPressed: onShare,
                  icon: Icon(Icons.ios_share_rounded,
                      size: 16, color: accentColor),
                  label: Text(
                    "Share",
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      color: accentColor,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    side: BorderSide(
                      color: accentColor.withValues(alpha: 0.35),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDigitalAlumniPass({
    required String fullName,
    required String programme,
    required String year,
    required String alumniId,
    required bool isAdmin,
    required bool isVerified,
    required VoidCallback? onCopyId,
    required VoidCallback onShare,
  }) {
    final String displayId = alumniId.isNotEmpty ? alumniId : "Pending ID";
    final String cohortLabel = year != 'N/A' ? "CLASS OF $year" : "ALUMNI NETWORK";

    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [
              Color(0xFF092A1B),
              Color(0xFF144E32),
              Color(0xFF0E3924),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: _champagneGold.withValues(alpha: 0.42),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF092A1B).withValues(alpha: 0.25),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              top: -45,
              right: -35,
              child: Container(
                width: 150,
                height: 150,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      _champagneGold.withValues(alpha: 0.22),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -55,
              left: -25,
              child: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Colors.white.withValues(alpha: 0.1),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: _champagneGold.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _champagneGold.withValues(alpha: 0.4),
                          ),
                        ),
                        child: const Icon(
                          Icons.workspace_premium_rounded,
                          size: 16,
                          color: _champagneGold,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "ASCON ALUMNI PASS",
                              style: AppFonts.text(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.4,
                                color: _champagneGold,
                              ),
                            ),
                            Text(
                              cohortLabel,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.8,
                                color: Colors.white.withValues(alpha: 0.65),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.18),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isAdmin
                                  ? Icons.shield_rounded
                                  : (isVerified
                                      ? Icons.verified_rounded
                                      : Icons.badge_outlined),
                              size: 12,
                              color: _champagneGold,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isAdmin
                                  ? "ADMIN"
                                  : (isVerified ? "VERIFIED" : "MEMBER"),
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.7,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    fullName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.text(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    programme == 'Add Programme'
                        ? 'Administrative Staff College of Nigeria'
                        : programme,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.white.withValues(alpha: 0.78),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.24),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.1),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "ALUMNI ID",
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.1,
                                  color: Colors.white.withValues(alpha: 0.6),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                displayId,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.0,
                                  color: _champagneGold,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (onCopyId != null)
                          InkWell(
                            onTap: onCopyId,
                            borderRadius: BorderRadius.circular(10),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: _copiedAlumniId
                                    ? const Color(0xFF16A34A)
                                    : Colors.white.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _copiedAlumniId
                                        ? Icons.check_rounded
                                        : Icons.copy_rounded,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    _copiedAlumniId ? "Copied" : "Copy",
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: onShare,
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.all(7),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.share_rounded,
                              size: 15,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileStrengthCard({
    required bool isDark,
    required Color cardColor,
    required Color textColor,
    required Color subTextColor,
    required Color accentColor,
    required double completion,
    required int completionInt,
    required List<String> missingItems,
    required VoidCallback onTapAction,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: _surfaceCardDecoration(isDark: isDark, cardColor: cardColor),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.bolt_rounded,
                  size: 18,
                  color: Color(0xFFD97706),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Profile Strength",
                      style: AppFonts.text(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                      ),
                    ),
                    Text(
                      "Complete your profile to boost alumni discovery",
                      style: TextStyle(fontSize: 12, color: subTextColor),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  "$completionInt%",
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: accentColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.0, end: completion),
              duration: const Duration(milliseconds: 650),
              curve: Curves.easeOutCubic,
              builder: (_, value, __) => LinearProgressIndicator(
                value: value,
                minHeight: 8,
                backgroundColor: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.06),
                color: _brandEmerald,
              ),
            ),
          ),
          if (missingItems.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: missingItems
                  .map(
                    (label) => ActionChip(
                      onPressed: onTapAction,
                      avatar: Icon(
                        Icons.add_circle_outline_rounded,
                        size: 15,
                        color: accentColor,
                      ),
                      label: Text(
                        label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: accentColor,
                        ),
                      ),
                      backgroundColor: accentColor.withValues(alpha: 0.09),
                      side: BorderSide(
                        color: accentColor.withValues(alpha: 0.22),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSectionHeader({
    required IconData icon,
    required String title,
    required Color accentColor,
    required bool isDark,
    Widget? trailing,
  }) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: isDark ? 0.16 : 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 17, color: accentColor),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: AppFonts.text(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              color: accentColor,
            ),
          ),
        ),
        if (trailing != null) trailing,
      ],
    );
  }

  Widget _buildAboutCard({
    required bool isDark,
    required Color cardColor,
    required Color textColor,
    required Color subTextColor,
    required Color accentColor,
    required String bio,
    required VoidCallback onEdit,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _surfaceCardDecoration(isDark: isDark, cardColor: cardColor),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(
            icon: Icons.person_outline_rounded,
            title: "About Me",
            accentColor: accentColor,
            isDark: isDark,
            trailing: IconButton(
              icon: Icon(Icons.edit_outlined, size: 18, color: subTextColor),
              tooltip: "Edit Bio",
              visualDensity: VisualDensity.compact,
              onPressed: onEdit,
            ),
          ),
          const SizedBox(height: 12),
          if (bio.isNotEmpty)
            Text(
              bio,
              style: AppFonts.text(
                fontSize: 14.5,
                color: textColor,
                height: 1.55,
              ),
            )
          else
            InkWell(
              onTap: onEdit,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.18),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.auto_awesome_outlined,
                        size: 18, color: accentColor),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        "Add a brief executive bio so fellow alumni can connect with you.",
                        style: TextStyle(
                          fontSize: 13,
                          color: subTextColor,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSkillsCard({
    required bool isDark,
    required Color cardColor,
    required Color textColor,
    required Color subTextColor,
    required Color accentColor,
    required List<String> skills,
    required VoidCallback onEdit,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _surfaceCardDecoration(isDark: isDark, cardColor: cardColor),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(
            icon: Icons.psychology_outlined,
            title: "Skills & Expertise",
            accentColor: accentColor,
            isDark: isDark,
            trailing: TextButton.icon(
              onPressed: onEdit,
              icon: Icon(Icons.add_rounded, size: 16, color: accentColor),
              label: Text(
                skills.isEmpty ? "Add" : "Edit",
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: accentColor,
                ),
              ),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (skills.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: skills
                  .map(
                    (skill) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(
                          alpha: isDark ? 0.16 : 0.09,
                        ),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: accentColor.withValues(alpha: 0.2),
                        ),
                      ),
                      child: Text(
                        skill,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: accentColor,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            )
          else
            InkWell(
              onTap: onEdit,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.18),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.add_task_rounded, size: 18, color: accentColor),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        "Add your core skills to unlock smarter alumni recommendations.",
                        style: TextStyle(
                          fontSize: 13,
                          color: subTextColor,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCareerJourneyCard({
    required bool isDark,
    required Color cardColor,
    required Color textColor,
    required Color subTextColor,
    required Color accentColor,
    required String jobTitle,
    required String org,
    required String programme,
    required String year,
    required VoidCallback onEdit,
  }) {
    final bool hasCareer = jobTitle.isNotEmpty || org.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _surfaceCardDecoration(isDark: isDark, cardColor: cardColor),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(
            icon: Icons.timeline_rounded,
            title: "Career & ASCON Journey",
            accentColor: accentColor,
            isDark: isDark,
            trailing: IconButton(
              icon: Icon(Icons.edit_outlined, size: 18, color: subTextColor),
              tooltip: "Edit Career",
              visualDensity: VisualDensity.compact,
              onPressed: onEdit,
            ),
          ),
          const SizedBox(height: 18),
          if (hasCareer)
            _buildTimelineItem(
              icon: Icons.work_outline_rounded,
              title: jobTitle.isNotEmpty ? jobTitle : "Executive Member",
              subtitle: org.isNotEmpty ? org : "ASCON Alumni Network",
              date: "Present",
              isFirst: true,
              isLast: false,
              isActive: true,
              lineColor: accentColor,
              isDark: isDark,
              textColor: textColor,
              subTextColor: subTextColor,
            ),
          _buildTimelineItem(
            icon: Icons.school_outlined,
            title: "ASCON Alumnus",
            subtitle: programme == 'Add Programme'
                ? 'Administrative Staff College of Nigeria'
                : programme,
            date: year == 'N/A' ? 'Cohort' : year,
            isFirst: !hasCareer,
            isLast: true,
            isActive: !hasCareer,
            lineColor: accentColor,
            isDark: isDark,
            textColor: textColor,
            subTextColor: subTextColor,
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required String date,
    required bool isFirst,
    required bool isLast,
    required bool isActive,
    required Color lineColor,
    required bool isDark,
    required Color textColor,
    required Color subTextColor,
  }) {
    final Color railColor = isDark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.grey.withValues(alpha: 0.28);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 58,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                date,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 11.5,
                  color: isActive ? lineColor : subTextColor,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Column(
            children: [
              Container(
                width: 2,
                height: 10,
                color: isFirst ? Colors.transparent : railColor,
              ),
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: isActive
                      ? lineColor
                      : (isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.grey.withValues(alpha: 0.14)),
                  shape: BoxShape.circle,
                  boxShadow: isActive
                      ? [
                          BoxShadow(
                            color: lineColor.withValues(alpha: 0.35),
                            blurRadius: 8,
                          ),
                        ]
                      : null,
                ),
                child: Icon(
                  icon,
                  size: 14,
                  color: isActive ? Colors.white : subTextColor,
                ),
              ),
              Expanded(
                child: Container(
                  width: 2,
                  color: isLast ? Colors.transparent : railColor,
                ),
              ),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 6, bottom: isLast ? 4 : 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppFonts.text(
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 13,
                      color: subTextColor,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContactCard({
    required bool isDark,
    required Color cardColor,
    required Color textColor,
    required Color subTextColor,
    required Color accentColor,
    required String email,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _surfaceCardDecoration(isDark: isDark, cardColor: cardColor),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(
            icon: Icons.contact_mail_outlined,
            title: "Contact Information",
            accentColor: accentColor,
            isDark: isDark,
          ),
          const SizedBox(height: 14),
          InkWell(
            onTap: email != 'No Email'
                ? () => _copyToClipboard(email, label: 'Email')
                : null,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.black.withValues(alpha: 0.025),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.email_outlined,
                      color: accentColor,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Email Address",
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: subTextColor,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: textColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (email != 'No Email')
                    Icon(
                      Icons.copy_rounded,
                      size: 16,
                      color: subTextColor,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsCard({
    required bool isDark,
    required Color cardColor,
    required Color textColor,
    required Color subTextColor,
    required Color accentColor,
  }) {
    final Color dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _surfaceCardDecoration(isDark: isDark, cardColor: cardColor),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(
            icon: Icons.tune_rounded,
            title: "Preferences & Account",
            accentColor: accentColor,
            isDark: isDark,
          ),
          const SizedBox(height: 14),
          if (!kIsWeb) ...[
            _buildSettingRow(
              icon: Icons.notifications_active_outlined,
              iconColor: accentColor,
              iconBg: accentColor.withValues(alpha: 0.12),
              title: "Push Notifications",
              subtitle: _notificationsEnabled ? "Enabled" : "Disabled",
              subtitleColor: _notificationsEnabled ? Colors.green : Colors.red,
              textColor: textColor,
              trailing: Icon(
                Icons.arrow_forward_ios_rounded,
                size: 14,
                color: subTextColor,
              ),
              onTap: _handleNotificationPermission,
            ),
            Divider(height: 22, color: dividerColor),
          ],
          if (_biometricsAvailable && !kIsWeb) ...[
            _buildSettingRow(
              icon: Icons.fingerprint_rounded,
              iconColor: accentColor,
              iconBg: accentColor.withValues(alpha: 0.12),
              title: "Biometric Login",
              subtitle: _biometricsEnabled ? "Enabled" : "Disabled",
              subtitleColor: _biometricsEnabled ? Colors.green : subTextColor,
              textColor: textColor,
              trailing: Switch(
                value: _biometricsEnabled,
                thumbColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? accentColor
                      : null,
                ),
                onChanged: _toggleBiometrics,
              ),
              onTap: () => _toggleBiometrics(!_biometricsEnabled),
            ),
            Divider(height: 22, color: dividerColor),
          ],
          _buildSettingRow(
            icon: Icons.logout_rounded,
            iconColor: isDark ? Colors.white70 : const Color(0xFF374151),
            iconBg: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.05),
            title: _isLoggingOut ? "Signing out..." : "Sign Out",
            subtitle: "Log out on this device",
            subtitleColor: subTextColor,
            textColor: textColor,
            trailing: _isLoggingOut
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 14,
                    color: subTextColor,
                  ),
            onTap: _isLoggingOut ? null : _logout,
          ),
          Divider(height: 22, color: dividerColor),
          _buildSettingRow(
            icon: Icons.delete_forever_outlined,
            iconColor: Colors.red,
            iconBg: Colors.red.withValues(alpha: 0.12),
            title: "Delete Account",
            titleColor: Colors.red,
            subtitle: _isDeletingAccount
                ? "Deleting account..."
                : "Permanently remove your account and data",
            subtitleColor: subTextColor,
            textColor: textColor,
            trailing: _isDeletingAccount
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.red,
                    ),
                  )
                : Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 14,
                    color: subTextColor,
                  ),
            onTap: _isDeletingAccount ? null : _deleteAccount,
          ),
        ],
      ),
    );
  }

  Widget _buildSettingRow({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    Color? titleColor,
    required String subtitle,
    required Color subtitleColor,
    required Color textColor,
    required Widget trailing,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: iconColor, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: titleColor ?? textColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: subtitleColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing,
          ],
        ),
      ),
    );
  }

  Widget _buildBadge(
    IconData icon,
    String text, {
    required bool isPlaceholder,
    required bool isDark,
    required Color accentColor,
    VoidCallback? onTap,
  }) {
    final Color fgColor = isPlaceholder
        ? (isDark ? Colors.orange[300]! : Colors.orange[800]!)
        : accentColor;
    final Color bgColor = isPlaceholder
        ? (isDark
            ? Colors.orange[900]!.withValues(alpha: 0.3)
            : Colors.orange[50]!)
        : accentColor.withValues(alpha: isDark ? 0.16 : 0.1);
    final Color borderColor = isPlaceholder
        ? Colors.orange.withValues(alpha: 0.35)
        : accentColor.withValues(alpha: 0.18);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13.5, color: fgColor),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: fgColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}