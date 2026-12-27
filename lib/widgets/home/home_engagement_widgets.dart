import 'dart:convert';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:ascon_mobile/config/theme.dart';
import 'package:intl/intl.dart';

import '../pulsing_online_dot.dart';
import '../robust_avatar.dart';

// ============================================================================
// 1. EXECUTIVE DEEP-EMERALD GREETING + INSTANT COMPOSER HERO CARD
// ============================================================================
class HomeWelcomeComposerCard extends StatelessWidget {
  final String fullName;
  final String profileImage;
  final String programme;
  final String year;
  final int onlineCount;
  final double completionPercent;
  final bool isProfileComplete;
  final VoidCallback onCreatePost;
  final VoidCallback onOpenEvents;
  final VoidCallback onOpenProfile;
  final VoidCallback onCompleteProfile;

  const HomeWelcomeComposerCard({
    super.key,
    required this.fullName,
    required this.profileImage,
    required this.programme,
    required this.year,
    required this.onlineCount,
    required this.completionPercent,
    required this.isProfileComplete,
    required this.onCreatePost,
    required this.onOpenEvents,
    required this.onOpenProfile,
    required this.onCompleteProfile,
  });

  static const Color _deepEmerald = Color(0xFF0B3521);
  static const Color _midEmerald = Color(0xFF14532D);
  static const Color _brandEmerald = Color(0xFF1B5E3A);
  static const Color _freshMint = Color(0xFF34D399);
  static const Color _champagneGold = Color(0xFFE6C367);

