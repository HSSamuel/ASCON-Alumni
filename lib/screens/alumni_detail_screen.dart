import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:ascon_mobile/config/theme.dart';

import '../config.dart';
import '../services/data_service.dart';
import '../services/socket_service.dart';
import '../utils/call_utils.dart';
import '../utils/presence_formatter.dart';
import '../viewmodels/profile_view_model.dart';
import '../widgets/full_screen_image.dart';
import '../widgets/robust_avatar.dart';
import 'chat_screen.dart';

class AlumniDetailScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic> alumniData;

  const AlumniDetailScreen({super.key, required this.alumniData});

  @override
  ConsumerState<AlumniDetailScreen> createState() => _AlumniDetailScreenState();
}

class _AlumniDetailScreenState extends ConsumerState<AlumniDetailScreen> {
  static const Color _deepEmerald = Color(0xFF0B3521);
  static const Color _brandEmerald = Color(0xFF1B5E3A);
  static const Color _brightEmerald = Color(0xFF2B7A50);
  static const Color _champagneGold = Color(0xFFE6C367);

  final DataService _dataService = DataService();
  late final ScrollController _scrollController;
  late final String _zoomHeroTag;

  late Map<String, dynamic> _currentAlumniData;

  bool _isScrolled = false;
  bool _isLoadingFullProfile = true;
  bool _profileExists = true;
  bool _copiedAlumniId = false;

  late bool _isOnline;
  String? _lastSeen;

  StreamSubscription? _statusSubscription;
  Timer? _copyResetTimer;

  Box? get _cacheBox =>
      Hive.isBoxOpen('ascon_cache') ? Hive.box('ascon_cache') : null;

  @override
  void initState() {
    super.initState();
    _currentAlumniData = Map<String, dynamic>.from(widget.alumniData);
    _zoomHeroTag =
        'zoom_profile_${_currentAlumniData['_id'] ?? _currentAlumniData['userId'] ?? identityHashCode(this)}';

    _isOnline = _currentAlumniData['isOnline'] == true;
    _lastSeen = _currentAlumniData['lastSeen']?.toString();

    _scrollController = ScrollController()..addListener(_onScroll);

    _fetchFullDetails();
    _setupSocketListeners();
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
    _statusSubscription?.cancel();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _fetchFullDetails() async {
    final String lookupId =
        (_currentAlumniData['userId'] ?? _currentAlumniData['_id'] ?? '')
            .toString()
            .trim();

    if (lookupId.isEmpty) {
      if (mounted) {
        setState(() {
          _isLoadingFullProfile = false;
          _profileExists = false;
        });
      }
      return;
    }

    // Zero-delay Hive cache injection
    final cacheBox = _cacheBox;
    final String cacheKey = 'alumni_profile_$lookupId';
    final dynamic cachedDataString = cacheBox?.get(cacheKey);

    if (cachedDataString is String && cachedDataString.isNotEmpty) {
      try {
        final decoded = jsonDecode(cachedDataString);
        if (decoded is Map && mounted) {
          final cachedMap = Map<String, dynamic>.from(decoded);
          setState(() {
            _currentAlumniData.addAll(cachedMap);
            if (cachedMap.containsKey('lastSeen')) {
              _lastSeen = cachedMap['lastSeen']?.toString();
            }
            _isLoadingFullProfile = false;
          });
        }
      } catch (e) {
        debugPrint("Cache read error: $e");
      }
    }

    final fullData = await _dataService.fetchAlumniById(lookupId);

    if (!mounted) return;

    if (fullData == null) {
      if (_isLoadingFullProfile) {
        final String existingName =
            (_currentAlumniData['fullName'] ?? '').toString().trim();
        setState(() {
          _isLoadingFullProfile = false;
          if (existingName.isEmpty || existingName == 'Alumni') {
            _profileExists = false;
          }
        });
      }
      return;
    }

    await cacheBox?.put(cacheKey, jsonEncode(fullData));
    if (!mounted) return;

    setState(() {
      _currentAlumniData.addAll(fullData);

      if (fullData.containsKey('isOnline')) {
        _isOnline = fullData['isOnline'] == true;
      }
      if (fullData.containsKey('lastSeen')) {
        _lastSeen = fullData['lastSeen']?.toString();
      }

      _isLoadingFullProfile = false;
      _profileExists = true;
    });

    SocketService().checkUserStatus(lookupId);
  }

  void _setupSocketListeners() {
    final String targetUserId =
        (_currentAlumniData['userId'] ?? _currentAlumniData['_id'] ?? '')
            .toString()
            .trim();
    if (targetUserId.isEmpty) return;

    SocketService().checkUserStatus(targetUserId);

    _statusSubscription = SocketService().userStatusStream.listen((data) {
      if (!mounted) return;
      if (data['userId']?.toString() == targetUserId) {
        setState(() {
          _isOnline = data['isOnline'] == true;
          if (data['lastSeen'] != null) {
            _lastSeen = data['lastSeen'].toString();
          }
        });
      }
    });
  }

  Future<void> _onRefresh() async {
    setState(() => _isLoadingFullProfile = true);

    await _fetchFullDetails();

    final String targetUserId =
        (_currentAlumniData['userId'] ?? _currentAlumniData['_id'] ?? '')
            .toString()
            .trim();
    if (targetUserId.isNotEmpty) {
      SocketService().checkUserStatus(targetUserId);
    }
  }

  Future<void> _launchURL(String urlString) async {
    if (urlString.isEmpty) return;
    final Uri url = Uri.parse(urlString);
    try {
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        debugPrint('Could not launch $url');
      }
    } catch (e) {
      debugPrint("Error launching URL: $e");
    }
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

  Future<void> _shareAlumnus({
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

  void _openChat({
    required String viewedId,
    required String fullName,
    required String imageString,
  }) {
    if (viewedId.isEmpty) return;
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          receiverId: viewedId,
          receiverName: fullName,
          receiverProfilePic: imageString,
          isOnline: _isOnline,
          lastSeen: _lastSeen,
        ),
      ),
    );
  }

