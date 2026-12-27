import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ascon_mobile/config/theme.dart';
import 'package:vibration/vibration.dart';

import '../viewmodels/profile_view_model.dart';
import '../viewmodels/updates_view_model.dart';
import '../widgets/robust_avatar.dart';
import '../widgets/shimmer_utils.dart';
import '../widgets/updates/highlight_card.dart';
import '../widgets/updates/highlights_section.dart';
import '../widgets/updates/post_card.dart';
import '../widgets/updates/sheets/create_post_sheet.dart';

typedef UpdatePostMap = Map<String, dynamic>;

class UpdatesScreen extends ConsumerStatefulWidget {
  const UpdatesScreen({super.key});

  @override
  ConsumerState<UpdatesScreen> createState() => _UpdatesScreenState();
}

class _UpdatesScreenState extends ConsumerState<UpdatesScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _activeFilter = 'All'; // All, Photos, My Posts

  @override
  void initState() {
    super.initState();
    final existingQuery = ref.read(updatesProvider).searchQuery;
    if (existingQuery.isNotEmpty) {
      _searchController.text = existingQuery;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleRefresh() async {
    if (!kIsWeb) {
      Vibration.hasVibrator().then((v) {
        if (v) Vibration.vibrate(duration: 15);
      }).catchError((_) {});
    }
    await ref.read(updatesProvider.notifier).loadData();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String>(
      updatesProvider.select((s) => s.searchQuery),
      (_, nextQuery) {
        if (_searchController.text != nextQuery) {
          _searchController.text = nextQuery;
          _searchController.selection = TextSelection.collapsed(
            offset: nextQuery.length,
          );
        }
      },
    );

    final updateState = ref.watch(updatesProvider);
    final profileState = ref.watch(profileProvider);
    final notifier = ref.read(updatesProvider.notifier);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;
    final cardColor = Theme.of(context).cardColor;
    final primaryColor = Theme.of(context).primaryColor;
    final accentColor = isDark ? Colors.green[300]! : primaryColor;
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final subTextColor = isDark ? Colors.grey[400]! : Colors.grey[600]!;
    final subtleFill =
        isDark ? const Color(0xFF262626) : const Color(0xFFF3F4F6);

    final String? myId = updateState.currentUserId;
    final String myName =
        (profileState.userProfile?['fullName'] ?? 'Alumnus').toString().trim();
    final String? myAvatar =
        profileState.userProfile?['profilePicture']?.toString();

    final List<UpdatePostMap> searchedPosts = updateState.filteredPosts
        .whereType()
        .map((p) => Map<String, dynamic>.from(p))
        .toList();

    final int photosCount = searchedPosts
        .where((p) => p['mediaType'] != null && p['mediaType'] != 'none')
        .length;
    final int myPostsCount = myId == null
        ? 0
        : searchedPosts
            .where((p) => (p['authorId'] ?? '').toString() == myId)
            .length;

    final List<UpdatePostMap> visiblePosts = searchedPosts.where((p) {
      if (_activeFilter == 'Photos') {
        return p['mediaType'] != null && p['mediaType'] != 'none';
      }
      if (_activeFilter == 'My Posts') {
        return myId != null && (p['authorId'] ?? '').toString() == myId;
      }
      return true;
    }).toList();

    final List<UpdatePostMap> highlightsList = updateState.highlights
        .whereType()
        .map((h) => Map<String, dynamic>.from(h))
        .toList();

    Widget buildComposerBar() {
      return Container(
        margin: const EdgeInsets.fromLTRB(16, 10, 16, 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(18),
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
                offset: const Offset(0, 3),
              ),
          ],
        ),
        child: Row(
          children: [
            RobustAvatar(
              imageUrl: myAvatar,
              name: myName,
              radius: 20,
              isDark: isDark,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: InkWell(
                onTap: () => CreatePostSheet.show(context),
                borderRadius: BorderRadius.circular(24),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: subtleFill,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Text(
                    "Share a milestone, news, or photo...",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.text(
                      fontSize: 13.5,
                      color: subTextColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: () => CreatePostSheet.show(context),
              borderRadius: BorderRadius.circular(18),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981)
                      .withValues(alpha: isDark ? 0.18 : 0.12),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(
                  Icons.photo_library_rounded,
                  size: 18,
                  color: Color(0xFF10B981),
                ),
              ),
            ),
          ],
        ),
      );
    }

    Widget buildFilterRail() {
      Widget pill(String label, String key) {
        final bool selected = _activeFilter == key;
        return GestureDetector(
          onTap: () => setState(() => _activeFilter = key),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6.5),
            decoration: BoxDecoration(
              color: selected
                  ? primaryColor
                  : (isDark ? const Color(0xFF222222) : Colors.white),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: selected
                    ? primaryColor
                    : (isDark
                        ? Colors.white.withValues(alpha: 0.1)
                        : Colors.grey.withValues(alpha: 0.25)),
              ),
            ),
            child: Text(
              label,
              style: AppFonts.text(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: selected
                    ? Colors.white
                    : (isDark ? Colors.grey[300] : const Color(0xFF374151)),
              ),
            ),
          ),
        );
      }

      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
        child: Row(
          children: [
            pill(
              searchedPosts.isNotEmpty
                  ? "All (${searchedPosts.length})"
                  : "All",
              'All',
            ),
            const SizedBox(width: 8),
            pill(
              photosCount > 0 ? "Photos ($photosCount)" : "Photos",
              'Photos',
            ),
            const SizedBox(width: 8),
            pill(
              myPostsCount > 0 ? "My Posts ($myPostsCount)" : "My Posts",
              'My Posts',
            ),
          ],
        ),
      );
    }

    Widget buildFramedPost(UpdatePostMap post) {
      return Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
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
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: PostCard(
            post: post,
            isAdmin: updateState.isAdmin,
            myId: myId,
            showBottomDivider: false,
          ),
        ),
      );
    }

    Widget buildErrorBanner() {
      return Container(
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.redAccent.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                updateState.errorMessage!,
                style: AppFonts.text(
                  color: Colors.redAccent,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            TextButton(
              onPressed: () => notifier.loadData(),
              child: const Text("Retry"),
            ),
          ],
        ),
      );
    }

    Widget buildEmptyState() {
      final bool hasFilter = _activeFilter != 'All' ||
          updateState.searchQuery.trim().isNotEmpty;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.forum_outlined,
                  size: 38,
                  color: accentColor,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                _activeFilter == 'Photos'
                    ? "No photo updates yet"
                    : (_activeFilter == 'My Posts'
                        ? "You haven't posted yet"
                        : "No updates found"),
                style: AppFonts.text(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                hasFilter
                    ? "Try switching filters or clearing your search."
                    : "Be the first to share news with the ASCON community.",
                textAlign: TextAlign.center,
                style: AppFonts.text(fontSize: 13, color: subTextColor),
              ),
              const SizedBox(height: 16),
              if (hasFilter)
                OutlinedButton(
                  onPressed: () {
                    _searchController.clear();
                    notifier.searchPosts("");
                    setState(() => _activeFilter = 'All');
                  },
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: accentColor),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  child: Text(
                    "Show All Updates",
                    style: AppFonts.text(
                      fontWeight: FontWeight.w800,
                      color: accentColor,
                    ),
                  ),
                )
              else
                ElevatedButton.icon(
                  onPressed: () => CreatePostSheet.show(context),
                  icon: const Icon(Icons.edit_rounded, size: 16),
                  label: Text(
                    "Create First Update",
                    style: AppFonts.text(fontWeight: FontWeight.w800),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    Widget buildFeedSlivers({required bool includeInlineHighlights}) {
      return RefreshIndicator(
        onRefresh: _handleRefresh,
        color: const Color(0xFFD4AF37),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: buildFilterRail()),
            SliverToBoxAdapter(child: buildComposerBar()),
            if (includeInlineHighlights)
              HighlightsSection(
                highlights: highlightsList,
                isSearching: updateState.searchQuery.trim().isNotEmpty,
              ),
            if (updateState.errorMessage != null)
              SliverToBoxAdapter(child: buildErrorBanner()),
            const SliverToBoxAdapter(child: SizedBox(height: 6)),
            if (updateState.isLoading && updateState.posts.isEmpty)
              const SliverFillRemaining(child: FeedSkeleton())
            else if (visiblePosts.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: buildEmptyState(),
              )
            else
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) => buildFramedPost(visiblePosts[index]),
                  childCount: visiblePosts.length,
                ),
              ),
            const SliverPadding(padding: EdgeInsets.only(bottom: 110)),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: scaffoldBg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // 1. UNIFIED FULL-WIDTH CONTENT-FIRST SEARCH + CREATE HEADER
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              decoration: BoxDecoration(
                color: cardColor,
                border: Border(
                  bottom: BorderSide(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.06)
                        : Colors.grey.withValues(alpha: 0.14),
                  ),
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
              child: Row(
                children: [
                  Expanded(
                    child: ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _searchController,
                      builder: (_, value, __) {
                        return TextField(
                          controller: _searchController,
                          onChanged: notifier.searchPosts,
                          style: AppFonts.text(
                            fontSize: 14,
                            color: textColor,
                          ),
                          decoration: InputDecoration(
                            hintText: "Search updates, people...",
                            hintStyle: AppFonts.text(
                              color: Colors.grey[500],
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
                              borderRadius: BorderRadius.circular(30),
                              borderSide: BorderSide.none,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(30),
                              borderSide: BorderSide.none,
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(30),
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
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                    ),
                                    onPressed: () {
                                      _searchController.clear();
                                      notifier.searchPosts("");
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
                    message: "New Update",
                    child: InkWell(
                      onTap: () => CreatePostSheet.show(context),
                      borderRadius: BorderRadius.circular(22),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: primaryColor,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.add_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // 2. FULL-WIDTH RESPONSIVE FEED (STICKY HIGHLIGHTS RAIL ON WIDE SCREENS)
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final bool isWide = constraints.maxWidth >= 960;

                  if (!isWide) {
                    return buildFeedSlivers(includeInlineHighlights: true);
                  }

                  final double railWidth =
                      (constraints.maxWidth * 0.32).clamp(300.0, 380.0);

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: buildFeedSlivers(includeInlineHighlights: false),
                      ),
                      Container(
                        width: railWidth,
                        decoration: BoxDecoration(
                          border: Border(
                            left: BorderSide(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.06)
                                  : Colors.grey.withValues(alpha: 0.14),
                            ),
                          ),
                        ),
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.auto_awesome_rounded,
                                    size: 17,
                                    color: Color(0xFFD4AF37),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    "ASCON Highlights",
                                    style: AppFonts.text(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w900,
                                      color: textColor,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              if (highlightsList.isEmpty)
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: cardColor,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.08)
                                          : Colors.grey.withValues(alpha: 0.16),
                                    ),
                                  ),
                                  child: Text(
                                    "ASCON training briefs and programme highlights will appear here.",
                                    style: AppFonts.text(
                                      fontSize: 13,
                                      color: subTextColor,
                                      height: 1.4,
                                    ),
                                  ),
                                )
                              else
                                ...highlightsList.map(
                                  (item) => HighlightCard(
                                    item: item,
                                    isWideRow: true,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}