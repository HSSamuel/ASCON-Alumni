import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ascon_mobile/config/theme.dart';
import 'package:timeago/timeago.dart' as timeago;
import '../services/api_client.dart';
import '../services/notification_service.dart';
import '../viewmodels/badge_view_model.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  final ApiClient _api = ApiClient();
  List<dynamic> _notifications = [];
  bool _isLoading = true;
  String? _fetchError;

  @override
  void initState() {
    super.initState();
    _fetchNotifications();
  }

  Future<void> _fetchNotifications() async {
    if (mounted) setState(() => _fetchError = null);
    try {
      final res = await _api.get('/api/notifications/my-notifications');
      if (mounted) {
        final body = res['data'];
        List<dynamic> items = [];
        if (body is Map && body['data'] is List) {
          items = List<dynamic>.from(body['data']);
        } else if (body is List) {
          items = List<dynamic>.from(body);
        }
        setState(() {
          _notifications = items;
          _isLoading = false;
          _fetchError = null;
        });
      }
    } catch (e) {
      if (mounted) {
        final bool hadItems = _notifications.isNotEmpty;
        setState(() {
          _isLoading = false;
          _fetchError = hadItems
              ? null
              : "Could not load notifications. Pull down to retry.";
        });
        if (hadItems) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Failed to refresh notifications.")),
          );
        }
      }
    }
  }

  Future<void> _deleteNotification(String id) async {
    if (id.isEmpty) return;
    final idx = _notifications
        .indexWhere((n) => n is Map && n['_id']?.toString() == id);
    if (idx == -1) return;
    final removed = _notifications[idx];

    setState(() {
      _notifications.removeAt(idx);
    });

    try {
      await _api.delete('/api/notifications/$id');
      ref.read(badgeProvider.notifier).refreshNotificationBadge();
    } catch (e) {
      if (mounted) {
        setState(() {
          final safeIndex = idx.clamp(0, _notifications.length);
          _notifications.insert(safeIndex, removed);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Failed to delete notification")),
        );
      }
    }
  }

  Future<void> _markAllRead() async {
    final previous =
        _notifications.map((n) => n is Map ? Map<String, dynamic>.from(n) : n).toList();
    setState(() {
      _notifications = _notifications.map((n) {
        if (n is Map) {
          return {...Map<String, dynamic>.from(n), 'isRead': true};
        }
        return n;
      }).toList();
    });
    try {
      await _api.put('/api/notifications/read-all', {});
      ref.read(badgeProvider.notifier).refreshNotificationBadge();
    } catch (_) {
      if (mounted) {
        setState(() => _notifications = previous);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Failed to mark all as read")),
        );
      }
    }
  }

  Future<void> _clearAll() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Clear All?"),
        content:
            const Text("This will permanently remove all your notifications."),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text("Cancel")),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Clear", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      setState(() => _isLoading = true);
      try {
        await _api.delete('/api/notifications/clear/all');
        if (mounted) {
          setState(() {
            _notifications.clear();
            _isLoading = false;
          });
          ref.read(badgeProvider.notifier).refreshBadges();
        }
      } catch (e) {
        if (mounted) {
          setState(() => _isLoading = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Failed to clear notifications")),
          );
        }
      }
    }
  }

  Future<void> _handleTapNotification(Map<String, dynamic> item) async {
    final id = item['_id']?.toString();
    final badgeNotifier = ref.read(badgeProvider.notifier);

    if (id != null && id.isNotEmpty) {
      final currentIdx = _notifications
          .indexWhere((n) => n is Map && n['_id']?.toString() == id);
      if (currentIdx != -1 && _notifications[currentIdx]['isRead'] != true) {
        setState(() {
          _notifications[currentIdx]['isRead'] = true;
        });
        _api.put('/api/notifications/$id/read', {}).then((_) {
          badgeNotifier.refreshNotificationBadge();
        }).catchError((_) {
          if (mounted) {
            final rollbackIdx = _notifications
                .indexWhere((n) => n is Map && n['_id']?.toString() == id);
            if (rollbackIdx != -1) {
              setState(() => _notifications[rollbackIdx]['isRead'] = false);
            }
          }
        });
      }
    }

    if (item['data'] is Map && (item['data'] as Map).isNotEmpty) {
      final navData = Map<String, dynamic>.from(item['data']);
      if (item['senderId'] != null && navData['senderId'] == null) {
        navData['senderId'] = item['senderId'];
      }
      NotificationService().handleNavigation(navData);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = Theme.of(context).textTheme.bodyLarge?.color;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text("Notifications", style: AppFonts.text(fontWeight: FontWeight.bold)),
        backgroundColor: Theme.of(context).cardColor,
        foregroundColor: textColor,
        elevation: 0.5,
        actions: [
          if (_notifications.any((n) => n is Map && n['isRead'] != true))
            TextButton(
              onPressed: _markAllRead,
              child: const Text("Read All"),
            ),
          if (_notifications.isNotEmpty)
            TextButton(
              onPressed: _clearAll,
              child: const Text("Clear All", style: TextStyle(color: Colors.red)),
            )
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _fetchNotifications,
              child: _notifications.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 180),
                        Center(
                          child: Column(
                            children: [
                              Icon(
                                _fetchError != null
                                    ? Icons.cloud_off_outlined
                                    : Icons.notifications_off_outlined,
                                size: 64,
                                color: Colors.grey[300],
                              ),
                              const SizedBox(height: 16),
                              Text(
                                _fetchError ?? "No notifications yet",
                                textAlign: TextAlign.center,
                                style: AppFonts.text(color: Colors.grey),
                              ),
                              if (_fetchError != null) ...[
                                const SizedBox(height: 8),
                                TextButton(
                                  onPressed: () {
                                    setState(() => _isLoading = true);
                                    _fetchNotifications();
                                  },
                                  child: const Text("Retry"),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    )
                  : SafeArea(
                      top: false,
                      child: ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(12),
                        itemCount: _notifications.length,
                        separatorBuilder: (c, i) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final item = _notifications[index] is Map
                              ? Map<String, dynamic>.from(
                                  _notifications[index] as Map)
                              : <String, dynamic>{};
                          final String rawId = (item['_id'] ?? '').toString();
                          final String notifKey =
                              rawId.isNotEmpty ? rawId : 'notif_$index';
                          final bool isRead = item['isRead'] == true;
                          final date = DateTime.tryParse(
                                      item['createdAt']?.toString() ?? '')
                                  ?.toLocal() ??
                              DateTime.now();

                          return Dismissible(
                            key: Key(notifKey),
                            direction: rawId.isNotEmpty
                                ? DismissDirection.endToStart
                                : DismissDirection.none,
                            background: Container(
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 20),
                              decoration: BoxDecoration(
                                color: Colors.red,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child:
                                  const Icon(Icons.delete, color: Colors.white),
                            ),
                            onDismissed: (direction) =>
                                _deleteNotification(rawId),
                            child: InkWell(
                              onTap: () => _handleTapNotification(item),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: isRead 
                                  ? (isDark ? Colors.grey[900] : Colors.white) 
                                  : (isDark ? Colors.grey[800] : Colors.blue.withValues(alpha: 0.05)),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isRead ? Colors.transparent : Colors.blue.withValues(alpha: 0.2),
                              ),
                              boxShadow: isRead ? [] : [
                                BoxShadow(color: Colors.blue.withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, 2))
                              ]
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: isRead ? Colors.grey.withValues(alpha: 0.1) : Colors.blue.withValues(alpha: 0.1),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.notifications, 
                                    size: 20, 
                                    color: isRead ? Colors.grey : Colors.blue
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item['title']?.toString() ??
                                            "Notification",
                                        style: AppFonts.text(
                                          fontWeight: isRead
                                              ? FontWeight.normal
                                              : FontWeight.bold,
                                          fontSize: 15,
                                          color: textColor,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        item['message']?.toString() ?? "",
                                        style: AppFonts.text(
                                          color: isDark
                                              ? Colors.grey[400]
                                              : Colors.grey[700],
                                          fontSize: 13,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        timeago.format(date),
                                        style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                                      ),
                                    ],
                                  ),
                                ),
                                if (!isRead)
                                  Container(
                                    margin: const EdgeInsets.only(top: 8, left: 8),
                                    width: 8,
                                    height: 8,
                                    decoration: const BoxDecoration(
                                      color: Colors.blue,
                                      shape: BoxShape.circle,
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
                ),
    );
  }
}