import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ascon_mobile/config/theme.dart';

import '../services/auth_service.dart';
import '../viewmodels/directory_view_model.dart';
import '../widgets/pulsing_online_dot.dart';
import '../widgets/robust_avatar.dart';
import '../widgets/shimmer_utils.dart';

typedef AlumniMap = Map<String, dynamic>;

class DirectoryScreen extends ConsumerStatefulWidget {
  const DirectoryScreen({super.key});

  @override
  ConsumerState<DirectoryScreen> createState() => _DirectoryScreenState();
}

class _DirectoryScreenState extends ConsumerState<DirectoryScreen> {
  final AuthService _authService = AuthService();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  String? _myUserId;
  bool _onlineOnly = false;
  bool _isGridView = true;
  String? _selectedYear;

  @override
  void initState() {
    super.initState();
    _getMyId();
    _scrollController.addListener(_onScroll);
  }

  Future<void> _getMyId() async {
    final id = await _authService.currentUserId;
    if (mounted) setState(() => _myUserId = id);
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 320) {
      ref.read(directoryProvider.notifier).loadMore();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _openProfile(Map<String, dynamic> user) {
    context.push('/alumni_detail', extra: {'alumniData': user});
  }

  void _openChat(Map<String, dynamic> user) {
    final String userId = (user['userId'] ?? user['_id'] ?? '').toString();
    if (userId.isEmpty) return;
    context.push('/chat_detail', extra: {
      'conversationId': null,
      'receiverId': userId,
      'receiverName': user['fullName']?.toString() ?? 'Alumni Member',
      'receiverProfilePic': user['profilePicture']?.toString(),
      'isOnline': user['isOnline'] == true,
      'lastSeen': user['lastSeen']?.toString(),
      'isGroup': false,
      'groupId': null,
    });
  }

  String _extractCleanFirstName(String? rawName) {
    final trimmed = (rawName ?? '').trim();
    if (trimmed.isEmpty) return "Peer";
    final firstToken = trimmed.split(RegExp(r'\s+')).first;
    final cleaned = firstToken.replaceAll(RegExp(r'[,.;:]+$'), '').trim();
    return cleaned.isNotEmpty ? cleaned : "Peer";
  }

  void _showMutualConnectionsSheet(
    BuildContext context,
    List<dynamic> mutuals,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = Theme.of(context).cardColor;
    final primaryColor = Theme.of(context).primaryColor;
    final accentColor = isDark ? const Color(0xFF34D399) : primaryColor;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subTextColor = isDark ? Colors.grey[400]! : const Color(0xFF64748B);
    final subtleFill =
        isDark ? const Color(0xFF222B27) : const Color(0xFFF8FAFC);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);

    final List<AlumniMap> parsedMutuals = mutuals
        .whereType()
        .map((m) => AlumniMap.from(m))
        .toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: cardColor,
      clipBehavior: Clip.antiAlias,
      constraints: const BoxConstraints(maxWidth: 520),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetCtx) {
        final double maxSheetHeight = MediaQuery.sizeOf(sheetCtx).height * 0.68;
        final int previewCount = parsedMutuals.length.clamp(0, 3);

        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxSheetHeight),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 1. EXECUTIVE EMERALD-TINTED HEADER WITH AVATAR STACK
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(20, 10, 14, 16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isDark
                          ? [
                              const Color(0xFF14532D).withValues(alpha: 0.35),
                              cardColor,
                            ]
                          : [
                              const Color(0xFF10B981).withValues(alpha: 0.10),
                              cardColor,
                            ],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                    border: Border(bottom: BorderSide(color: borderColor)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white24
                              : const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          if (previewCount > 0) ...[
                            SizedBox(
                              width: 28.0 + (previewCount - 1) * 16.0,
                              height: 30,
                              child: Stack(
                                children: List.generate(previewCount, (i) {
                                  final m = parsedMutuals[i];
                                  return Positioned(
                                    left: i * 16.0,
                                    child: Container(
                                      padding: const EdgeInsets.all(1.5),
                                      decoration: BoxDecoration(
                                        color: cardColor,
                                        shape: BoxShape.circle,
                                      ),
                                      child: RobustAvatar(
                                        imageUrl:
                                            m['profilePicture']?.toString() ??
                                                '',
                                        name: m['fullName']?.toString(),
                                        radius: 13,
                                        isDark: isDark,
                                      ),
                                    ),
                                  );
                                }),
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        "Mutual Connections",
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppFonts.display(
                                          fontSize: 16.5,
                                          fontWeight: FontWeight.w800,
                                          color: textColor,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 7),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: primaryColor,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        "${parsedMutuals.length}",
                                        style: AppFonts.text(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  "Shared alumni in your ASCON network",
                                  style: AppFonts.text(
                                    fontSize: 12,
                                    color: subTextColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(sheetCtx),
                            icon: Icon(
                              Icons.close_rounded,
                              size: 20,
                              color: subTextColor,
                            ),
                            visualDensity: VisualDensity.compact,
                            tooltip: "Close",
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // 2. TACTILE CONNECTION CARDS (COMPACT WHEN FEW, SCROLLABLE WHEN MANY)
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
                    itemCount: parsedMutuals.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, index) {
                      final mutual = parsedMutuals[index];
                      final String mutualName =
                          mutual['fullName']?.toString().trim() ??
                              'Alumni Member';
                      final String job =
                          (mutual['jobTitle'] ?? '').toString().trim();
                      final String org =
                          (mutual['organization'] ?? '').toString().trim();
                      final String subtitle = job.isNotEmpty && org.isNotEmpty
                          ? "$job • $org"
                          : (job.isNotEmpty
                              ? job
                              : (org.isNotEmpty ? org : "ASCON Alumni"));

                      return Material(
                        color: subtleFill,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(color: borderColor),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () {
                            Navigator.pop(sheetCtx);
                            _openProfile(mutual);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 11,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(2),
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: LinearGradient(
                                      colors: [
                                        Color(0xFF14532D),
                                        Color(0xFF10B981),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.all(1.5),
                                    decoration: BoxDecoration(
                                      color: subtleFill,
                                      shape: BoxShape.circle,
                                    ),
                                    child: RobustAvatar(
                                      imageUrl:
                                          mutual['profilePicture']
                                                  ?.toString() ??
                                              '',
                                      name: mutualName,
                                      radius: 22,
                                      isDark: isDark,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              mutualName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppFonts.display(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 14.5,
                                                color: textColor,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Icon(
                                            Icons.verified_rounded,
                                            size: 14,
                                            color: accentColor,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2.5),
                                      Text(
                                        subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppFonts.text(
                                          fontSize: 12,
                                          color: subTextColor,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                ElevatedButton.icon(
                                  onPressed: () {
                                    Navigator.pop(sheetCtx);
                                    _openChat(mutual);
                                  },
                                  icon: Icon(
                                    Icons.chat_bubble_outline_rounded,
                                    size: 14,
                                    color: isDark
                                        ? const Color(0xFF34D399)
                                        : const Color(0xFF14532D),
                                  ),
                                  label: Text(
                                    "Message",
                                    style: AppFonts.text(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: isDark
                                          ? const Color(0xFF34D399)
                                          : const Color(0xFF14532D),
                                    ),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF10B981)
                                        .withValues(
                                            alpha: isDark ? 0.18 : 0.12),
                                    elevation: 0,
                                    shadowColor: Colors.transparent,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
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
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(directoryProvider);
    final notifier = ref.read(directoryProvider.notifier);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;
    final cardColor = Theme.of(context).cardColor;
    final primaryColor = Theme.of(context).primaryColor;
    final accentColor = isDark ? const Color(0xFF34D399) : primaryColor;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subTextColor = isDark ? Colors.grey[400]! : const Color(0xFF64748B);
    final subtleFill =
        isDark ? const Color(0xFF232D29) : const Color(0xFFF1F5F9);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);

    final String trimmedSearch = _searchController.text.trim();

    // Base alumni list (excluding current user)
    final List<AlumniMap> baseAlumni = state.searchResults
        .whereType()
        .map((e) => AlumniMap.from(e))
        .where((u) {
      final uid = (u['userId'] ?? u['_id'] ?? '').toString();
      return uid.isNotEmpty && uid != _myUserId;
    }).toList();

    final int onlineCount =
        baseAlumni.where((u) => u['isOnline'] == true).length;

    // Collect distinct 4-digit graduation years for quick-filter pills
    final Set<String> availableYearsSet = {};
    for (final u in baseAlumni) {
      final y = (u['yearOfAttendance'] ?? '').toString().trim();
      if (RegExp(r'^\d{4}$').hasMatch(y)) availableYearsSet.add(y);
    }
    final List<String> availableYears = availableYearsSet.toList()
      ..sort((a, b) => b.compareTo(a));

    final String? effectiveSelectedYear =
        (_selectedYear != null && availableYearsSet.contains(_selectedYear))
            ? _selectedYear
            : null;

    // Apply instant Online + Year refinements on top of backend list
    final List<AlumniMap> visibleAlumni = baseAlumni.where((u) {
      if (_onlineOnly && u['isOnline'] != true) return false;
      if (effectiveSelectedYear != null) {
        final y = (u['yearOfAttendance'] ?? '').toString().trim();
        if (y != effectiveSelectedYear) return false;
      }
      return true;
    }).toList();

    // Smart Matches spotlight (shown on main All view when not actively filtering)
    final List<AlumniMap> smartMatches = state.smartMatches
        .whereType()
        .map((e) => AlumniMap.from(e))
        .where((u) {
      final uid = (u['userId'] ?? u['_id'] ?? '').toString();
      return uid.isNotEmpty && uid != _myUserId;
    }).toList();

    final bool showSpotlight = smartMatches.isNotEmpty &&
        trimmedSearch.isEmpty &&
        state.activeFilter == "All" &&
        !_onlineOnly &&
        effectiveSelectedYear == null;

    final double textScale =
        MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.35);
    final double gridCardHeight = 252.0 * textScale;

    return Scaffold(
      backgroundColor: scaffoldBg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // 1. COMPACT CONTENT-FIRST SEARCH BAR (Centered to 1180px on Desktop)
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: cardColor,
                border: Border(bottom: BorderSide(color: borderColor)),
              ),
              child: Align(
                alignment: Alignment.center,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1180),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: ValueListenableBuilder<TextEditingValue>(
                            valueListenable: _searchController,
                            builder: (context, value, _) {
                              return TextField(
                                controller: _searchController,
                                onChanged: (val) {
                                  if (_selectedYear != null) {
                                    setState(() => _selectedYear = null);
                                  }
                                  notifier.onSearchChanged(val);
                                },
                                style: AppFonts.text(
                                  fontSize: 14,
                                  color: textColor,
                                ),
                                decoration: InputDecoration(
                                  hintText: "Search alumni, role, org, year...",
                                  hintStyle: AppFonts.text(
                                    color: subTextColor,
                                    fontSize: 13.5,
                                  ),
                                  prefixIcon: Icon(
                                    Icons.search_rounded,
                                    color: accentColor,
                                    size: 20,
                                  ),
                                  filled: true,
                                  fillColor: subtleFill,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(28),
                                    borderSide: BorderSide(color: borderColor),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(28),
                                    borderSide: BorderSide(color: borderColor),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(28),
                                    borderSide: BorderSide(
                                      color: accentColor,
                                      width: 1.4,
                                    ),
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 11,
                                  ),
                                  suffixIcon: value.text.isNotEmpty
                                      ? IconButton(
                                          icon: Icon(
                                            Icons.close_rounded,
                                            size: 18,
                                            color: subTextColor,
                                          ),
                                          onPressed: () {
                                            _searchController.clear();
                                            notifier.onSearchChanged("");
                                          },
                                        )
                                      : null,
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Tooltip(
                          message: _isGridView
                              ? "Switch to List View"
                              : "Switch to Grid View",
                          child: Material(
                            color: subtleFill,
                            shape: CircleBorder(
                              side: BorderSide(color: borderColor),
                            ),
                            child: InkWell(
                              onTap: () =>
                                  setState(() => _isGridView = !_isGridView),
                              customBorder: const CircleBorder(),
                              child: SizedBox(
                                width: 42,
                                height: 42,
                                child: Icon(
                                  _isGridView
                                      ? Icons.view_agenda_outlined
                                      : Icons.grid_view_rounded,
                                  color: accentColor,
                                  size: 20,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // 2. SCROLLABLE MODERN DISCOVERY FEED
            Expanded(
              child: state.isLoadingDirectory && baseAlumni.isEmpty
                  ? const DirectorySkeleton()
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final double horizontalPad =
                            constraints.maxWidth > 1180
                                ? ((constraints.maxWidth - 1180) / 2) + 16
                                : 16;
                        final double effectiveWidth =
                            constraints.maxWidth.clamp(0.0, 1180.0);
                        final int crossAxisCount = effectiveWidth >= 1000
                            ? 4
                            : (effectiveWidth >= 680 ? 3 : 2);

                        return RefreshIndicator(
                          onRefresh: () async => await notifier.refresh(),
                          color: accentColor,
                          child: CustomScrollView(
                            controller: _scrollController,
                            physics: const AlwaysScrollableScrollPhysics(),
                            slivers: [
                              // A. FILTER PILLS + CLASS YEAR STRIP
                              SliverToBoxAdapter(
                                child: _buildFilterRail(
                                  state: state,
                                  notifier: notifier,
                                  availableYears: availableYears,
                                  selectedYear: effectiveSelectedYear,
                                  onlineCount: onlineCount,
                                  horizontalPad: horizontalPad,
                                  accentColor: accentColor,
                                  primaryColor: primaryColor,
                                  borderColor: borderColor,
                                  isDark: isDark,
                                ),
                              ),

                              // B. SMART MATCHES SPOTLIGHT
                              if (showSpotlight)
                                SliverToBoxAdapter(
                                  child: _buildSpotlightSection(
                                    smartMatches: smartMatches,
                                    cardHeight: gridCardHeight,
                                    crossAxisCount: crossAxisCount,
                                    horizontalPad: horizontalPad,
                                    isDark: isDark,
                                    cardColor: cardColor,
                                    textColor: textColor,
                                    subTextColor: subTextColor,
                                    subtleFill: subtleFill,
                                    borderColor: borderColor,
                                    primaryColor: primaryColor,
                                    accentColor: accentColor,
                                  ),
                                ),

                              // C. DIRECTORY SECTION HEADER
                              SliverToBoxAdapter(
                                child: Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    horizontalPad,
                                    showSpotlight ? 12 : 16,
                                    horizontalPad,
                                    10,
                                  ),
                                  child: Row(
                                    children: [
                                      Text(
                                        effectiveSelectedYear != null
                                            ? "Class of $effectiveSelectedYear"
                                            : (_onlineOnly
                                                ? "Online Right Now"
                                                : (state.activeFilter ==
                                                        "Classmates"
                                                    ? "Your Classmates"
                                                    : (trimmedSearch.isNotEmpty
                                                        ? "Search Results"
                                                        : "Explore Alumni"))),
                                        style: AppFonts.display(
                                          fontSize: 16.5,
                                          fontWeight: FontWeight.w800,
                                          color: textColor,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF10B981)
                                              .withValues(
                                                  alpha: isDark ? 0.16 : 0.10),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          "${visibleAlumni.length}",
                                          style: AppFonts.text(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: accentColor,
                                          ),
                                        ),
                                      ),
                                      const Spacer(),
                                      if (_onlineOnly ||
                                          effectiveSelectedYear != null ||
                                          state.activeFilter != "All")
                                        GestureDetector(
                                          onTap: () {
                                            setState(() {
                                              _onlineOnly = false;
                                              _selectedYear = null;
                                            });
                                            if (state.activeFilter != "All") {
                                              notifier.setFilter("All");
                                            }
                                          },
                                          child: Text(
                                            "Reset",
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
                              ),

                              // D. EMPTY STATE OR GRID / LIST CARDS
                              if (visibleAlumni.isEmpty)
                                SliverFillRemaining(
                                  hasScrollBody: false,
                                  child: _buildEmptyState(
                                    message: state.errorMessage ??
                                        (_onlineOnly
                                            ? "No alumni are online right now."
                                            : "No alumni match your filter."),
                                    subTextColor: subTextColor,
                                    accentColor: accentColor,
                                    showReset: _onlineOnly ||
                                        effectiveSelectedYear != null ||
                                        trimmedSearch.isNotEmpty ||
                                        state.activeFilter != "All",
                                    onReset: () {
                                      _searchController.clear();
                                      setState(() {
                                        _onlineOnly = false;
                                        _selectedYear = null;
                                      });
                                      notifier.onSearchChanged("");
                                      if (state.activeFilter != "All") {
                                        notifier.setFilter("All");
                                      }
                                    },
                                  ),
                                )
                              else if (_isGridView)
                                SliverPadding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: horizontalPad,
                                  ),
                                  sliver: SliverGrid(
                                    delegate: SliverChildBuilderDelegate(
                                      (context, index) => _buildDiscoveryCard(
                                        user: visibleAlumni[index],
                                        isDark: isDark,
                                        cardColor: cardColor,
                                        textColor: textColor,
                                        subTextColor: subTextColor,
                                        subtleFill: subtleFill,
                                        borderColor: borderColor,
                                        primaryColor: primaryColor,
                                        accentColor: accentColor,
                                      ),
                                      childCount: visibleAlumni.length,
                                    ),
                                    gridDelegate:
                                        SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: crossAxisCount,
                                      mainAxisExtent: gridCardHeight,
                                      crossAxisSpacing: 12,
                                      mainAxisSpacing: 12,
                                    ),
                                  ),
                                )
                              else
                                SliverPadding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: horizontalPad,
                                  ),
                                  sliver: SliverList(
                                    delegate: SliverChildBuilderDelegate(
                                      (context, index) => _buildExecutiveRow(
                                        user: visibleAlumni[index],
                                        isDark: isDark,
                                        cardColor: cardColor,
                                        textColor: textColor,
                                        subTextColor: subTextColor,
                                        subtleFill: subtleFill,
                                        borderColor: borderColor,
                                        primaryColor: primaryColor,
                                        accentColor: accentColor,
                                      ),
                                      childCount: visibleAlumni.length,
                                    ),
                                  ),
                                ),

                              // E. PAGINATION FOOTER
                              if (state.hasMore)
                                SliverToBoxAdapter(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 20,
                                    ),
                                    child: Center(
                                      child: state.isLoadingMore
                                          ? SizedBox(
                                              width: 24,
                                              height: 24,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2.5,
                                                color: accentColor,
                                              ),
                                            )
                                          : OutlinedButton.icon(
                                              onPressed: notifier.loadMore,
                                              icon: Icon(
                                                Icons.expand_more_rounded,
                                                color: accentColor,
                                              ),
                                              label: Text(
                                                "Load More Alumni",
                                                style: AppFonts.text(
                                                  fontWeight: FontWeight.w800,
                                                  color: accentColor,
                                                ),
                                              ),
                                              style: OutlinedButton.styleFrom(
                                                side: BorderSide(
                                                  color: accentColor.withValues(
                                                    alpha: 0.45,
                                                  ),
                                                ),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(20),
                                                ),
                                              ),
                                            ),
                                    ),
                                  ),
                                ),

                              const SliverPadding(
                                padding: EdgeInsets.only(bottom: 100),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterRail({
    required DirectoryState state,
    required DirectoryNotifier notifier,
    required List<String> availableYears,
    required String? selectedYear,
    required int onlineCount,
    required double horizontalPad,
    required Color accentColor,
    required Color primaryColor,
    required Color borderColor,
    required bool isDark,
  }) {
    Widget buildPill({
      required String label,
      required bool selected,
      required VoidCallback onTap,
      IconData? icon,
      Color? activeColor,
      bool showLiveDot = false,
    }) {
      final Color fill = activeColor ?? primaryColor;
      return GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7.5),
          decoration: BoxDecoration(
            color: selected
                ? fill
                : (isDark ? const Color(0xFF18201D) : Colors.white),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? fill : borderColor,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showLiveDot) ...[
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: selected ? Colors.white : const Color(0xFF10B981),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
              ] else if (icon != null) ...[
                Icon(
                  icon,
                  size: 14.5,
                  color: selected
                      ? Colors.white
                      : (activeColor ?? accentColor),
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: AppFonts.text(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected
                      ? Colors.white
                      : (isDark ? Colors.grey[200] : const Color(0xFF334155)),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.fromLTRB(horizontalPad, 12, horizontalPad, 4),
          child: Row(
            children: [
              buildPill(
                label: "All",
                icon: Icons.public_rounded,
                selected: state.activeFilter == "All" && !_onlineOnly,
                onTap: () {
                  setState(() => _onlineOnly = false);
                  notifier.setFilter("All");
                },
              ),
              const SizedBox(width: 8),
              buildPill(
                label: "Classmates",
                icon: Icons.school_rounded,
                selected: state.activeFilter == "Classmates",
                onTap: () {
                  setState(() => _selectedYear = null);
                  notifier.setFilter("Classmates");
                },
              ),
              const SizedBox(width: 8),
              buildPill(
                label:
                    onlineCount > 0 ? "Online • $onlineCount" : "Online Now",
                showLiveDot: true,
                activeColor: const Color(0xFF10B981),
                selected: _onlineOnly,
                onTap: () => setState(() => _onlineOnly = !_onlineOnly),
              ),
            ],
          ),
        ),
        if (availableYears.length > 1 && state.activeFilter != "Classmates")
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.fromLTRB(horizontalPad, 6, horizontalPad, 4),
            child: Row(
              children: [
                _buildYearChip(
                  label: "All Sets",
                  selected: selectedYear == null,
                  isDark: isDark,
                  accentColor: accentColor,
                  borderColor: borderColor,
                  onTap: () => setState(() => _selectedYear = null),
                ),
                ...availableYears.map(
                  (yr) => Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: _buildYearChip(
                      label: yr,
                      selected: selectedYear == yr,
                      isDark: isDark,
                      accentColor: accentColor,
                      borderColor: borderColor,
                      onTap: () => setState(
                        () => _selectedYear = selectedYear == yr ? null : yr,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildYearChip({
    required String label,
    required bool selected,
    required bool isDark,
    required Color accentColor,
    required Color borderColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5.5),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFF10B981).withValues(alpha: isDark ? 0.18 : 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? const Color(0xFF10B981).withValues(alpha: 0.65)
                : borderColor,
          ),
        ),
        child: Text(
          label,
          style: AppFonts.text(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected
                ? (isDark ? const Color(0xFF34D399) : const Color(0xFF047857))
                : (isDark ? Colors.grey[400] : const Color(0xFF475569)),
          ),
        ),
      ),
    );
  }

  Widget _buildSpotlightSection({
    required List<AlumniMap> smartMatches,
    required double cardHeight,
    required int crossAxisCount,
    required double horizontalPad,
    required bool isDark,
    required Color cardColor,
    required Color textColor,
    required Color subTextColor,
    required Color subtleFill,
    required Color borderColor,
    required Color primaryColor,
    required Color accentColor,
  }) {
    final int cols = smartMatches.length < crossAxisCount
        ? smartMatches.length.clamp(1, crossAxisCount)
        : crossAxisCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(horizontalPad, 12, horizontalPad, 10),
          child: Row(
            children: [
              const Icon(
                Icons.auto_awesome_rounded,
                size: 17,
                color: Color(0xFF10B981),
              ),
              const SizedBox(width: 6),
              Text(
                "Smart Matches For You",
                style: AppFonts.display(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 2.5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981)
                      .withValues(alpha: isDark ? 0.16 : 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  "${smartMatches.length}",
                  style: AppFonts.text(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: accentColor,
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: horizontalPad),
          child: GridView.builder(
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: smartMatches.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: cols,
              mainAxisExtent: cardHeight,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            itemBuilder: (context, index) => _buildDiscoveryCard(
              user: smartMatches[index],
              isDark: isDark,
              cardColor: cardColor,
              textColor: textColor,
              subTextColor: subTextColor,
              subtleFill: subtleFill,
              borderColor: borderColor,
              primaryColor: primaryColor,
              accentColor: accentColor,
              isSmartMatch: true,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDiscoveryCard({
    required AlumniMap user,
    required bool isDark,
    required Color cardColor,
    required Color textColor,
    required Color subTextColor,
    required Color subtleFill,
    required Color borderColor,
    required Color primaryColor,
    required Color accentColor,
    bool isSmartMatch = false,
  }) {
    final String name = (user['fullName'] ?? "Alumnus").toString().trim();
    final String job = (user['jobTitle'] ?? "").toString().trim();
    final String org = (user['organization'] ?? "").toString().trim();
    final String img = (user['profilePicture'] ?? "").toString();
    final bool isOnline = user['isOnline'] == true;
    final String rawYear = (user['yearOfAttendance'] ?? "").toString().trim();
    final bool hasYear = RegExp(r'^\d{4}$').hasMatch(rawYear);
    final String rawProg = (user['programmeTitle'] ??
            user['programme'] ??
            user['course'] ??
            '')
        .toString()
        .trim();
    final String customProg = (user['customProgramme'] ?? '').toString().trim();
    final String programme =
        (rawProg.toLowerCase() == 'other' && customProg.isNotEmpty)
            ? customProg
            : rawProg;
    final List<dynamic> mutuals = user['mutualConnections'] is List
        ? user['mutualConnections'] as List
        : const [];
    final List<String> skills = user['skills'] is List
        ? (user['skills'] as List)
            .map((e) => e?.toString().trim() ?? '')
            .where((e) => e.isNotEmpty)
            .toList()
        : const [];

    final String subtitle = job.isNotEmpty && org.isNotEmpty
        ? "$job • $org"
        : (job.isNotEmpty
            ? job
            : (org.isNotEmpty ? org : "ASCON Alumni Member"));

    final String contextTag = skills.isNotEmpty
        ? skills.first
        : (programme.isNotEmpty ? programme : "");

    return BouncingCard(
      onTap: () => _openProfile(user),
      child: Container(
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: (isOnline || isSmartMatch)
                ? const Color(0xFF10B981).withValues(alpha: isDark ? 0.35 : 0.28)
                : borderColor,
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
        child: Stack(
          children: [
            if (hasYear)
              Positioned(
                top: 10,
                right: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7.5,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: subtleFill,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: borderColor),
                  ),
                  child: Text(
                    rawYear,
                    style: AppFonts.text(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? const Color(0xFFCBD5E1)
                          : const Color(0xFF475569),
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
              child: Column(
                children: [
                  // Avatar with Emerald-Mint Ring & Live Dot
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(2.5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: (isOnline || isSmartMatch)
                              ? const LinearGradient(
                                  colors: [
                                    Color(0xFF14532D),
                                    Color(0xFF10B981),
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                )
                              : null,
                          border: (isOnline || isSmartMatch)
                              ? null
                              : Border.all(color: borderColor, width: 1.8),
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(1.5),
                          decoration: BoxDecoration(
                            color: cardColor,
                            shape: BoxShape.circle,
                          ),
                          child: RobustAvatar(
                            imageUrl: img,
                            name: name,
                            radius: 28,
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
                  const SizedBox(height: 10),

                  // Name + Verified Badge
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: AppFonts.display(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                            color: textColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 3.5),
                      Icon(
                        Icons.verified_rounded,
                        size: 13.5,
                        color: accentColor,
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),

                  // Role & Organization
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: AppFonts.text(
                      fontSize: 11,
                      height: 1.25,
                      fontWeight: FontWeight.w500,
                      color: subTextColor,
                    ),
                  ),

                  if (contextTag.isNotEmpty) ...[
                    const SizedBox(height: 7),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981)
                            .withValues(alpha: isDark ? 0.14 : 0.09),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        contextTag,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.text(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: accentColor,
                        ),
                      ),
                    ),
                  ],

                  const Spacer(),

                  if (mutuals.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: _buildMutualBadge(
                        context: context,
                        mutuals: mutuals,
                        isDark: isDark,
                      ),
                    ),

                  // Connect CTA (Solid Emerald for Smart Matches, Tonal Mint for Explore)
                  SizedBox(
                    width: double.infinity,
                    height: 34,
                    child: ElevatedButton.icon(
                      onPressed: () => _openChat(user),
                      icon: Icon(
                        Icons.chat_bubble_outline_rounded,
                        size: 13.5,
                        color: isSmartMatch
                            ? Colors.white
                            : (isDark
                                ? const Color(0xFF34D399)
                                : const Color(0xFF14532D)),
                      ),
                      label: Text(
                        isSmartMatch ? "Say Hi" : "Message",
                        style: AppFonts.text(
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                          color: isSmartMatch
                              ? Colors.white
                              : (isDark
                                  ? const Color(0xFF34D399)
                                  : const Color(0xFF14532D)),
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isSmartMatch
                            ? primaryColor
                            : const Color(0xFF10B981)
                                .withValues(alpha: isDark ? 0.16 : 0.11),
                        elevation: 0,
                        shadowColor: Colors.transparent,
                        padding: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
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

  Widget _buildExecutiveRow({
    required AlumniMap user,
    required bool isDark,
    required Color cardColor,
    required Color textColor,
    required Color subTextColor,
    required Color subtleFill,
    required Color borderColor,
    required Color primaryColor,
    required Color accentColor,
  }) {
    final String name = (user['fullName'] ?? "Alumnus").toString().trim();
    final String job = (user['jobTitle'] ?? "").toString().trim();
    final String org = (user['organization'] ?? "").toString().trim();
    final String img = (user['profilePicture'] ?? "").toString();
    final bool isOnline = user['isOnline'] == true;
    final String rawYear = (user['yearOfAttendance'] ?? "").toString().trim();
    final bool hasYear = RegExp(r'^\d{4}$').hasMatch(rawYear);
    final List<dynamic> mutuals = user['mutualConnections'] is List
        ? user['mutualConnections'] as List
        : const [];
    final String subtitle = job.isNotEmpty && org.isNotEmpty
        ? "$job • $org"
        : (job.isNotEmpty
            ? job
            : (org.isNotEmpty ? org : "ASCON Alumni Member"));

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: BouncingCard(
        onTap: () => _openProfile(user),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isOnline
                  ? const Color(0xFF10B981).withValues(alpha: 0.35)
                  : borderColor,
            ),
            boxShadow: [
              if (!isDark)
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
            ],
          ),
          child: Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  RobustAvatar(
                    imageUrl: img,
                    name: name,
                    radius: 26,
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
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.display(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                              color: textColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.verified_rounded,
                          size: 14,
                          color: accentColor,
                        ),
                        if (hasYear) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: subtleFill,
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(color: borderColor),
                            ),
                            child: Text(
                              rawYear,
                              style: AppFonts.text(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? const Color(0xFFCBD5E1)
                                    : const Color(0xFF475569),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.text(
                        fontSize: 12,
                        color: subTextColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (mutuals.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      _buildMutualBadge(
                        context: context,
                        mutuals: mutuals,
                        isDark: isDark,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: () => _openChat(user),
                tooltip: "Message",
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981)
                      .withValues(alpha: isDark ? 0.16 : 0.10),
                ),
                icon: Icon(
                  Icons.chat_bubble_outline_rounded,
                  size: 18,
                  color: accentColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMutualBadge({
    required BuildContext context,
    required List<dynamic> mutuals,
    required bool isDark,
  }) {
    String mutualText = "${mutuals.length} mutuals";
    String firstAvatar = "";
    String firstFullName = "Peer";
    if (mutuals.first is Map) {
      final first = AlumniMap.from(mutuals.first as Map);
      firstFullName = first['fullName']?.toString().trim() ?? "Peer";
      final firstName = _extractCleanFirstName(firstFullName);
      firstAvatar = first['profilePicture']?.toString() ?? "";
      mutualText = mutuals.length == 1
          ? "$firstName is a mutual"
          : "$firstName + ${mutuals.length - 1} mutual${mutuals.length - 1 > 1 ? 's' : ''}";
    }

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => _showMutualConnectionsSheet(context, mutuals),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            RobustAvatar(
              imageUrl: firstAvatar,
              name: firstFullName,
              radius: 9,
              isDark: isDark,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                mutualText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.text(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.grey[400] : const Color(0xFF475569),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState({
    required String message,
    required Color subTextColor,
    required Color accentColor,
    required bool showReset,
    required VoidCallback onReset,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.people_outline_rounded,
                size: 56, color: Colors.grey[400]),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppFonts.text(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: subTextColor,
              ),
            ),
            if (showReset) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: onReset,
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: accentColor),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                child: Text(
                  "Show All Alumni",
                  style: AppFonts.text(
                    fontWeight: FontWeight.w800,
                    color: accentColor,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class BouncingCard extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;

  const BouncingCard({super.key, required this.child, required this.onTap});

  @override
  State<BouncingCard> createState() => _BouncingCardState();
}

class _BouncingCardState extends State<BouncingCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 95),
    );
    _scale = Tween<double>(begin: 1.0, end: 0.97).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _controller.forward(),
      onTapUp: (_) => _controller.reverse(),
      onTapCancel: () => _controller.reverse(),
      onTap: widget.onTap,
      child: ScaleTransition(scale: _scale, child: widget.child),
    );
  }
}