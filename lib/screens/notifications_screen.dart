import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:timeago/timeago.dart' as timeago;

import 'package:ascon_mobile/config/theme.dart';
import '../services/api_client.dart';
import '../services/notification_service.dart';
import '../viewmodels/badge_view_model.dart';
import '../widgets/robust_avatar.dart';

typedef _NotifMap = Map<String, dynamic>;

enum _NotifFilter { all, unread, community, events }

class _NotifVisualStyle {
  final IconData icon;
  final Color color;
  final String label;

  const _NotifVisualStyle({
    required this.icon,
    required this.color,
    required this.label,
  });
}

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  static const Color _brandEmerald = Color(0xFF1B5E3A);
  static const Color _freshMint = Color(0xFF10B981);
  static const Color _champagneGold = Color(0xFFD97706);
  static const Color _coralAccent = Color(0xFFF43F5E);

  final ApiClient _api = ApiClient();
  List<_NotifMap> _notifications = [];
  _NotifFilter _activeFilter = _NotifFilter.all;
  bool _isLoading = true;
  bool _isClearing = false;
  bool _isMarkingAll = false;
  String? _fetchError;

  @override
  void initState() {
    super.initState();
    _fetchNotifications();
  }

  void _handleBack() {
    if (context.canPop()) {
      context.pop();
    } else if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      context.go('/home');
    }
  }

  Future<void> _fetchNotifications() async {
    if (mounted) setState(() => _fetchError = null);
    try {
      final res = await _api.get('/api/notifications/my-notifications');
      if (!mounted) return;
      final body = res['data'];
      List<dynamic> rawItems = [];
      if (body is Map && body['data'] is List) {
        rawItems = body['data'] as List;
      } else if (body is List) {
        rawItems = body;
      }

      final parsed = rawItems
          .whereType()
          .map((m) => _NotifMap.from(m))
          .toList();

      setState(() {
        _notifications = parsed;
        _isLoading = false;
        _fetchError = null;
      });
    } catch (_) {
      if (!mounted) return;
      final bool hadItems = _notifications.isNotEmpty;
      setState(() {
        _isLoading = false;
        _fetchError = hadItems
            ? null
            : "Could not load notifications. Pull down to retry.";
      });
      if (hadItems) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Failed to refresh notifications."),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _deleteNotification(String id) async {
    if (id.isEmpty) return;
    final idx = _notifications.indexWhere((n) => n['_id']?.toString() == id);
    if (idx == -1) return;
    final removed = _notifications[idx];

    if (!kIsWeb) HapticFeedback.lightImpact();
    setState(() {
      _notifications.removeAt(idx);
    });

    try {
      await _api.delete('/api/notifications/$id');
      ref.read(badgeProvider.notifier).refreshNotificationBadge();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        final safeIndex = idx.clamp(0, _notifications.length);
        _notifications.insert(safeIndex, removed);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Failed to delete notification"),
          backgroundColor: _coralAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _markAllRead() async {
    if (_isMarkingAll) return;
    if (!kIsWeb) HapticFeedback.selectionClick();

    final previous =
        _notifications.map((n) => _NotifMap.from(n)).toList();
    setState(() {
      _isMarkingAll = true;
      _notifications = _notifications
          .map((n) => {..._NotifMap.from(n), 'isRead': true})
          .toList();
    });

    try {
      await _api.put('/api/notifications/read-all', {});
      ref.read(badgeProvider.notifier).refreshNotificationBadge();
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text("All notifications marked as read"),
              behavior: SnackBarBehavior.floating,
              duration: Duration(seconds: 2),
            ),
          );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _notifications = previous);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Failed to mark all as read"),
            backgroundColor: _coralAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isMarkingAll = false);
    }
  }

  Future<void> _clearAll() async {
    if (_isClearing || _notifications.isEmpty) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          "Clear All Notifications?",
          style: AppFonts.display(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        content: Text(
          "This will permanently clear your notification history.",
          style: AppFonts.body(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Cancel"),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: _coralAccent,
              foregroundColor: Colors.white,
            ),
            child: const Text("Clear All"),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    setState(() => _isClearing = true);
    try {
      await _api.delete('/api/notifications/clear/all');
      if (mounted) {
        setState(() => _notifications = []);
        ref.read(badgeProvider.notifier).refreshBadges();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Failed to clear notifications"),
            backgroundColor: _coralAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isClearing = false);
    }
  }

  Future<void> _handleTapNotification(_NotifMap item) async {
    final id = item['_id']?.toString();
    final badgeNotifier = ref.read(badgeProvider.notifier);

    if (id != null && id.isNotEmpty) {
      final currentIdx =
          _notifications.indexWhere((n) => n['_id']?.toString() == id);
      if (currentIdx != -1 && _notifications[currentIdx]['isRead'] != true) {
        setState(() {
          _notifications[currentIdx] = {
            ..._notifications[currentIdx],
            'isRead': true,
          };
        });
        _api.put('/api/notifications/$id/read', {}).then((_) {
          badgeNotifier.refreshNotificationBadge();
        }).catchError((_) {
          if (mounted) {
            final rollbackIdx =
                _notifications.indexWhere((n) => n['_id']?.toString() == id);
            if (rollbackIdx != -1) {
              setState(() {
                _notifications[rollbackIdx] = {
                  ..._notifications[rollbackIdx],
                  'isRead': false,
                };
              });
            }
          }
        });
      }
    }

    if (item['data'] is Map && (item['data'] as Map).isNotEmpty) {
      final navData = _NotifMap.from(item['data'] as Map);
      if (item['senderId'] != null && navData['senderId'] == null) {
        navData['senderId'] = item['senderId'];
      }
      NotificationService().handleNavigation(navData);
    }
  }

  bool _isEventOrBrief(_NotifMap item) {
    final data = item['data'] is Map ? item['data'] as Map : const {};
    final type = (data['type'] ?? '').toString().toLowerCase();
    final route = (data['route'] ?? '').toString().toLowerCase();
    return type == 'event' ||
        type == 'programme' ||
        route == 'event_detail' ||
        route == 'programme_detail' ||
        (item['isBroadcast'] == true && type != 'new_update');
  }

  bool _isCommunity(_NotifMap item) {
    final data = item['data'] is Map ? item['data'] as Map : const {};
    final type = (data['type'] ?? '').toString().toLowerCase();
    final route = (data['route'] ?? '').toString().toLowerCase();
    return type == 'post_like' ||
        type == 'post_comment' ||
        type == 'new_update' ||
        type == 'new_alumni' ||
        type == 'new_match' ||
        route == 'updates' ||
        route == 'alumni_detail' ||
        route == 'group_info' ||
        route == 'group_chat';
  }

  _NotifVisualStyle _resolveVisualStyle(_NotifMap item) {
    final data = item['data'] is Map ? item['data'] as Map : const {};
    final type = (data['type'] ?? '').toString().toLowerCase();
    final route = (data['route'] ?? '').toString().toLowerCase();
    final bool isBroadcast = item['isBroadcast'] == true;

    if (type == 'post_like') {
      return const _NotifVisualStyle(
        icon: Icons.favorite_rounded,
        color: _coralAccent,
        label: 'Like',
      );
    }
    if (type == 'post_comment') {
      return const _NotifVisualStyle(
        icon: Icons.chat_bubble_rounded,
        color: _freshMint,
        label: 'Comment',
      );
    }
    if (type == 'new_update' || route == 'updates') {
      return const _NotifVisualStyle(
        icon: Icons.dynamic_feed_rounded,
        color: _freshMint,
        label: 'Community',
      );
    }
    if (type == 'event' || route == 'event_detail') {
      return const _NotifVisualStyle(
        icon: Icons.event_rounded,
        color: _brandEmerald,
        label: 'Event',
      );
    }
    if (type == 'programme' || route == 'programme_detail') {
      return const _NotifVisualStyle(
        icon: Icons.school_rounded,
        color: _champagneGold,
        label: 'Programme',
      );
    }
    if (type == 'new_match') {
      return const _NotifVisualStyle(
        icon: Icons.auto_awesome_rounded,
        color: _champagneGold,
        label: 'Smart Match',
      );
    }
    if (type == 'new_alumni' || route == 'alumni_detail') {
      return const _NotifVisualStyle(
        icon: Icons.person_add_alt_1_rounded,
        color: Color(0xFF0D9488),
        label: 'Classmate',
      );
    }
    if (route == 'group_info' || route == 'group_chat') {
      return const _NotifVisualStyle(
        icon: Icons.groups_rounded,
        color: Color(0xFF4F46E5),
        label: 'Group',
      );
    }
    if (isBroadcast) {
      return const _NotifVisualStyle(
        icon: Icons.campaign_rounded,
        color: _brandEmerald,
        label: 'Announcement',
      );
    }
    return const _NotifVisualStyle(
      icon: Icons.notifications_rounded,
      color: _brandEmerald,
      label: 'Alert',
    );
  }

  String _timeBucketLabel(DateTime localDate) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final itemDay = DateTime(localDate.year, localDate.month, localDate.day);
    final diff = today.difference(itemDay).inDays;

    if (diff <= 0) return 'TODAY';
    if (diff == 1) return 'YESTERDAY';
    if (diff < 7) return 'THIS WEEK';
    return 'EARLIER';
  }

  String? _extractImageUrl(_NotifMap item) {
    final data = item['data'] is Map ? item['data'] as Map : const {};
    final raw = (data['profilePicture'] ?? data['image'] ?? '').toString().trim();
    if (raw.startsWith('http') &&
        !raw.toLowerCase().contains('default-user') &&
        !raw.toLowerCase().contains('profile/picture')) {
      return raw;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;
    final cardColor = Theme.of(context).cardColor;
    final accentColor = isDark ? const Color(0xFF34D399) : _brandEmerald;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subTextColor = isDark ? Colors.grey[400]! : const Color(0xFF64748B);
    final subtleFill =
        isDark ? const Color(0xFF222B27) : const Color(0xFFF1F5F9);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);

    final int unreadCount =
        _notifications.where((n) => n['isRead'] != true).length;
    final int communityCount = _notifications.where(_isCommunity).length;
    final int eventsCount = _notifications.where(_isEventOrBrief).length;

    final List<_NotifMap> visibleItems = _notifications.where((item) {
      switch (_activeFilter) {
        case _NotifFilter.unread:
          return item['isRead'] != true;
        case _NotifFilter.community:
          return _isCommunity(item);
        case _NotifFilter.events:
          return _isEventOrBrief(item);
        case _NotifFilter.all:
          return true;
      }
    }).toList();

    // Group into chronological timeline entries (String header or _NotifMap item)
    final List<Object> timelineEntries = [];
    String? lastBucket;
    for (final item in visibleItems) {
      final parsed =
          DateTime.tryParse(item['createdAt']?.toString() ?? '')?.toLocal() ??
              DateTime.now();
      final bucket = _timeBucketLabel(parsed);
      if (bucket != lastBucket) {
        timelineEntries.add(bucket);
        lastBucket = bucket;
      }
      timelineEntries.add(item);
    }

    return Scaffold(
      backgroundColor: scaffoldBg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // 1. EDITORIAL HEADER (Fixes invisible white title & adds centered desktop framing)
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: cardColor,
                border: Border(bottom: BorderSide(color: borderColor)),
                boxShadow: [
                  if (!isDark)
                    BoxShadow(
                      color: const Color(0xFF0F172A).withValues(alpha: 0.03),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Tooltip(
                              message: "Back",
                              child: Material(
                                color: subtleFill,
                                shape: const CircleBorder(),
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: _handleBack,
                                  child: SizedBox(
                                    width: 38,
                                    height: 38,
                                    child: Icon(
                                      Icons.arrow_back_rounded,
                                      size: 20,
                                      color: textColor,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "Notifications",
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppFonts.display(
                                      fontSize: 20.5,
                                      fontWeight: FontWeight.w800,
                                      color: textColor,
                                      letterSpacing: -0.3,
                                    ),
                                  ),
                                  Text(
                                    unreadCount > 0
                                        ? "$unreadCount unread • ${_notifications.length} total"
                                        : (_notifications.isEmpty
                                            ? "Stay up to date with ASCON"
                                            : "You're all caught up"),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppFonts.text(
                                      fontSize: 12,
                                      color: unreadCount > 0
                                          ? accentColor
                                          : subTextColor,
                                      fontWeight: unreadCount > 0
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (unreadCount > 0) ...[
                              Material(
                                color: _freshMint.withValues(
                                    alpha: isDark ? 0.16 : 0.11),
                                borderRadius: BorderRadius.circular(20),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(20),
                                  onTap: _isMarkingAll ? null : _markAllRead,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 11, vertical: 7),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.done_all_rounded,
                                          size: 15,
                                          color: accentColor,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          "Read All",
                                          style: AppFonts.text(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: accentColor,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                            ],
                            if (_notifications.isNotEmpty)
                              Tooltip(
                                message: "Clear All",
                                child: Material(
                                  color: _coralAccent.withValues(
                                      alpha: isDark ? 0.16 : 0.09),
                                  shape: const CircleBorder(),
                                  child: InkWell(
                                    customBorder: const CircleBorder(),
                                    onTap: _isClearing ? null : _clearAll,
                                    child: SizedBox(
                                      width: 36,
                                      height: 36,
                                      child: _isClearing
                                          ? const Padding(
                                              padding: EdgeInsets.all(9),
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: _coralAccent,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.delete_sweep_outlined,
                                              size: 19,
                                              color: _coralAccent,
                                            ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Filter Rail
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _buildFilterPill(
                                label: "All",
                                count: _notifications.length,
                                selected: _activeFilter == _NotifFilter.all,
                                isDark: isDark,
                                cardColor: cardColor,
                                subtleFill: subtleFill,
                                borderColor: borderColor,
                                textColor: textColor,
                                subTextColor: subTextColor,
                                onTap: () => _selectFilter(_NotifFilter.all),
                              ),
                              const SizedBox(width: 8),
                              _buildFilterPill(
                                label: "Unread",
                                count: unreadCount,
                                selected: _activeFilter == _NotifFilter.unread,
                                isDark: isDark,
                                cardColor: cardColor,
                                subtleFill: subtleFill,
                                borderColor: borderColor,
                                textColor: textColor,
                                subTextColor: subTextColor,
                                onTap: () => _selectFilter(_NotifFilter.unread),
                              ),
                              const SizedBox(width: 8),
                              _buildFilterPill(
                                label: "Community",
                                count: communityCount,
                                selected:
                                    _activeFilter == _NotifFilter.community,
                                isDark: isDark,
                                cardColor: cardColor,
                                subtleFill: subtleFill,
                                borderColor: borderColor,
                                textColor: textColor,
                                subTextColor: subTextColor,
                                onTap: () =>
                                    _selectFilter(_NotifFilter.community),
                              ),
                              const SizedBox(width: 8),
                              _buildFilterPill(
                                label: "Events & Briefs",
                                count: eventsCount,
                                selected: _activeFilter == _NotifFilter.events,
                                isDark: isDark,
                                cardColor: cardColor,
                                subtleFill: subtleFill,
                                borderColor: borderColor,
                                textColor: textColor,
                                subTextColor: subTextColor,
                                onTap: () => _selectFilter(_NotifFilter.events),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
              ),
            ),

            // 2. FULL-WIDTH TIMELINE BODY (+ DESKTOP ACTIVITY RAIL)
            Expanded(
              child: _isLoading
                  ? Center(
                      child: CircularProgressIndicator(color: accentColor),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final bool isWide = constraints.maxWidth >= 900;

                        final Widget feedColumn = RefreshIndicator(
                          onRefresh: _fetchNotifications,
                          color: accentColor,
                          backgroundColor: cardColor,
                          child: visibleItems.isEmpty
                              ? _buildEmptyState(
                                  isDark: isDark,
                                  textColor: textColor,
                                  subTextColor: subTextColor,
                                  accentColor: accentColor,
                                )
                              : ListView.builder(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  padding: EdgeInsets.fromLTRB(
                                    isWide ? 24 : 16,
                                    14,
                                    isWide ? 24 : 16,
                                    40,
                                  ),
                                  itemCount: timelineEntries.length,
                                  itemBuilder: (context, index) {
                                    final entry = timelineEntries[index];
                                    if (entry is String) {
                                      return Padding(
                                        padding: EdgeInsets.fromLTRB(
                                            4, index == 0 ? 4 : 14, 4, 8),
                                        child: Text(
                                          entry,
                                          style: AppFonts.text(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.9,
                                            color: subTextColor,
                                          ),
                                        ),
                                      );
                                    }

                                    final item = entry as _NotifMap;
                                    return _buildNotificationCard(
                                      item: item,
                                      fallbackKey: 'notif_$index',
                                      isDark: isDark,
                                      cardColor: cardColor,
                                      textColor: textColor,
                                      subTextColor: subTextColor,
                                      subtleFill: subtleFill,
                                      borderColor: borderColor,
                                      accentColor: accentColor,
                                    );
                                  },
                                ),
                        );

                        if (!isWide) return feedColumn;

                        final double railWidth =
                            (constraints.maxWidth * 0.28).clamp(300.0, 360.0);

                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: feedColumn),
                            Container(
                              width: railWidth,
                              height: double.infinity,
                              decoration: BoxDecoration(
                                color: cardColor.withValues(
                                    alpha: isDark ? 0.45 : 0.65),
                                border: Border(
                                  left: BorderSide(color: borderColor),
                                ),
                              ),
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.all(20),
                                child: _buildDesktopSideRail(
                                  totalCount: _notifications.length,
                                  unreadCount: unreadCount,
                                  communityCount: communityCount,
                                  eventsCount: eventsCount,
                                  isDark: isDark,
                                  cardColor: cardColor,
                                  textColor: textColor,
                                  subTextColor: subTextColor,
                                  subtleFill: subtleFill,
                                  borderColor: borderColor,
                                  accentColor: accentColor,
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

  Widget _buildDesktopSideRail({
    required int totalCount,
    required int unreadCount,
    required int communityCount,
    required int eventsCount,
    required bool isDark,
    required Color cardColor,
    required Color textColor,
    required Color subTextColor,
    required Color subtleFill,
    required Color borderColor,
    required Color accentColor,
  }) {
    Widget statTile({
      required String label,
      required int count,
      required IconData icon,
      required Color color,
      required _NotifFilter targetFilter,
    }) {
      final bool selected = _activeFilter == targetFilter;
      return Expanded(
        child: Material(
          color: selected
              ? color.withValues(alpha: isDark ? 0.22 : 0.12)
              : cardColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: selected ? color : borderColor,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _selectFilter(targetFilter),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 18, color: color),
                  const SizedBox(height: 8),
                  Text(
                    "$count",
                    style: AppFonts.display(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.text(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: subTextColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget quickLink({
      required IconData icon,
      required String title,
      required String subtitle,
      required VoidCallback onTap,
    }) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: subtleFill,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 17, color: accentColor),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppFonts.text(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: textColor,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: AppFonts.text(
                          fontSize: 11.5,
                          color: subTextColor,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded,
                    size: 18, color: subTextColor),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "ACTIVITY OVERVIEW",
          style: AppFonts.text(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.9,
            color: subTextColor,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            statTile(
              label: "All Alerts",
              count: totalCount,
              icon: Icons.notifications_rounded,
              color: accentColor,
              targetFilter: _NotifFilter.all,
            ),
            const SizedBox(width: 10),
            statTile(
              label: "Unread",
              count: unreadCount,
              icon: Icons.mark_email_unread_rounded,
              color: _freshMint,
              targetFilter: _NotifFilter.unread,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            statTile(
              label: "Community",
              count: communityCount,
              icon: Icons.dynamic_feed_rounded,
              color: const Color(0xFF0D9488),
              targetFilter: _NotifFilter.community,
            ),
            const SizedBox(width: 10),
            statTile(
              label: "Events",
              count: eventsCount,
              icon: Icons.event_rounded,
              color: _champagneGold,
              targetFilter: _NotifFilter.events,
            ),
          ],
        ),
        const SizedBox(height: 22),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Quick Jump",
                style: AppFonts.display(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 8),
              quickLink(
                icon: Icons.dynamic_feed_rounded,
                title: "Community Feed",
                subtitle: "Latest alumni updates",
                onTap: () => context.go('/updates'),
              ),
              quickLink(
                icon: Icons.event_available_rounded,
                title: "Events & News",
                subtitle: "Reunions, webinars & RSVPs",
                onTap: () => context.push('/events'),
              ),
              quickLink(
                icon: Icons.chat_bubble_outline_rounded,
                title: "Messages",
                subtitle: "Direct & class chats",
                onTap: () => context.go('/chat'),
              ),
              quickLink(
                icon: Icons.people_alt_outlined,
                title: "Alumni Directory",
                subtitle: "Connect with classmates",
                onTap: () => context.go('/directory'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _fetchNotifications,
            icon: Icon(Icons.refresh_rounded, size: 17, color: accentColor),
            label: Text(
              "Refresh Alerts",
              style: AppFonts.text(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: accentColor,
              ),
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              side: BorderSide(color: accentColor.withValues(alpha: 0.4)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _selectFilter(_NotifFilter filter) {
    if (_activeFilter == filter) return;
    if (!kIsWeb) HapticFeedback.selectionClick();
    setState(() => _activeFilter = filter);
  }

  Widget _buildFilterPill({
    required String label,
    required int count,
    required bool selected,
    required bool isDark,
    required Color cardColor,
    required Color subtleFill,
    required Color borderColor,
    required Color textColor,
    required Color subTextColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? _brandEmerald : cardColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? _brandEmerald : borderColor,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: AppFonts.text(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? Colors.white : textColor,
              ),
            ),
            if (count > 0 && label != "All") ...[
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withValues(alpha: 0.22)
                      : subtleFill,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  "$count",
                  style: AppFonts.text(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: selected ? Colors.white : subTextColor,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildNotificationCard({
    required _NotifMap item,
    required String fallbackKey,
    required bool isDark,
    required Color cardColor,
    required Color textColor,
    required Color subTextColor,
    required Color subtleFill,
    required Color borderColor,
    required Color accentColor,
  }) {
    final String rawId = (item['_id'] ?? '').toString();
    final bool isRead = item['isRead'] == true;
    final bool hasAction =
        item['data'] is Map && (item['data'] as Map).isNotEmpty;
    final String title =
        (item['title'] ?? 'Notification').toString().trim();
    final String message = (item['message'] ?? '').toString().trim();
    final DateTime parsedDate =
        DateTime.tryParse(item['createdAt']?.toString() ?? '')?.toLocal() ??
            DateTime.now();
    final String timeAgo = timeago.format(parsedDate);
    final style = _resolveVisualStyle(item);
    final String? imageUrl = _extractImageUrl(item);

    final Color surfaceColor = isRead
        ? cardColor
        : (isDark ? const Color(0xFF16251F) : const Color(0xFFF0FAF5));

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Dismissible(
          key: Key(rawId.isNotEmpty ? rawId : fallbackKey),
          direction: rawId.isNotEmpty
              ? DismissDirection.endToStart
              : DismissDirection.none,
          background: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 22),
            color: _coralAccent,
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "Remove",
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
                SizedBox(width: 6),
                Icon(Icons.delete_outline_rounded, color: Colors.white),
              ],
            ),
          ),
          onDismissed: (_) => _deleteNotification(rawId),
          child: Material(
            color: surfaceColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(
                color: isRead
                    ? borderColor
                    : _freshMint.withValues(alpha: isDark ? 0.35 : 0.30),
              ),
            ),
            child: InkWell(
              onTap: () => _handleTapNotification(item),
              borderRadius: BorderRadius.circular(18),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Unread Emerald Edge Bar
                    if (!isRead)
                      Container(
                        width: 4,
                        color: _freshMint,
                      ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Leading Avatar or Contextual Icon Badge
                            if (imageUrl != null)
                              Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  RobustAvatar(
                                    imageUrl: imageUrl,
                                    name: title,
                                    radius: 23,
                                    isDark: isDark,
                                  ),
                                  Positioned(
                                    right: -2,
                                    bottom: -2,
                                    child: Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: style.color,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: surfaceColor,
                                          width: 2,
                                        ),
                                      ),
                                      child: Icon(
                                        style.icon,
                                        size: 11,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            else
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: style.color.withValues(
                                      alpha: isDark ? 0.20 : 0.12),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Icon(
                                  style.icon,
                                  size: 21,
                                  color: isDark && style.color == _brandEmerald
                                      ? const Color(0xFF34D399)
                                      : style.color,
                                ),
                              ),
                            const SizedBox(width: 13),

                            // Text & Metadata Column
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 7.5, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: style.color.withValues(
                                              alpha: isDark ? 0.18 : 0.10),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          style.label.toUpperCase(),
                                          style: AppFonts.text(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.6,
                                            color: isDark &&
                                                    style.color == _brandEmerald
                                                ? const Color(0xFF34D399)
                                                : style.color,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        timeAgo,
                                        style: AppFonts.text(
                                          fontSize: 11,
                                          color: subTextColor,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      const Spacer(),
                                      if (!isRead)
                                        Container(
                                          width: 8.5,
                                          height: 8.5,
                                          decoration: BoxDecoration(
                                            color: _freshMint,
                                            shape: BoxShape.circle,
                                            boxShadow: [
                                              BoxShadow(
                                                color: _freshMint.withValues(
                                                    alpha: 0.45),
                                                blurRadius: 6,
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppFonts.display(
                                      fontSize: 14.5,
                                      fontWeight: isRead
                                          ? FontWeight.w700
                                          : FontWeight.w800,
                                      color: textColor,
                                      height: 1.25,
                                    ),
                                  ),
                                  if (message.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      message,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppFonts.body(
                                        fontSize: 13,
                                        height: 1.45,
                                        color: isRead
                                            ? subTextColor
                                            : (isDark
                                                ? const Color(0xFFE2E8F0)
                                                : const Color(0xFF334155)),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),

                            if (hasAction) ...[
                              const SizedBox(width: 6),
                              Align(
                                alignment: Alignment.center,
                                child: Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: subTextColor.withValues(alpha: 0.7),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState({
    required bool isDark,
    required Color textColor,
    required Color subTextColor,
    required Color accentColor,
  }) {
    final bool isFiltered = _activeFilter != _NotifFilter.all;
    final IconData icon = _fetchError != null
        ? Icons.cloud_off_rounded
        : (_activeFilter == _NotifFilter.unread
            ? Icons.mark_chat_read_outlined
            : Icons.notifications_none_rounded);
    final String heading = _fetchError != null
        ? "Couldn't load alerts"
        : (_activeFilter == _NotifFilter.unread
            ? "All caught up!"
            : (isFiltered
                ? "No notifications in this category"
                : "No notifications yet"));
    final String body = _fetchError ??
        (_activeFilter == _NotifFilter.unread
            ? "You have no unread notifications right now."
            : "Announcements, event updates, and alumni activity will appear here.");

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 110),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: isDark ? 0.16 : 0.10),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 38, color: accentColor),
                ),
                const SizedBox(height: 16),
                Text(
                  heading,
                  textAlign: TextAlign.center,
                  style: AppFonts.display(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  body,
                  textAlign: TextAlign.center,
                  style: AppFonts.body(
                    fontSize: 13.5,
                    color: subTextColor,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 18),
                if (_fetchError != null)
                  FilledButton.icon(
                    onPressed: () {
                      setState(() => _isLoading = true);
                      _fetchNotifications();
                    },
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    label: const Text("Try Again"),
                    style: FilledButton.styleFrom(
                      backgroundColor: _brandEmerald,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  )
                else if (isFiltered)
                  OutlinedButton(
                    onPressed: () =>
                        setState(() => _activeFilter = _NotifFilter.all),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: accentColor),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    child: Text(
                      "Show All Notifications",
                      style: AppFonts.text(
                        fontWeight: FontWeight.w800,
                        color: accentColor,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}