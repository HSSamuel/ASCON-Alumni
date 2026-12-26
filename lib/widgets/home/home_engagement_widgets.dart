import 'dart:convert';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:ascon_mobile/config/theme.dart';
import 'package:intl/intl.dart';

import '../pulsing_online_dot.dart';
import '../robust_avatar.dart';

// ============================================================================
// 1. GREETING + FACEBOOK/LINKEDIN INSTANT COMPOSER + QUICK DOCK
// ============================================================================
class HomeWelcomeComposerCard extends StatelessWidget {
  final String firstName;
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
    required this.firstName,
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

  String _timeGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return "Good morning";
    if (hour < 17) return "Good afternoon";
    return "Good evening";
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = Theme.of(context).cardColor;
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final subTextColor = isDark ? Colors.grey[400]! : Colors.grey[600]!;
    final accentGreen = isDark ? Colors.green[300]! : const Color(0xFF1B5E3A);
    final bool hasYear = RegExp(r'^\d{4}$').hasMatch(year.trim());
    final String subtitle = hasYear ? "Class of $year • $programme" : programme;
    final int pct = (completionPercent.clamp(0.0, 1.0) * 100).round();

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.04),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Sleek Greeting Header + Online Pill
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            child: Row(
              children: [
                GestureDetector(
                  onTap: onOpenProfile,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [Color(0xFF14532D), Color(0xFF10B981)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(1.5),
                      decoration: BoxDecoration(
                        color: cardColor,
                        shape: BoxShape.circle,
                      ),
                      child: RobustAvatar(
                        imageUrl: profileImage,
                        name: firstName,
                        radius: 20,
                        isDark: isDark,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "${_timeGreeting()}, $firstName",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.text(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: textColor,
                          letterSpacing: -0.25,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.text(
                          fontSize: 11.5,
                          color: subTextColor,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                if (onlineCount > 0) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981)
                          .withValues(alpha: isDark ? 0.16 : 0.10),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6.5,
                          height: 6.5,
                          decoration: const BoxDecoration(
                            color: Color(0xFF10B981),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          "$onlineCount online",
                          style: AppFonts.text(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? const Color(0xFF34D399)
                                : const Color(0xFF047857),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          // Unified Composer Row + Inline Media & Events Actions
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: onCreatePost,
                    borderRadius: BorderRadius.circular(26),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 11),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF232D29)
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(26),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.edit_outlined,
                              color: accentGreen, size: 17),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              "Share an update or photo...",
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppFonts.text(
                                fontSize: 13,
                                color: subTextColor,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Tooltip(
                  message: "Add Photo",
                  child: Material(
                    color: const Color(0xFF10B981)
                        .withValues(alpha: isDark ? 0.18 : 0.12),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      onTap: onCreatePost,
                      borderRadius: BorderRadius.circular(14),
                      child: const SizedBox(
                        width: 40,
                        height: 40,
                        child: Icon(
                          Icons.photo_library_rounded,
                          size: 19,
                          color: Color(0xFF10B981),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Tooltip(
                  message: "Events",
                  child: Material(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      onTap: onOpenEvents,
                      borderRadius: BorderRadius.circular(14),
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: Icon(
                          Icons.event_available_rounded,
                          size: 19,
                          color: isDark
                              ? Colors.white70
                              : const Color(0xFF334155),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Profile Completeness Nudge (auto-hides once complete)
          if (!isProfileComplete && pct < 100)
            InkWell(
              onTap: onCompleteProfile,
              borderRadius:
                  const BorderRadius.vertical(bottom: Radius.circular(19)),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981)
                      .withValues(alpha: isDark ? 0.10 : 0.07),
                  borderRadius:
                      const BorderRadius.vertical(bottom: Radius.circular(19)),
                  border: Border(
                    top: BorderSide(
                      color: const Color(0xFF10B981).withValues(alpha: 0.2),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.verified_outlined,
                      size: 16,
                      color: isDark
                          ? const Color(0xFF34D399)
                          : const Color(0xFF047857),
                    ),
                    const SizedBox(width: 8),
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
                              color: textColor,
                            ),
                          ),
                          const SizedBox(height: 5),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: completionPercent.clamp(0.05, 1.0),
                              minHeight: 4,
                              backgroundColor: isDark
                                  ? Colors.white12
                                  : Colors.black.withValues(alpha: 0.08),
                              color: const Color(0xFF10B981),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 12,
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
// 5. HIGH-CONTRAST EDITORIAL PROGRAMMES CAROUSEL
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

  Widget _buildCover(String? imageUrl) {
    if (imageUrl != null && imageUrl.startsWith('http')) {
      if (kIsWeb) {
        return Image.network(
          imageUrl,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _fallbackBanner(),
        );
      }
      return CachedNetworkImage(
        imageUrl: imageUrl,
        fit: BoxFit.cover,
        memCacheWidth: 600,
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
          colors: [Color(0xFF14452B), Color(0xFF1F6F45)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Icon(
          Icons.school_rounded,
          size: 54,
          color: Colors.white.withValues(alpha: 0.25),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (programmes.isEmpty && !canEditContent) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final displayCount = programmes.length > 5 ? 5 : programmes.length;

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
                style: AppFonts.text(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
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
        if (programmes.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              "No programmes published yet.",
              style: AppFonts.text(color: Colors.grey),
            ),
          )
        else if (isSidebar || displayCount == 1)
          ...programmes.whereType().take(isSidebar ? 3 : 1).map((raw) {
            final data = Map<String, dynamic>.from(raw);
            return Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: _buildProgrammeCard(context, data),
            );
          })
        else
          SizedBox(
            height: 214.0 *
                MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.3),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: displayCount,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final raw = programmes[index];
                if (raw is! Map) return const SizedBox.shrink();
                final data = Map<String, dynamic>.from(raw);
                return SizedBox(
                  width: 285,
                  child: _buildProgrammeCard(context, data, isHorizontal: true),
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
    bool isHorizontal = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = Theme.of(context).cardColor;
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final subTextColor = isDark ? Colors.grey[400]! : Colors.grey[600]!;
    final accentColor = isDark ? Colors.green[300]! : const Color(0xFF1B5E3A);

    final String id = (data['_id'] ?? data['id'] ?? '').toString();
    final String title = (data['title'] ?? 'ASCON Programme').toString();
    final String duration = (data['duration'] ?? '').toString().trim();
    final String lowerDur = duration.toLowerCase();
    final bool hasDuration = duration.isNotEmpty &&
        lowerDur != 'nil' &&
        lowerDur != 'n/a' &&
        lowerDur != 'none' &&
        lowerDur != '-';
    final String fee = (data['fee'] ?? '').toString().trim();
    String? imageUrl = (data['image'] ?? data['imageUrl'])?.toString().trim();
    if ((imageUrl == null || imageUrl.isEmpty) &&
        data['images'] is List &&
        (data['images'] as List).isNotEmpty) {
      imageUrl = data['images'][0].toString().trim();
    }

    return Container(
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
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: InkWell(
          onTap: () => onTapProgramme(data),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Clean cover preview with zero competing body text
              SizedBox(
                height: 112,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _buildCover(imageUrl),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.35),
                            Colors.transparent,
                          ],
                          stops: const [0.0, 0.55],
                        ),
                      ),
                    ),
                    Positioned(
                      top: 10,
                      left: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3.5),
                        decoration: BoxDecoration(
                          color:
                              const Color(0xFF1B5E3A).withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          "PROGRAMME",
                          style: AppFonts.text(
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                    ),
                    if (canEditContent && id.isNotEmpty)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: InkWell(
                          onTap: () => onDeleteProgramme(id),
                          borderRadius: BorderRadius.circular(18),
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.6),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.delete_outline,
                                color: Colors.redAccent, size: 15),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              // High-contrast editorial details surface
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.text(
                        color: textColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        height: 1.25,
                      ),
                    ),
                    SizedBox(height: isHorizontal ? 6 : 8),
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              if (hasDuration) ...[
                                Icon(Icons.timer_outlined,
                                    size: 13, color: subTextColor),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    duration,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppFonts.text(
                                      fontSize: 11.5,
                                      color: subTextColor,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],
                              if (fee.isNotEmpty)
                                Flexible(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 2.5),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.08)
                                          : const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      fee,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppFonts.text(
                                        fontSize: 11,
                                        color: isDark
                                            ? const Color(0xFFCBD5E1)
                                            : const Color(0xFF334155),
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          "Read →",
                          style: AppFonts.text(
                            color: accentColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}