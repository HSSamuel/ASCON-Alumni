import 'dart:async';
import 'package:flutter/material.dart';
import 'package:ascon_mobile/config/theme.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'; 

import '../../viewmodels/profile_view_model.dart'; 
import '../../services/api_client.dart';
import 'package:go_router/go_router.dart';
import '../../services/socket_service.dart';
import '../../utils/call_utils.dart';
import '../../screens/call_log_detail_screen.dart';

class CallLogsTab extends ConsumerStatefulWidget {
  const CallLogsTab({super.key});

  @override
  ConsumerState<CallLogsTab> createState() => _CallLogsTabState();
}

class _CallLogsTabState extends ConsumerState<CallLogsTab>
    with AutomaticKeepAliveClientMixin {
  final ApiClient _api = ApiClient();
  final SocketService _socketService = SocketService();

  bool _isLoading = true;
  String? _fetchError;
  List<dynamic> _logs = [];
  StreamSubscription? _callEventsSub;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _fetchLogs();
    _setupSocketListeners();
  }

  @override
  void dispose() {
    _callEventsSub?.cancel();
    super.dispose();
  }

  void _setupSocketListeners() {
    _callEventsSub = _socketService.callEvents.listen((event) {
      if (!mounted) return;

      if (event['type'] == 'call_log_generated') {
        final newLog = event['data']?['log'];
        if (newLog != null) {
          setState(() {
            _logs.removeWhere((l) => l['_id'] == newLog['_id']);
            _logs.insert(0, newLog);
            _isLoading = false;
          });
          return;
        }
      }

      if (event['type'] == 'ended' ||
          event['type'] == 'call_ended_remote' ||
          event['type'] == 'call_failed') {
        Future.delayed(const Duration(seconds: 1), _fetchLogs);
      }
    });
  }

  Future<void> _fetchLogs() async {
    if (!mounted) return;
    setState(() {
      _fetchError = null;
      if (_logs.isEmpty) _isLoading = true;
    });

    try {
      final res = await _api.get('/api/calls');

      if (res['success'] == true) {
        final serverResponse = res['data'];

        if (serverResponse is Map && serverResponse['data'] is List) {
          if (mounted) {
            setState(() {
              _logs = List<dynamic>.from(serverResponse['data'] as List);
              _isLoading = false;
              _fetchError = null;
            });
          }
        } else if (serverResponse is List) {
          if (mounted) {
            setState(() {
              _logs = List<dynamic>.from(serverResponse);
              _isLoading = false;
              _fetchError = null;
            });
          }
        } else if (mounted) {
          setState(() => _isLoading = false);
        }
      } else if (mounted) {
        setState(() {
          _isLoading = false;
          if (_logs.isEmpty) _fetchError = "Could not load call history.";
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          if (_logs.isEmpty) {
            _fetchError = "Could not load call history. Pull down to retry.";
          }
        });
      }
    }
  }

  Future<void> _deleteLogs(List<dynamic> targetLogs) async {
    final ids = targetLogs
        .map((l) => l['_id']?.toString())
        .whereType<String>()
        .toSet();
    if (ids.isEmpty) return;

    setState(() {
      _logs.removeWhere((l) => ids.contains(l['_id']?.toString()));
    });

    try {
      await Future.wait(ids.map((id) => _api.delete('/api/calls/$id')));
    } catch (e) {
      _fetchLogs();
    }
  }

  List<Map<String, dynamic>> _groupConsecutiveLogs(List<dynamic> logs) {
    if (logs.isEmpty) return [];

    List<Map<String, dynamic>> grouped = [];
    List<dynamic> currentGroup = [logs[0]];

    for (int i = 1; i < logs.length; i++) {
      final current = logs[i];
      final previous = logs[i - 1];

      final currentRemote = current['remoteId'];
      final previousRemote = previous['remoteId'];

      if (currentRemote != null && currentRemote == previousRemote) {
        currentGroup.add(current);
      } else {
        grouped.add({
          'primary': currentGroup.first, 
          'count': currentGroup.length,
          'logs': List.from(currentGroup),
        });
        currentGroup = [current];
      }
    }
    
    grouped.add({
      'primary': currentGroup.first,
      'count': currentGroup.length,
      'logs': List.from(currentGroup),
    });

    return grouped;
  }

  void _openLogDetails(Map<String, dynamic> log) {
    final userLogs = _logs.where((l) => l['remoteId'] == log['remoteId']).toList();
    final strictLogs = userLogs.map((e) => Map<String, dynamic>.from(e)).toList();

    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => CallLogDetailScreen(
          name: log['remoteName']?.toString() ?? "Unknown",
          avatar: log['remotePic']?.toString(),
          callerId: log['remoteId']?.toString(),
          logs: strictLogs,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_logs.isEmpty) {
      return RefreshIndicator(
        onRefresh: _fetchLogs,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 180),
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    _fetchError != null
                        ? Icons.cloud_off_outlined
                        : Icons.history,
                    size: 48,
                    color: Colors.grey[300],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _fetchError ?? "No call history",
                    textAlign: TextAlign.center,
                    style: AppFonts.text(color: Colors.grey),
                  ),
                  if (_fetchError != null) ...[
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _fetchLogs,
                      child: const Text("Retry"),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    }

    final groupedLogs = _groupConsecutiveLogs(_logs);

    return RefreshIndicator(
      onRefresh: _fetchLogs,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 80),
        itemCount: groupedLogs.length,
        separatorBuilder: (c, i) => Divider(
            height: 1, indent: 70, color: Colors.grey.withValues(alpha: 0.1)),
        itemBuilder: (context, index) {
          final group = groupedLogs[index];
          final rawLog = group['primary'];
          final log = rawLog is Map
              ? Map<String, dynamic>.from(rawLog)
              : <String, dynamic>{};
          final int count = group['count'] is int ? group['count'] as int : 1;

          final String type = log['type']?.toString() ?? 'dialed';
          final String callType = log['callType']?.toString() ?? 'voice';
          final String dismissKey =
              (log['_id'] ?? 'call_group_$index').toString();

          return Dismissible(
            key: Key(dismissKey),
            direction: DismissDirection.endToStart,
            background: Container(
              color: Colors.red,
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 20),
              child: const Icon(Icons.delete, color: Colors.white),
            ),
            confirmDismiss: (_) => showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text(count > 1
                    ? "Delete $count Call Logs?"
                    : "Delete Call Log?"),
                content: Text(count > 1
                    ? "Remove these $count consecutive calls from your history?"
                    : "Remove this call from your history?"),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text("Cancel"),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text("Delete",
                        style: TextStyle(
                            color: Colors.red, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
            onDismissed: (_) => _deleteLogs(group['logs'] as List<dynamic>),
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              onTap: () => _openLogDetails(log),
              onLongPress: () {
                showDialog(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(count > 1
                        ? "Delete $count Call Logs"
                        : "Delete Call Log"),
                    content: Text(count > 1
                        ? "Are you sure you want to remove these $count consecutive calls from your history?"
                        : "Are you sure you want to remove this call from your history?"),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text("Cancel"),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _deleteLogs(group['logs'] as List<dynamic>);
                        },
                        child: const Text("Delete",
                            style: TextStyle(
                                color: Colors.red,
                                fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                );
              },
              leading: _buildAvatar(log['remotePic'], log['remoteName']),
              title: Row(
                children: [
                  Flexible(
                    child: Text(
                      log['remoteName'] ?? "Unknown",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.text(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: type == 'missed' ? Colors.red : Theme.of(context).textTheme.bodyLarge?.color
                      ),
                    ),
                  ),
                  if (count > 1) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        "($count)",
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey.shade800),
                      ),
                    ),
                  ],
                ],
              ),
              subtitle: Row(
                children: [
                  Icon(_getIcon(type, callType), color: _getIconColor(type), size: 14),
                  const SizedBox(width: 6),
                  Text(
                    _formatDate(log['createdAt']), 
                    style: const TextStyle(fontSize: 12, color: Colors.grey)
                  ),
                  if (type != 'missed' &&
                      log['status'] != 'declined' &&
                      log['duration'] is num &&
                      (log['duration'] as num) > 0)
                    Text(
                      " • ${_formatDuration(log['duration'])}",
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                ],
              ),
              trailing: IconButton(
                icon: Icon(callType == 'video' ? Icons.videocam : Icons.call,
                    color: Colors.green),
                onPressed: () {
                  final remoteId = log['remoteId']?.toString();
                  if (remoteId == null || remoteId.isEmpty) return;

                  final userProfile = ref.read(profileProvider).userProfile;
                  final currentUserName =
                      userProfile?['fullName'] ?? "Alumni User";
                  final currentUserAvatar = userProfile?['profilePicture'];

                  context.push('/call', extra: {
                    'isGroupCall': false,
                    'isVideoCall': callType == 'video',
                    'remoteName': log['remoteName'] ?? "Unknown",
                    'remoteId': remoteId,
                    'remoteAvatar': log['remotePic'],
                    'channelName': generateCallChannelName(),
                    'isIncoming': false,
                    'currentUserName': currentUserName,
                    'currentUserAvatar': currentUserAvatar,
                  });
                },
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildAvatar(String? url, String? name) {
    if (url == null || url.trim().isEmpty) {
      return _buildFallbackAvatar(name);
    }

    final cleanUrl = url.toLowerCase().trim();
    if (cleanUrl.contains('default-user')) {
      return _buildFallbackAvatar(name);
    }

    if (cleanUrl.startsWith('http')) {
      return CachedNetworkImage(
        imageUrl: url,
        imageBuilder: (context, imageProvider) => CircleAvatar(
          radius: 24,
          backgroundImage: imageProvider,
          backgroundColor: Colors.grey[200],
        ),
        placeholder: (context, url) => CircleAvatar(
          radius: 24,
          backgroundColor: Colors.grey[200],
          child: const Icon(Icons.person, color: Colors.grey),
        ),
        errorWidget: (context, url, error) => _buildFallbackAvatar(name),
      );
    }
    
    return _buildFallbackAvatar(name);
  }

  Widget _buildFallbackAvatar(String? name) {
    final trimmed = (name ?? '').trim();
    final initial = trimmed.isNotEmpty ? trimmed[0].toUpperCase() : '?';
    return CircleAvatar(
      radius: 24,
      backgroundColor: Colors.grey[200],
      child: Text(
        initial,
        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey[600]),
      ),
    );
  }

  IconData _getIcon(String type, String callType) {
    if (callType == 'video') {
      switch (type) {
        case 'missed': return Icons.missed_video_call;
        case 'dialed': return Icons.videocam_outlined;
        case 'received': return Icons.videocam;
        default: return Icons.videocam;
      }
    } else {
      switch (type) {
        case 'missed': return Icons.call_missed;
        case 'dialed': return Icons.call_made;
        case 'received': return Icons.call_received;
        default: return Icons.call;
      }
    }
  }

  Color _getIconColor(String type) {
    switch (type) {
      case 'missed': return Colors.red;
      case 'dialed': return Colors.blue;
      case 'received': return Colors.green;
      default: return Colors.grey;
    }
  }

  String _formatDate(String? iso) {
    if (iso == null) return "";
    try {
      final date = DateTime.parse(iso).toLocal();
      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day);
      final dateStart = DateTime(date.year, date.month, date.day);
      final dayDiff = todayStart.difference(dateStart).inDays;

      if (dayDiff == 0) {
        return DateFormat('h:mm a').format(date);
      } else if (dayDiff == 1) {
        return "Yesterday";
      }
      return DateFormat('MMM d').format(date);
    } catch (e) {
      return "";
    }
  }

  String _formatDuration(dynamic duration) {
    int seconds = 0;
    if (duration is int) seconds = duration;
    if (duration is double) seconds = duration.toInt();

    final d = Duration(seconds: seconds);
    if (d.inMinutes > 0) {
      return "${d.inMinutes}m ${d.inSeconds % 60}s";
    }
    return "${d.inSeconds}s";
  }
}