  void _startVoiceCall() {
    final String targetId =
        (_currentAlumniData['userId'] ?? _currentAlumniData['_id'] ?? '')
            .toString()
            .trim();
    if (targetId.isEmpty) return;

    final String fullName =
        _currentAlumniData['fullName']?.toString() ?? 'Alumni Member';
    final String? profilePic = _currentAlumniData['profilePicture']?.toString();
    final String uniqueChannel = generateCallChannelName();

    final userProfile = ref.read(profileProvider).userProfile;
    final String currentUserName =
        userProfile?['fullName']?.toString() ?? "Alumni User";
    final String? currentUserAvatar = userProfile?['profilePicture']?.toString();

    context.push('/call', extra: {
      'isGroupCall': false,
      'isVideoCall': false,
      'remoteName': fullName,
      'remoteId': targetId,
      'channelName': uniqueChannel,
      'remoteAvatar': profilePic,
      'isIncoming': false,
      'currentUserName': currentUserName,
      'currentUserAvatar': currentUserAvatar,
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;
    final cardColor = Theme.of(context).cardColor;
    final accentColor = isDark ? Colors.green[300]! : _brandEmerald;
    final textColor =
        Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black87;
    final subTextColor =
        Theme.of(context).textTheme.bodyMedium?.color ?? Colors.grey;

    final myProfile = ref.watch(profileProvider).userProfile;
    final String myId =
        (myProfile?['userId'] ?? myProfile?['_id'] ?? '').toString().trim();
    final String viewedId =
        (_currentAlumniData['userId'] ?? _currentAlumniData['_id'] ?? '')
            .toString()
            .trim();
    final bool isOwnProfile = myId.isNotEmpty && myId == viewedId;

    final String fullName =
        (_currentAlumniData['fullName']?.toString().trim().isNotEmpty == true)
            ? _currentAlumniData['fullName'].toString().trim()
            : 'Unknown Alumnus';
    final String job = _currentAlumniData['jobTitle']?.toString().trim() ?? '';
    final String org =
        _currentAlumniData['organization']?.toString().trim() ?? '';
    final String headline = job.isNotEmpty && org.isNotEmpty
        ? '$job • $org'
        : (job.isNotEmpty ? job : org);

    final List<String> skills = _currentAlumniData['skills'] is List
        ? (_currentAlumniData['skills'] as List)
            .map((e) => e?.toString().trim() ?? '')
            .where((e) => e.isNotEmpty)
            .toList()
        : const [];

    final String rawBio = _currentAlumniData['bio']?.toString().trim() ?? '';
    final bool hasBio = rawBio.isNotEmpty;
    final String bioText = hasBio
        ? rawBio
        : (_isLoadingFullProfile
            ? 'Loading biography...'
            : 'No biography provided yet.');

    final String statusText = PresenceFormatter.getStatusText(
      isOnline: _isOnline,
      lastSeen: _lastSeen,
    );
    final Color statusColor = PresenceFormatter.getStatusColor(_isOnline);

    final String email = _currentAlumniData['email']?.toString().trim() ?? '';
    final String alumniId =
        _currentAlumniData['alumniId']?.toString().trim() ?? '';
    final bool isVerified = _currentAlumniData['isVerified'] == true;

    final String rawYear =
        _currentAlumniData['yearOfAttendance']?.toString().trim() ?? '';
    final bool isGeneralYear = rawYear.isEmpty ||
        rawYear == 'null' ||
        rawYear == 'Unknown' ||
        rawYear == 'Others' ||
        rawYear == 'General';
    final String yearBadgeText =
        isGeneralYear ? 'General Alumni' : 'Class of $rawYear';

    final String imageString =
        _currentAlumniData['profilePicture']?.toString().trim() ?? '';

    final String rawProg =
        (_currentAlumniData['programmeTitle'] ?? '').toString().trim();
    final String customProg =
        (_currentAlumniData['customProgramme'] ?? '').toString().trim();
    final String resolvedProg =
        (rawProg == 'Other' && customProg.isNotEmpty) ? customProg : rawProg;
    final String programme = resolvedProg.isNotEmpty
        ? resolvedProg
        : (_isLoadingFullProfile ? 'Loading...' : 'Not Specified');

    if (!_profileExists && !_isLoadingFullProfile) {
      return Scaffold(
        backgroundColor: scaffoldBg,
        appBar: AppBar(
          title: Text(
            "Alumni Profile",
            style: AppFonts.text(fontWeight: FontWeight.w700),
          ),
          backgroundColor: _brandEmerald,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 420),
              padding: const EdgeInsets.all(28),
              decoration: _surfaceCardDecoration(
                isDark: isDark,
                cardColor: cardColor,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.person_off_outlined,
                      size: 40,
                      color: accentColor,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    "Profile Unavailable",
                    style: AppFonts.text(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    "This alumnus profile could not be loaded right now.",
                    textAlign: TextAlign.center,
                    style: AppFonts.text(
                      fontSize: 13.5,
                      color: subTextColor,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: const Text("Go Back"),
                    style: FilledButton.styleFrom(
                      backgroundColor: _brandEmerald,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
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

    final double topPadding = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: scaffoldBg,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: _isScrolled ? cardColor : Colors.transparent,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: _isScrolled
            ? (isDark
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark)
            : SystemUiOverlayStyle.light,
        leadingWidth: 56,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Center(
            child: _buildAppBarCircleAction(
              icon: Icons.arrow_back_rounded,
              tooltip: "Back",
              isScrolled: _isScrolled,
              isDark: isDark,
              onTap: () => Navigator.pop(context),
            ),
          ),
        ),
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
        titleSpacing: 6,
        title: AnimatedOpacity(
          opacity: _isScrolled ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 200),
          child: Row(
            children: [
              RobustAvatar(
                imageUrl: imageString,
                radius: 16,
                isDark: isDark,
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
          if (_isScrolled && !isOwnProfile)
            _buildAppBarCircleAction(
              icon: Icons.chat_bubble_outline_rounded,
              tooltip: "Message",
              isScrolled: true,
              isDark: isDark,
              onTap: () => _openChat(
                viewedId: viewedId,
                fullName: fullName,
                imageString: imageString,
              ),
            ),
          _buildAppBarCircleAction(
            icon: Icons.share_outlined,
            tooltip: "Share Profile",
            isScrolled: _isScrolled,
            isDark: isDark,
            onTap: () => _shareAlumnus(
              userId: viewedId,
              fullName: fullName,
            ),
          ),
          const SizedBox(width: 10),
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
            yearBadgeText: yearBadgeText,
            statusText: statusText,
            statusColor: statusColor,
            isVerified: isVerified,
            isOwnProfile: isOwnProfile,
            imageString: imageString,
            email: email,
            onMessage: () => _openChat(
              viewedId: viewedId,
              fullName: fullName,
              imageString: imageString,
            ),
            onVoiceCall: _startVoiceCall,
            onEmail: email.isNotEmpty ? () => _launchURL("mailto:$email") : null,
          );

          final Widget credentialCard = _buildCredentialCard(
            fullName: fullName,
            programme: programme,
            yearBadgeText: yearBadgeText,
            alumniId: alumniId,
            isVerified: isVerified,
            onCopyId: alumniId.isNotEmpty
                ? () => _copyToClipboard(
                      alumniId,
                      label: 'Alumni ID',
                      isAlumniId: true,
                    )
                : null,
          );

          final Widget aboutCard = _buildAboutCard(
            isDark: isDark,
            cardColor: cardColor,
            textColor: textColor,
            subTextColor: subTextColor,
            accentColor: accentColor,
            bioText: bioText,
            hasBio: hasBio,
          );

          final Widget? skillsCard = skills.isNotEmpty
              ? _buildSkillsCard(
                  isDark: isDark,
                  cardColor: cardColor,
                  accentColor: accentColor,
                  skills: skills,
                )
              : null;

          final Widget journeyCard = _buildCareerJourneyCard(
            isDark: isDark,
            cardColor: cardColor,
            textColor: textColor,
            subTextColor: subTextColor,
            accentColor: accentColor,
            job: job,
            org: org,
            programme: programme,
            rawYear: rawYear,
            isGeneralYear: isGeneralYear,
          );

          final Widget? contactCard = email.isNotEmpty
              ? _buildContactCard(
                  isDark: isDark,
                  cardColor: cardColor,
                  textColor: textColor,
                  subTextColor: subTextColor,
                  accentColor: accentColor,
                  email: email,
                )
              : null;

          return RefreshIndicator(
            onRefresh: _onRefresh,
            color: accentColor,
            backgroundColor: cardColor,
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
                          64,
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
                                        credentialCard,
                                        if (contactCard != null) ...[
                                          const SizedBox(height: 18),
                                          contactCard,
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 22),
                                  Expanded(
                                    flex: 58,
                                    child: Column(
                                      children: [
                                        aboutCard,
                                        if (skillsCard != null) ...[
                                          const SizedBox(height: 18),
                                          skillsCard,
                                        ],
                                        const SizedBox(height: 18),
                                        journeyCard,
                                      ],
                                    ),
                                  ),
                                ],
                              )
                            : Column(
                                children: [
                                  identityCard,
                                  const SizedBox(height: 16),
                                  aboutCard,
                                  if (skillsCard != null) ...[
                                    const SizedBox(height: 16),
                                    skillsCard,
                                  ],
                                  const SizedBox(height: 16),
                                  journeyCard,
                                  const SizedBox(height: 16),
                                  credentialCard,
                                  if (contactCard != null) ...[
                                    const SizedBox(height: 16),
                                    contactCard,
                                  ],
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
        : Colors.black.withValues(alpha: 0.24);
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
    required String yearBadgeText,
    required String statusText,
    required Color statusColor,
    required bool isVerified,
    required bool isOwnProfile,
    required String imageString,
    required String email,
    required VoidCallback onMessage,
    required VoidCallback onVoiceCall,
    required VoidCallback? onEmail,
  }) {
    final bool hasViewablePhoto = () {
      final cleanImg = imageString.toLowerCase().trim();
      return cleanImg.isNotEmpty &&
          !cleanImg.contains('profile/picture') &&
          !cleanImg.contains('default-user') &&
          (cleanImg.startsWith('http') || cleanImg.length > 100);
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
              Container(
                padding: const EdgeInsets.all(3.5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: isVerified
                        ? const [_champagneGold, Color(0xFFD97706)]
                        : [
                            accentColor.withValues(alpha: 0.45),
                            accentColor.withValues(alpha: 0.15),
                          ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: hasViewablePhoto
                      ? () {
                          Navigator.of(context, rootNavigator: true).push(
                            MaterialPageRoute(
                              builder: (_) => FullScreenImage(
                                imageUrl: imageString,
                                heroTag: _zoomHeroTag,
                              ),
                            ),
                          );
                        }
                      : null,
                  child: Hero(
                    tag: _zoomHeroTag,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: cardColor,
                      ),
                      child: RobustAvatar(
                        imageUrl: imageString,
                        radius: 47,
                        isDark: isDark,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 4,
                bottom: 4,
                child: Tooltip(
                  message: statusText,
                  child: Container(
                    width: 19,
                    height: 19,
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
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              if (programme != 'Not Specified')
                _buildBadge(
                  Icons.school_rounded,
                  programme,
                  isDark: isDark,
                  accentColor: accentColor,
                ),
              _buildBadge(
                Icons.calendar_month_rounded,
                yearBadgeText,
                isDark: isDark,
                accentColor: isDark ? _champagneGold : const Color(0xFFB45309),
                isGold: true,
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (!isOwnProfile)
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: FilledButton.icon(
                    onPressed: onMessage,
                    icon: const Icon(Icons.chat_bubble_outline_rounded,
                        size: 17),
                    label: const Text(
                      "Message",
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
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
                    onPressed: onVoiceCall,
                    icon: Icon(
                      Icons.call_rounded,
                      size: 17,
                      color: accentColor,
                    ),
                    label: Text(
                      "Call",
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
                if (onEmail != null && email.isNotEmpty) ...[
                  const SizedBox(width: 10),
                  Tooltip(
                    message: "Send Email",
                    child: OutlinedButton(
                      onPressed: onEmail,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 13,
                        ),
                        minimumSize: const Size(46, 46),
                        side: BorderSide(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.16)
                              : Colors.black.withValues(alpha: 0.12),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Icon(
                        Icons.mail_outline_rounded,
                        size: 19,
                        color: textColor,
                      ),
                    ),
                  ),
                ],
              ],
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: isDark ? 0.14 : 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: accentColor.withValues(alpha: 0.2),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.visibility_outlined, size: 16, color: accentColor),
                  const SizedBox(width: 8),
                  Text(
                    "Viewing your public alumni profile",
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: accentColor,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCredentialCard({
    required String fullName,
    required String programme,
    required String yearBadgeText,
    required String alumniId,
    required bool isVerified,
    required VoidCallback? onCopyId,
  }) {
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
              color: const Color(0xFF092A1B).withValues(alpha: 0.24),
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
                              "ASCON CREDENTIAL",
                              style: AppFonts.text(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.4,
                                color: _champagneGold,
                              ),
                            ),
                            Text(
                              yearBadgeText.toUpperCase(),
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
                              isVerified
                                  ? Icons.verified_rounded
                                  : Icons.badge_outlined,
                              size: 12,
                              color: _champagneGold,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isVerified ? "VERIFIED" : "ALUMNUS",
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
                  const SizedBox(height: 15),
                  Text(
                    fullName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.text(
                      fontSize: 17.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    programme == 'Not Specified'
                        ? 'Administrative Staff College of Nigeria'
                        : programme,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.white.withValues(alpha: 0.8),
                      fontWeight: FontWeight.w500,
                      height: 1.3,
                    ),
                  ),
                  if (alumniId.isNotEmpty) ...[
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
                                  alumniId,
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
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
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
    required String bioText,
    required bool hasBio,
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
            title: "About",
            accentColor: accentColor,
            isDark: isDark,
            trailing: _isLoadingFullProfile
                ? SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: accentColor.withValues(alpha: 0.6),
                    ),
                  )
                : null,
          ),
          const SizedBox(height: 12),
          Text(
            bioText,
            style: AppFonts.text(
              fontSize: 14.5,
              height: 1.55,
              color: hasBio ? textColor : subTextColor,
              fontStyle: !hasBio ? FontStyle.italic : FontStyle.normal,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSkillsCard({
    required bool isDark,
    required Color cardColor,
    required Color accentColor,
    required List<String> skills,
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
          ),
          const SizedBox(height: 12),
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
    required String job,
    required String org,
    required String programme,
    required String rawYear,
    required bool isGeneralYear,
  }) {
    final bool hasCareer = job.isNotEmpty || org.isNotEmpty;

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
          ),
          const SizedBox(height: 18),
          if (hasCareer)
            _buildTimelineItem(
              icon: Icons.work_outline_rounded,
              title: job.isNotEmpty ? job : "Executive Member",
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
            subtitle: programme == 'Not Specified'
                ? 'Administrative Staff College of Nigeria'
                : programme,
            date: isGeneralYear ? 'Cohort' : rawYear,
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
            onTap: () => _launchURL("mailto:$email"),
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
                  IconButton(
                    icon: Icon(
                      Icons.copy_rounded,
                      size: 17,
                      color: subTextColor,
                    ),
                    tooltip: "Copy Email",
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _copyToClipboard(email, label: 'Email'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBadge(
    IconData icon,
    String text, {
    required bool isDark,
    required Color accentColor,
    bool isGold = false,
  }) {
    final Color bgColor = isGold
        ? _champagneGold.withValues(alpha: isDark ? 0.18 : 0.16)
        : accentColor.withValues(alpha: isDark ? 0.16 : 0.1);
    final Color borderColor = isGold
        ? _champagneGold.withValues(alpha: 0.4)
        : accentColor.withValues(alpha: 0.18);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: accentColor),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: accentColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}