  String _timeGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return "Good morning";
    if (hour < 17) return "Good afternoon";
    return "Good evening";
  }

  IconData _timeIcon() {
    final hour = DateTime.now().hour;
    if (hour < 12) return Icons.wb_twilight_rounded;
    if (hour < 17) return Icons.wb_sunny_rounded;
    return Icons.nights_stay_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bool hasYear = RegExp(r'^\d{4}$').hasMatch(year.trim());
    final String cleanProgramme = programme.trim();
    final int pct = (completionPercent.clamp(0.0, 1.0) * 100).round();

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          colors: [_deepEmerald, _midEmerald, _brandEmerald],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.14)
              : _champagneGold.withValues(alpha: 0.28),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF092A1B)
                .withValues(alpha: isDark ? 0.42 : 0.20),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: Stack(
          children: [
            // Ambient Champagne Gold top-right glow
            Positioned(
              top: -46,
              right: -28,
              child: IgnorePointer(
                child: Container(
                  width: 170,
                  height: 170,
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
            ),
            // Soft Mint bottom-left ambient depth
            Positioned(
              bottom: -54,
              left: -32,
              child: IgnorePointer(
                child: Container(
                  width: 160,
                  height: 160,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        _freshMint.withValues(alpha: 0.16),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // Faint institutional crest watermark
            Positioned(
              right: 12,
              top: 6,
              child: IgnorePointer(
                child: Icon(
                  Icons.school_rounded,
                  size: 86,
                  color: Colors.white.withValues(alpha: 0.05),
                ),
              ),
            ),

            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Greeting & Cohort Identity Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      GestureDetector(
                        onTap: onOpenProfile,
                        child: Container(
                          padding: const EdgeInsets.all(2.2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              colors: [_champagneGold, _freshMint],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.22),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Container(
                            padding: const EdgeInsets.all(1.5),
                            decoration: const BoxDecoration(
                              color: _deepEmerald,
                              shape: BoxShape.circle,
                            ),
                            child: RobustAvatar(
                              imageUrl: profileImage,
                              name: fullName,
                              radius: 23,
                              isDark: true,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  _timeIcon(),
                                  size: 13.5,
                                  color: _champagneGold,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    _timeGreeting().toUpperCase(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppFonts.text(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.0,
                                      color: _champagneGold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                fullName,
                                maxLines: 1,
                                softWrap: false,
                                style: AppFonts.display(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  height: 1.18,
                                  letterSpacing: -0.25,
                                ),
                              ),
                            ),
                            const SizedBox(height: 5),
                            Row(
                              children: [
                                if (hasYear) ...[
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 7.5, vertical: 2.5),
                                    decoration: BoxDecoration(
                                      color:
                                          _champagneGold.withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: _champagneGold.withValues(
                                            alpha: 0.40),
                                      ),
                                    ),
                                    child: Text(
                                      "Class of $year",
                                      style: AppFonts.text(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: _champagneGold,
                                      ),
                                    ),
                                  ),
                                  if (cleanProgramme.isNotEmpty)
                                    const SizedBox(width: 7),
                                ],
                                if (cleanProgramme.isNotEmpty)
                                  Expanded(
                                    child: Text(
                                      cleanProgramme,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppFonts.text(
                                        fontSize: 11.5,
                                        color:
                                            Colors.white.withValues(alpha: 0.80),
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (onlineCount > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.26),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: _freshMint.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: _freshMint,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: _freshMint.withValues(alpha: 0.65),
                                      blurRadius: 6,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                "$onlineCount online",
                                style: AppFonts.text(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // 2. Elevated Composer Bar + Responsive Quick Actions
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final bool showActionLabels = constraints.maxWidth >= 440;

                      return Row(
                        children: [
                          Expanded(
                            child: Material(
                              color: isDark
                                  ? const Color(0xFF10241A)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(28),
                              elevation: 0,
                              child: InkWell(
                                onTap: onCreatePost,
                                borderRadius: BorderRadius.circular(28),
                                child: Container(
                                  height: 44,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(28),
                                    border: Border.all(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.14)
                                          : Colors.white.withValues(alpha: 0.9),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 26,
                                        height: 26,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF10B981)
                                              .withValues(
                                                  alpha: isDark ? 0.22 : 0.12),
                                          shape: BoxShape.circle,
                                        ),
                                        child: Icon(
                                          Icons.edit_rounded,
                                          size: 14,
                                          color: isDark
                                              ? _freshMint
                                              : _brandEmerald,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          "Share a milestone, insight, or photo...",
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppFonts.text(
                                            fontSize: 13,
                                            color: isDark
                                                ? Colors.white
                                                    .withValues(alpha: 0.72)
                                                : const Color(0xFF475569),
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _buildQuickActionPill(
                            icon: Icons.photo_library_rounded,
                            label: "Photo",
                            iconColor: _freshMint,
                            showLabel: showActionLabels,
                            onTap: onCreatePost,
                          ),
                          const SizedBox(width: 6),
                          _buildQuickActionPill(
                            icon: Icons.event_available_rounded,
                            label: "Events",
                            iconColor: _champagneGold,
                            showLabel: showActionLabels,
                            onTap: onOpenEvents,
                          ),
                        ],
                      );
                    },
                  ),
                ),

                // 3. Integrated Profile Completeness Nudge (auto-hides once complete)
                if (!isProfileComplete && pct < 100)
                  Material(
                    color: Colors.black.withValues(alpha: 0.20),
                    child: InkWell(
                      onTap: onCompleteProfile,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(
                              color: Colors.white.withValues(alpha: 0.12),
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.verified_outlined,
                              size: 16,
                              color: _champagneGold,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "Profile $pct% complete — unlock better peer matches",
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppFonts.text(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: completionPercent.clamp(0.05, 1.0),
                                      minHeight: 4,
                                      backgroundColor:
                                          Colors.white.withValues(alpha: 0.16),
                                      color: _champagneGold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              Icons.arrow_forward_ios_rounded,
                              size: 12,
                              color: Colors.white.withValues(alpha: 0.72),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActionPill({
    required IconData icon,
    required String label,
    required Color iconColor,
    required bool showLabel,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: label,
      child: Material(
        color: Colors.white.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          splashColor: Colors.white.withValues(alpha: 0.16),
          child: Container(
            height: 44,
            padding: EdgeInsets.symmetric(horizontal: showLabel ? 13 : 0),
            width: showLabel ? null : 44,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.18),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: iconColor),
                if (showLabel) ...[
                  const SizedBox(width: 6),
                  Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: AppFonts.text(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// 2. ACTIVE NOW / ALUMNI STORY RINGS (INSTAGRAM / WHATSAPP STYLE)
// ============================================================================
class HomeActiveNetworkStrip extends StatelessWidget {
  final List<dynamic> alumni;
  final void Function(Map<String, dynamic>) onTapAlumnus;
  final VoidCallback onSeeAll;

  const HomeActiveNetworkStrip({
    super.key,
    required this.alumni,
    required this.onTapAlumnus,
    required this.onSeeAll,
  });

  @override
  Widget build(BuildContext context) {
    if (alumni.isEmpty) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final accentColor = isDark ? Colors.green[300]! : const Color(0xFF1B5E3A);

    String formatFirstName(String raw) {
      final tokens = raw
          .trim()
          .split(RegExp(r'\s+'))
          .map((t) =>
              t.replaceAll(RegExp(r'^[^a-zA-Z0-9]+|[^a-zA-Z0-9]+$'), ''))
          .where((t) => t.isNotEmpty)
          .toList();
      if (tokens.isEmpty) return 'Alumnus';
      final first = tokens.first;
      if (first.length > 1 && first == first.toUpperCase()) {
        return first[0].toUpperCase() + first.substring(1).toLowerCase();
      }
      return first;
    }

    // Sort online alumni first so active peers lead the strip
    final sorted = alumni
        .whereType()
        .map((e) => Map<String, dynamic>.from(e))
        .toList()
      ..sort((a, b) {
        final aOn = a['isOnline'] == true ? 0 : 1;
        final bOn = b['isOnline'] == true ? 0 : 1;
        return aOn.compareTo(bOn);
      });

    final displayList = sorted.take(18).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text(
                    "Active Network",
                    style: AppFonts.text(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      "${displayList.length}",
                      style: AppFonts.text(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: accentColor,
                      ),
                    ),
                  ),
                ],
              ),
              GestureDetector(
                onTap: onSeeAll,
                child: Text(
                  "See all",
                  style: AppFonts.text(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: accentColor,
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 98,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: displayList.length + 1,
            itemBuilder: (context, index) {
              if (index == displayList.length) {
                return GestureDetector(
                  onTap: onSeeAll,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Column(
                      children: [
                        Container(
                          width: 62,
                          height: 62,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: accentColor.withValues(alpha: 0.12),
                            border: Border.all(
                              color: accentColor.withValues(alpha: 0.35),
                              width: 1.5,
                            ),
                          ),
                          child: Icon(
                            Icons.arrow_forward_rounded,
                            color: accentColor,
                            size: 24,
                          ),
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          width: 64,
                          child: Text(
                            "Directory",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: AppFonts.text(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: accentColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              final person = displayList[index];
              final String fullName =
                  (person['fullName'] ?? 'Alumnus').toString().trim();
              final String firstName = formatFirstName(fullName);
              final String img = (person['profilePicture'] ?? '').toString();
              final bool isOnline = person['isOnline'] == true;

              return GestureDetector(
                onTap: () => onTapAlumnus(person),
                child: Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: Column(
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(2.5),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: isOnline
                                  ? const LinearGradient(
                                      colors: [
                                        Color(0xFF14532D),
                                        Color(0xFF10B981),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    )
                                  : LinearGradient(
                                      colors: [
                                        isDark
                                            ? Colors.grey[700]!
                                            : Colors.grey[300]!,
                                        isDark
                                            ? Colors.grey[600]!
                                            : Colors.grey[400]!,
                                      ],
                                    ),
                            ),
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                color: Theme.of(context).scaffoldBackgroundColor,
                                shape: BoxShape.circle,
                              ),
                              child: RobustAvatar(
                                imageUrl: img,
                                name: fullName,
                                radius: 26,
                                isDark: isDark,
                              ),
                            ),
                          ),
                          if (isOnline)
                            const Positioned(
                              bottom: 1,
                              right: 1,
                              child: PulsingOnlineDot(),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        width: 64,
                        child: Text(
                          firstName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: AppFonts.text(
                            fontSize: 11.5,
                            fontWeight:
                                isOnline ? FontWeight.w800 : FontWeight.w600,
                            color: textColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// 3. LINKEDIN-STYLE "PEOPLE YOU SHOULD KNOW" SMART MATCH CAROUSEL
// ============================================================================
class HomeSmartMatchesCarousel extends StatelessWidget {
  final List<dynamic> matches;
  final String? currentUserId;
  final void Function(Map<String, dynamic>) onTapProfile;
  final void Function(Map<String, dynamic>) onTapMessage;
  final VoidCallback onSeeDirectory;
  final bool isSidebar;

  const HomeSmartMatchesCarousel({
    super.key,
    required this.matches,
    required this.currentUserId,
    required this.onTapProfile,
    required this.onTapMessage,
    required this.onSeeDirectory,
    this.isSidebar = false,
  });

  Widget _buildWidePeerCard(
    Map<String, dynamic> person, {
    required bool isDark,
    required Color cardColor,
    required Color textColor,
    required Color subTextColor,
    required Color accentColor,
  }) {
    final String name = (person['fullName'] ?? 'Alumnus').toString().trim();
    final String job = (person['jobTitle'] ?? '').toString().trim();
    final String org = (person['organization'] ?? '').toString().trim();
    final String roleLine = job.isNotEmpty && org.isNotEmpty
        ? "$job • $org"
        : (job.isNotEmpty
            ? job
            : (org.isNotEmpty ? org : "ASCON Alumnus"));
    final String img = (person['profilePicture'] ?? '').toString();
    final bool isOnline = person['isOnline'] == true;
    final List mutuals = person['mutualConnections'] is List
        ? person['mutualConnections'] as List
        : const [];
    final String rawYear = (person['yearOfAttendance'] ?? '').toString().trim();
    final String badgeText = mutuals.isNotEmpty
        ? "${mutuals.length} mutual peer${mutuals.length == 1 ? '' : 's'}"
        : (RegExp(r'^\d{4}$').hasMatch(rawYear)
            ? "Class of $rawYear"
            : "Smart Match");

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.grey.withValues(alpha: 0.18),
        ),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: InkWell(
        onTap: () => onTapProfile(person),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Stack(
                children: [
                  RobustAvatar(
                    imageUrl: img,
                    name: name,
                    radius: 24,
                    isDark: isDark,
                  ),
                  if (isOnline)
                    const Positioned(
                      bottom: 0,
                      right: 0,
                      child: PulsingOnlineDot(),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.text(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      roleLine,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.text(
                        fontSize: 11.5,
                        color: subTextColor,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        badgeText,
                        style: AppFonts.text(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? const Color(0xFFCBD5E1)
                              : const Color(0xFF475569),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => onTapMessage(person),
                icon: Icon(
                  Icons.chat_bubble_outline_rounded,
                  size: 13,
                  color: accentColor,
                ),
                label: Text(
                  "Say Hi",
                  style: AppFonts.text(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: accentColor,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: accentColor.withValues(alpha: 0.65)),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: Size.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visibleMatches = matches
        .whereType()
        .map((m) => Map<String, dynamic>.from(m))
        .where((m) {
      final uid = (m['userId'] ?? m['_id'] ?? '').toString();
      return uid.isNotEmpty && uid != currentUserId;
    }).take(10).toList();

    if (visibleMatches.isEmpty) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = Theme.of(context).cardColor;
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final subTextColor = isDark ? Colors.grey[400]! : Colors.grey[600]!;
    final accentColor = isDark ? Colors.green[300]! : const Color(0xFF1B5E3A);
    final double textScale =
        MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.3);
    final double cardHeight = 224.0 * textScale;
    final bool useStackedCards = isSidebar || visibleMatches.length == 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(
                      Icons.auto_awesome_rounded,
                      size: 17,
                      color: Color(0xFF10B981),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        "People You Should Know",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.text(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: textColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: onSeeDirectory,
                child: Text(
                  "Explore",
                  style: AppFonts.text(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: accentColor,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (useStackedCards)
          ...visibleMatches.take(4).map(
                (person) => _buildWidePeerCard(
                  person,
                  isDark: isDark,
                  cardColor: cardColor,
                  textColor: textColor,
                  subTextColor: subTextColor,
                  accentColor: accentColor,
                ),
              )
        else
          SizedBox(
            height: cardHeight,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: visibleMatches.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final person = visibleMatches[index];
                final String name =
                    (person['fullName'] ?? 'Alumnus').toString().trim();
                final String job = (person['jobTitle'] ?? '').toString().trim();
                final String org =
                    (person['organization'] ?? '').toString().trim();
                final String roleLine = job.isNotEmpty && org.isNotEmpty
                    ? "$job • $org"
                    : (job.isNotEmpty
                        ? job
                        : (org.isNotEmpty ? org : "ASCON Alumnus"));
                final String img = (person['profilePicture'] ?? '').toString();
                final bool isOnline = person['isOnline'] == true;
                final List mutuals = person['mutualConnections'] is List
                    ? person['mutualConnections'] as List
                    : const [];
                final String rawYear =
                    (person['yearOfAttendance'] ?? '').toString().trim();
                final String badgeText = mutuals.isNotEmpty
                    ? "${mutuals.length} mutual peer${mutuals.length == 1 ? '' : 's'}"
                    : (RegExp(r'^\d{4}$').hasMatch(rawYear)
                        ? "Class of $rawYear"
                        : "Smart Match");

                return Container(
                  width: 168,
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : const Color(0xFFE2E8F0),
                    ),
                    boxShadow: [
                      if (!isDark)
                        BoxShadow(
                          color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                    ],
                  ),
                  child: InkWell(
                    onTap: () => onTapProfile(person),
                    borderRadius: BorderRadius.circular(18),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
                      child: Column(
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(2.5),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: isOnline
                                        ? const Color(0xFF10B981)
                                        : (isDark
                                            ? Colors.white12
                                            : const Color(0xFFE2E8F0)),
                                    width: 2,
                                  ),
                                ),
                                child: RobustAvatar(
                                  imageUrl: img,
                                  name: name,
                                  radius: 28,
                                  isDark: isDark,
                                ),
                              ),
                              if (isOnline)
                                const Positioned(
                                  bottom: 1,
                                  right: 1,
                                  child: PulsingOnlineDot(),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: AppFonts.text(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: textColor,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            roleLine,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: AppFonts.text(
                              fontSize: 11,
                              height: 1.25,
                              color: subTextColor,
                            ),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              badgeText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppFonts.text(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? const Color(0xFFCBD5E1)
                                    : const Color(0xFF475569),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            height: 34,
                            child: ElevatedButton.icon(
                              onPressed: () => onTapMessage(person),
                              icon: Icon(
                                Icons.chat_bubble_outline_rounded,
                                size: 13.5,
                                color: isDark
                                    ? const Color(0xFF34D399)
                                    : const Color(0xFF14532D),
                              ),
                              label: Text(
                                "Say Hi",
                                style: AppFonts.text(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? const Color(0xFF34D399)
                                      : const Color(0xFF14532D),
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF10B981)
                                    .withValues(alpha: isDark ? 0.16 : 0.12),
                                elevation: 0,
                                shadowColor: Colors.transparent,
                                padding: EdgeInsets.zero,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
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
      ],
    );
  }
}

// ============================================================================
// 4. EDITORIAL EVENTS CAROUSEL (AUTO-HIDDEN WHEN EMPTY FOR NON-ADMINS)
// ============================================================================
class HomeEventsCarousel extends StatelessWidget {
  final List<dynamic> events;
  final bool canEditContent;
  final VoidCallback onAddEvent;
  final VoidCallback onSeeAllEvents;
  final void Function(Map<String, dynamic>) onTapEvent;
  final ValueChanged<String> onDeleteEvent;
  final bool isSidebar;

  const HomeEventsCarousel({
    super.key,
    required this.events,
    required this.canEditContent,
    required this.onAddEvent,
    required this.onSeeAllEvents,
    required this.onTapEvent,
    required this.onDeleteEvent,
    this.isSidebar = false,
  });

  Color _typeColor(String type) {
    switch (type.toUpperCase()) {
      case 'REUNION':
        return Colors.purple;
      case 'WEBINAR':
        return Colors.blue;
      case 'WORKSHOP':
        return Colors.orange;
      case 'NEWS':
        return Colors.green;
      case 'SEMINAR':
        return Colors.teal;
      case 'CONFERENCE':
        return Colors.indigo;
      case 'AGM':
        return Colors.brown;
      case 'INDUCTION':
        return Colors.cyan;
      default:
        return const Color(0xFF1B5E3A);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (events.isEmpty && !canEditContent) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = Theme.of(context).cardColor;
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final subTextColor = isDark ? Colors.grey[400]! : Colors.grey[600]!;
    final accentColor = isDark ? Colors.green[300]! : const Color(0xFF1B5E3A);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "Events & Gatherings",
                style: AppFonts.text(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: textColor,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (events.isNotEmpty)
                    GestureDetector(
                      onTap: onSeeAllEvents,
                      child: Text(
                        "See all",
                        style: AppFonts.text(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: accentColor,
                        ),
                      ),
                    ),
                  if (canEditContent) ...[
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: onAddEvent,
                      borderRadius: BorderRadius.circular(20),
                      child: const Padding(
                        padding: EdgeInsets.all(2),
                        child: Icon(Icons.add_circle,
                            color: Color(0xFF10B981), size: 22),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        if (events.isEmpty)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.grey.withValues(alpha: 0.2),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.event_note_rounded, color: accentColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    "No upcoming events yet. Tap + to publish one.",
                    style: AppFonts.text(fontSize: 13, color: subTextColor),
                  ),
                ),
              ],
            ),
          )
        else if (isSidebar || events.length == 1)
          ...events.take(3).map((raw) {
            final data = Map<String, dynamic>.from(raw as Map);
            final String id = (data['_id'] ?? data['id'] ?? '').toString();
            final String title = (data['title'] ?? 'Untitled Event').toString();
            final String location = (data['location'] ?? '').toString().trim();
            final String type =
                (data['type'] ?? 'Event').toString().toUpperCase();
            final Color badgeColor = _typeColor(type);

            final rawParsedDate =
                DateTime.tryParse(data['date']?.toString() ?? '');
            final bool isUtcMidnight = rawParsedDate != null &&
                rawParsedDate.isUtc &&
                rawParsedDate.hour == 0 &&
                rawParsedDate.minute == 0 &&
                rawParsedDate.second == 0;
            final parsedDate = rawParsedDate?.toLocal();
            final String day =
                parsedDate != null ? DateFormat("d").format(parsedDate) : "--";
            final String month = parsedDate != null
                ? DateFormat("MMM").format(parsedDate).toUpperCase()
                : "TBA";
            String time = (data['time'] ?? '').toString().trim();
            if (time.isEmpty && parsedDate != null) {
              time = (isUtcMidnight ||
                      (parsedDate.hour == 0 && parsedDate.minute == 0))
                  ? "All Day"
                  : DateFormat("h:mm a").format(parsedDate);
            }
            if (time.isEmpty) time = "TBA";

            return Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.grey.withValues(alpha: 0.16),
                ),
                boxShadow: [
                  if (!isDark)
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                ],
              ),
              child: Stack(
                children: [
                  InkWell(
                    onTap: () => onTapEvent({...data, '_id': id}),
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            width: 52,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isDark
                                    ? Colors.white12
                                    : Colors.grey.withValues(alpha: 0.2),
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(11),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: double.infinity,
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 4),
                                    color: const Color(0xFF1B5E3A),
                                    alignment: Alignment.center,
                                    child: Text(
                                      month,
                                      style: AppFonts.text(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                        letterSpacing: 0.8,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    width: double.infinity,
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                    color: isDark
                                        ? const Color(0xFF2B2B2B)
                                        : Colors.white,
                                    alignment: Alignment.center,
                                    child: Text(
                                      day,
                                      style: AppFonts.text(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w900,
                                        color: textColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: badgeColor.withValues(
                                        alpha: isDark ? 0.22 : 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    type,
                                    style: AppFonts.text(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w900,
                                      color: isDark ? Colors.white : badgeColor,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFonts.text(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w900,
                                    color: textColor,
                                    height: 1.2,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Row(
                                  children: [
                                    Icon(Icons.access_time_rounded,
                                        size: 12, color: subTextColor),
                                    const SizedBox(width: 4),
                                    Text(
                                      time,
                                      style: AppFonts.text(
                                        fontSize: 11,
                                        color: subTextColor,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    if (location.isNotEmpty) ...[
                                      const SizedBox(width: 8),
                                      Icon(Icons.location_on_outlined,
                                          size: 12, color: subTextColor),
                                      const SizedBox(width: 2),
                                      Expanded(
                                        child: Text(
                                          location,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppFonts.text(
                                            fontSize: 11,
                                            color: subTextColor,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (canEditContent && id.isNotEmpty)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: InkWell(
                        onTap: () => onDeleteEvent(id),
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: Colors.red.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.delete_outline,
                              color: Colors.red, size: 15),
                        ),
                      ),
                    ),
                ],
              ),
            );
          })
        else
          SizedBox(
            height: 146.0 *
                MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.3),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: events.length > 6 ? 6 : events.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final rawEvent = events[index];
                if (rawEvent is! Map) return const SizedBox.shrink();
                final data = Map<String, dynamic>.from(rawEvent);
                final String id = (data['_id'] ?? data['id'] ?? '').toString();
                final String title =
                    (data['title'] ?? 'Untitled Event').toString();
                final String location =
                    (data['location'] ?? '').toString().trim();
                final String type =
                    (data['type'] ?? 'Event').toString().toUpperCase();
                final Color badgeColor = _typeColor(type);

                final rawParsedDate =
                    DateTime.tryParse(data['date']?.toString() ?? '');
                final bool isUtcMidnight = rawParsedDate != null &&
                    rawParsedDate.isUtc &&
                    rawParsedDate.hour == 0 &&
                    rawParsedDate.minute == 0 &&
                    rawParsedDate.second == 0;
                final parsedDate = rawParsedDate?.toLocal();
                final String day =
                    parsedDate != null ? DateFormat("d").format(parsedDate) : "--";
                final String month = parsedDate != null
                    ? DateFormat("MMM").format(parsedDate).toUpperCase()
                    : "TBA";
                String time = (data['time'] ?? '').toString().trim();
                if (time.isEmpty && parsedDate != null) {
                  time = (isUtcMidnight ||
                          (parsedDate.hour == 0 && parsedDate.minute == 0))
                      ? "All Day"
                      : DateFormat("h:mm a").format(parsedDate);
                }
                if (time.isEmpty) time = "TBA";

                return Container(
                  width: 280,
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.grey.withValues(alpha: 0.16),
                    ),
                    boxShadow: [
                      if (!isDark)
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      InkWell(
                        onTap: () => onTapEvent({...data, '_id': id}),
                        borderRadius: BorderRadius.circular(16),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Container(
                                width: 54,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isDark
                                        ? Colors.white12
                                        : Colors.grey.withValues(alpha: 0.2),
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(11),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 4),
                                        color: const Color(0xFF1B5E3A),
                                        alignment: Alignment.center,
                                        child: Text(
                                          month,
                                          style: AppFonts.text(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white,
                                            letterSpacing: 0.8,
                                          ),
                                        ),
                                      ),
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 8),
                                        color: isDark
                                            ? const Color(0xFF2B2B2B)
                                            : Colors.white,
                                        alignment: Alignment.center,
                                        child: Text(
                                          day,
                                          style: AppFonts.text(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w900,
                                            color: textColor,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: badgeColor.withValues(
                                            alpha: isDark ? 0.22 : 0.12),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        type,
                                        style: AppFonts.text(
                                          fontSize: 9,
                                          fontWeight: FontWeight.w900,
                                          color: isDark
                                              ? Colors.white
                                              : badgeColor,
                                          letterSpacing: 0.6,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppFonts.text(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w900,
                                        color: textColor,
                                        height: 1.2,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Icon(Icons.access_time_rounded,
                                            size: 12, color: subTextColor),
                                        const SizedBox(width: 4),
                                        Text(
                                          time,
                                          style: AppFonts.text(
                                            fontSize: 11,
                                            color: subTextColor,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        if (location.isNotEmpty) ...[
                                          const SizedBox(width: 8),
                                          Icon(Icons.location_on_outlined,
                                              size: 12, color: subTextColor),
                                          const SizedBox(width: 2),
                                          Expanded(
                                            child: Text(
                                              location,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppFonts.text(
                                                fontSize: 11,
                                                color: subTextColor,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (canEditContent && id.isNotEmpty)
                        Positioned(
                          top: 6,
                          right: 6,
                          child: InkWell(
                            onTap: () => onDeleteEvent(id),
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                color: Colors.red.withValues(alpha: 0.12),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.delete_outline,
                                  color: Colors.red, size: 15),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

// ============================================================================
// 5. FULL-BLEED EXECUTIVE EDITORIAL PROGRAMMES CAROUSEL
// ============================================================================
class HomeProgrammesCarousel extends StatelessWidget {
  final List<dynamic> programmes;
  final bool canEditContent;
  final VoidCallback onAddProgramme;
  final void Function(Map<String, dynamic>) onTapProgramme;
  final ValueChanged<String> onDeleteProgramme;
  final bool isSidebar;

  const HomeProgrammesCarousel({
    super.key,
    required this.programmes,
    required this.canEditContent,
    required this.onAddProgramme,
    required this.onTapProgramme,
    required this.onDeleteProgramme,
    this.isSidebar = false,
  });

  static const Set<String> _placeholderMeta = {
    'nil',
    'n/a',
    'na',
    'none',
    '-',
    'tba',
    'tbd',
    'check flyer',
    'see flyer',
    'check brochure',
  };

  bool _isMeaningfulMeta(String value) {
    final clean = value.trim().toLowerCase();
    return clean.isNotEmpty && !_placeholderMeta.contains(clean);
  }

  Widget _buildCover(String? imageUrl) {
    if (imageUrl != null && imageUrl.startsWith('http')) {
      if (kIsWeb) {
        return Image.network(
          imageUrl,
          fit: BoxFit.cover,
          alignment: Alignment.topCenter,
          errorBuilder: (_, __, ___) => _fallbackBanner(),
        );
      }
      return CachedNetworkImage(
        imageUrl: imageUrl,
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
        memCacheWidth: 720,
        placeholder: (_, __) => _fallbackBanner(),
        errorWidget: (_, __, ___) => _fallbackBanner(),
      );
    }
    if (imageUrl != null && imageUrl.length > 100) {
      try {
        final clean =
            imageUrl.contains(',') ? imageUrl.split(',').last : imageUrl;
        return Image.memory(
          base64Decode(clean),
          fit: BoxFit.cover,
          alignment: Alignment.topCenter,
          errorBuilder: (_, __, ___) => _fallbackBanner(),
        );
      } catch (_) {}
    }
    return _fallbackBanner();
  }

  Widget _fallbackBanner() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF0B3521), Color(0xFF1B5E3A), Color(0xFF2B7A50)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Icon(
          Icons.school_rounded,
          size: 56,
          color: Colors.white.withValues(alpha: 0.22),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (programmes.isEmpty && !canEditContent) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final validProgrammes = programmes
        .whereType()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
    final displayCount =
        validProgrammes.length > 5 ? 5 : validProgrammes.length;
    final double textScale =
        MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.25);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "ASCON Programmes & Briefs",
                style: AppFonts.display(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
              if (canEditContent)
                InkWell(
                  onTap: onAddProgramme,
                  borderRadius: BorderRadius.circular(20),
                  child: const Padding(
                    padding: EdgeInsets.all(2),
                    child: Icon(Icons.add_circle,
                        color: Color(0xFF10B981), size: 22),
                  ),
                ),
            ],
          ),
        ),
        if (validProgrammes.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              "No programmes published yet.",
              style: AppFonts.text(color: Colors.grey),
            ),
          )
        else if (isSidebar || displayCount == 1)
          ...validProgrammes.take(isSidebar ? 3 : 1).map((data) {
            return Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: _buildProgrammeCard(
                context,
                data,
                height: 218.0 * textScale,
              ),
            );
          })
        else
          SizedBox(
            height: 218.0 * textScale,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: displayCount,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                return SizedBox(
                  width: 292,
                  child: _buildProgrammeCard(
                    context,
                    validProgrammes[index],
                    height: 218.0 * textScale,
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildProgrammeCard(
    BuildContext context,
    Map<String, dynamic> data, {
    required double height,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final String id = (data['_id'] ?? data['id'] ?? '').toString();
    final String title = (data['title'] ?? 'ASCON Programme').toString().trim();
    final String duration = (data['duration'] ?? '').toString().trim();
    final String fee = (data['fee'] ?? '').toString().trim();
    final bool hasDuration = _isMeaningfulMeta(duration);
    final bool hasFee = _isMeaningfulMeta(fee);

    String? imageUrl = (data['image'] ?? data['imageUrl'])?.toString().trim();
    if ((imageUrl == null || imageUrl.isEmpty) &&
        data['images'] is List &&
        (data['images'] as List).isNotEmpty) {
      imageUrl = data['images'][0].toString().trim();
    }

    return Container(
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.12)
              : const Color(0xFF0B3521).withValues(alpha: 0.14),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF092A1B)
                .withValues(alpha: isDark ? 0.38 : 0.16),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Full-bleed top-aligned flyer cover
            _buildCover(imageUrl),

            // 2. Smooth Deep Emerald editorial scrim (replaces the plain white box)
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.34, 0.62, 1.0],
                  colors: [
                    Colors.black.withValues(alpha: 0.36),
                    const Color(0xFF0B3521).withValues(alpha: 0.14),
                    const Color(0xFF0A2E1D).withValues(alpha: 0.86),
                    const Color(0xFF071F14).withValues(alpha: 0.98),
                  ],
                ),
              ),
            ),

            // 3. Subtle Champagne Gold ambient edge highlight
            Positioned(
              right: -28,
              bottom: -28,
              child: IgnorePointer(
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        const Color(0xFFE6C367).withValues(alpha: 0.18),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // 4. Full-card tap ripple layer
            Positioned.fill(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => onTapProgramme(data),
                  splashColor: Colors.white.withValues(alpha: 0.12),
                  highlightColor: Colors.white.withValues(alpha: 0.06),
                ),
              ),
            ),

            // 5. Top-left frosted PROGRAMME badge
            Positioned(
              top: 12,
              left: 12,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 4.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0B3521).withValues(alpha: 0.82),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: const Color(0xFFE6C367).withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: Color(0xFFE6C367),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        "PROGRAMME",
                        style: AppFonts.text(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: 0.9,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // 6. Bottom-aligned executive typography + CTA pill
            Positioned(
              left: 14,
              right: 14,
              bottom: 14,
              child: IgnorePointer(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.display(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        height: 1.24,
                        letterSpacing: -0.15,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              if (hasDuration) ...[
                                _buildFrostedMetaPill(
                                  icon: Icons.schedule_rounded,
                                  label: duration,
                                ),
                                const SizedBox(width: 6),
                              ],
                              if (hasFee)
                                _buildFrostedMetaPill(
                                  icon: Icons.payments_outlined,
                                  label: fee,
                                  goldAccent: true,
                                )
                              else if (!hasDuration)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.auto_stories_outlined,
                                      size: 13.5,
                                      color: Color(0xFFE6C367),
                                    ),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        "ASCON Official Brief",
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppFonts.text(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white
                                              .withValues(alpha: 0.82),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 11, vertical: 5.5),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                "Read",
                                style: AppFonts.text(
                                  color: const Color(0xFF0B3521),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(width: 3),
                              const Icon(
                                Icons.arrow_forward_rounded,
                                size: 13,
                                color: Color(0xFF0B3521),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // 7. Editor delete button (layered above InkWell so taps never open detail)
            if (canEditContent && id.isNotEmpty)
              Positioned(
                top: 10,
                right: 10,
                child: Material(
                  color: Colors.black.withValues(alpha: 0.55),
                  shape: CircleBorder(
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.2),
                    ),
                  ),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => onDeleteProgramme(id),
                    child: const SizedBox(
                      width: 32,
                      height: 32,
                      child: Icon(
                        Icons.delete_outline_rounded,
                        color: Color(0xFFFF6B81),
                        size: 16,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFrostedMetaPill({
    required IconData icon,
    required String label,
    bool goldAccent = false,
  }) {
    final Color tint =
        goldAccent ? const Color(0xFFE6C367) : const Color(0xFF6EE7B7);
    return Flexible(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.16),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: tint),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.text(
                  fontSize: 11,
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}