import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ascon_mobile/config/theme.dart';
import 'package:go_router/go_router.dart';
import '../services/data_service.dart';
import '../viewmodels/dashboard_view_model.dart';
import 'robust_avatar.dart';

class ChapterCard extends ConsumerStatefulWidget {
  const ChapterCard({super.key});

  @override
  ConsumerState<ChapterCard> createState() => _ChapterCardState();
}

class _ChapterCardState extends ConsumerState<ChapterCard> {
  List<dynamic> _groups = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchGroups();
  }

  Future<void> _fetchGroups() async {
    try {
      final groups = await DataService().fetchMyGroups();
      if (mounted) {
        setState(() {
          _groups = groups;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _navigateToChat(BuildContext context, Map<String, dynamic> group) {
    final String groupId = (group['_id'] ?? '').toString().trim();
    if (groupId.isEmpty) return;

    context.push('/chat_detail', extra: {
      'conversationId': null,
      'receiverId': groupId,
      'receiverName': group['name']?.toString() ?? 'Community Group',
      'receiverProfilePic': group['icon']?.toString(),
      'isOnline': false,
      'lastSeen': null,
      'isGroup': true,
      'groupId': groupId,
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<DashboardState>(dashboardProvider, (prev, next) {
      final bool yearChanged = prev != null && prev.year != next.year;
      final bool finishedRefresh =
          prev != null && prev.isLoading && !next.isLoading;
      if (yearChanged || finishedRefresh) {
        _fetchGroups();
      }
    });

    if (_isLoading) return const SizedBox.shrink();
    
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_groups.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      children: _groups.whereType().map((rawGroup) {
        final group = Map<String, dynamic>.from(rawGroup);
        final String name = group['name']?.toString() ?? 'Community Group';
        final String? iconUrl = group['icon']?.toString().trim();
        final int memberCount = group['memberCount'] is num
            ? (group['memberCount'] as num).toInt()
            : 0;
        final String metaText = memberCount > 0
            ? "MY COMMUNITY • $memberCount ${memberCount == 1 ? 'member' : 'members'}"
            : "MY COMMUNITY";

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF14532D), Color(0xFF1B5E3A)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF14532D)
                      .withValues(alpha: isDark ? 0.35 : 0.22),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => _navigateToChat(context, group),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  child: Row(
                    children: [
                      if (iconUrl != null && iconUrl.startsWith('http'))
                        RobustAvatar(
                          imageUrl: iconUrl,
                          name: name,
                          radius: 21,
                          isDark: true,
                        )
                      else
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.groups_rounded,
                            color: Color(0xFF6EE7B7),
                            size: 22,
                          ),
                        ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              metaText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppFonts.text(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFFA7F3D0),
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              name,
                              style: AppFonts.text(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 13, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              "Chat",
                              style: AppFonts.text(
                                fontSize: 12,
                                color: const Color(0xFF14532D),
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 3),
                            const Icon(
                              Icons.arrow_forward_rounded,
                              size: 13,
                              color: Color(0xFF14532D),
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
        );
      }).toList(),
    );
  }
}