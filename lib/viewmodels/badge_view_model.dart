import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';
import '../services/api_client.dart';
import '../services/call_history_service.dart';
import '../services/data_service.dart';
import '../services/socket_service.dart';
import '../services/auth_service.dart';

class BadgeState {
  final bool hasUnreadMessages;
  final int unreadMessageCount;
  final int missedCallsCount;
  final int unreadNotificationsCount;

  BadgeState({
    this.hasUnreadMessages = false,
    this.unreadMessageCount = 0,
    this.missedCallsCount = 0,
    this.unreadNotificationsCount = 0,
  });

  BadgeState copyWith({
    bool? hasUnreadMessages,
    int? unreadMessageCount,
    int? missedCallsCount,
    int? unreadNotificationsCount,
  }) {
    return BadgeState(
      hasUnreadMessages: hasUnreadMessages ?? this.hasUnreadMessages,
      unreadMessageCount: unreadMessageCount ?? this.unreadMessageCount,
      missedCallsCount: missedCallsCount ?? this.missedCallsCount,
      unreadNotificationsCount:
          unreadNotificationsCount ?? this.unreadNotificationsCount,
    );
  }
}

class BadgeViewModel extends StateNotifier<BadgeState> {
  final ApiClient _api = ApiClient();
  final CallHistoryService _callService = CallHistoryService();
  final DataService _dataService = DataService();
  String? _currentUserId;
  String? _activeConversationId;
  StreamSubscription? _callEventsSub;
  StreamSubscription? _socketReadySub;
  Timer? _badgeRefreshDebounce;
  int _missedCallsClearedEpoch = 0;

  BadgeViewModel() : super(BadgeState()) {
    _init();
  }

  Future<void> _init() async {
    _currentUserId = await AuthService().currentUserId;
    if (!mounted) return;
    _listenToSockets();
    if (_currentUserId == null || _currentUserId!.isEmpty) return;
    await refreshBadges();
  }

  @override
  void dispose() {
    _badgeRefreshDebounce?.cancel();
    _callEventsSub?.cancel();
    _socketReadySub?.cancel();
    final socket = SocketService().socket;
    if (socket != null) {
      socket.off('new_message', _onNewMessage);
      socket.off('messages_read', _onMessageBadgeRefreshEvent);
      socket.off('messages_read_update', _onMessageBadgeRefreshEvent);
      socket.off('messages_deleted_bulk', _onMessageBadgeRefreshEvent);
      socket.off('connect', _onRefreshEvent);
    }
    super.dispose();
  }

  Future<void> refreshMessageBadge() async {
    try {
      _currentUserId ??= await AuthService().currentUserId;
      final msgResult = await _api.get('/api/chat/unread-status');
      bool hasUnread = false;
      int unreadCount = 0;

      if (msgResult['success'] == true) {
        hasUnread =
            msgResult['data']?['hasUnread'].toString().toLowerCase() == 'true';
        if (msgResult['data']?['unreadCount'] != null) {
          unreadCount =
              int.tryParse(msgResult['data']!['unreadCount'].toString()) ?? 0;
        } else if (hasUnread) {
          unreadCount = 1;
        }
      }

      if (mounted) {
        state = state.copyWith(
          hasUnreadMessages: hasUnread,
          unreadMessageCount: unreadCount,
        );
      }
    } catch (e) {
      debugPrint("Message badge refresh error: $e");
    }
  }

  void setActiveConversation(String? conversationId) {
    _activeConversationId = conversationId;
  }

  Future<void> refreshNotificationBadge() async {
    try {
      final unreadNotifs = await _dataService.fetchUnreadNotificationCount();
      if (mounted) {
        state = state.copyWith(unreadNotificationsCount: unreadNotifs);
      }
    } catch (e) {
      debugPrint("Notification badge refresh error: $e");
    }
  }

  Future<void> refreshBadges() async {
    try {
      _currentUserId ??= await AuthService().currentUserId;
      if (_currentUserId == null || _currentUserId!.isEmpty) return;
      _attachSocketHandlers();

      final int startMissedEpoch = _missedCallsClearedEpoch;
      int missedCalls = state.missedCallsCount;
      await Future.wait([
        refreshMessageBadge(),
        refreshNotificationBadge(),
        _callService
            .getUnreadMissedCallsCount()
            .then((count) => missedCalls = count),
      ]);

      if (mounted && startMissedEpoch == _missedCallsClearedEpoch) {
        state = state.copyWith(missedCallsCount: missedCalls);
      }
    } catch (e) {
      debugPrint("Badge refresh error: $e");
    }
  }

  void _onNewMessage(dynamic data) {
    if (!mounted) return;
    if (data != null) {
      final incomingConvId = data['conversationId']?.toString();
      if (_activeConversationId != null &&
          incomingConvId == _activeConversationId) {
        return;
      }
      if (data['message'] != null) {
        final senderId = data['message']['sender'] is Map
            ? data['message']['sender']['_id']?.toString()
            : data['message']['sender']?.toString();
        if (senderId != null && senderId == _currentUserId) return;
      }
    }

    state = state.copyWith(
      hasUnreadMessages: true,
      unreadMessageCount: state.unreadMessageCount + 1,
    );
  }

  void _onMessageBadgeRefreshEvent(dynamic _) {
    if (!mounted) return;
    _badgeRefreshDebounce?.cancel();
    _badgeRefreshDebounce = Timer(const Duration(milliseconds: 120), () {
      if (mounted) refreshMessageBadge();
    });
  }

  void _onRefreshEvent(dynamic _) {
    if (mounted) refreshBadges();
  }

  void _attachSocketHandlers() {
    final socket = SocketService().socket;
    if (socket == null) return;

    socket.off('new_message', _onNewMessage);
    socket.off('messages_read', _onMessageBadgeRefreshEvent);
    socket.off('messages_read_update', _onMessageBadgeRefreshEvent);
    socket.off('messages_deleted_bulk', _onMessageBadgeRefreshEvent);
    socket.off('connect', _onRefreshEvent);

    socket.on('new_message', _onNewMessage);
    socket.on('messages_read', _onMessageBadgeRefreshEvent);
    socket.on('messages_read_update', _onMessageBadgeRefreshEvent);
    socket.on('messages_deleted_bulk', _onMessageBadgeRefreshEvent);
    socket.on('connect', _onRefreshEvent);
  }

  void _listenToSockets() {
    _attachSocketHandlers();

    _socketReadySub?.cancel();
    _socketReadySub = SocketService().onSocketReady.listen((_) {
      if (mounted) _attachSocketHandlers();
    });

    _callEventsSub?.cancel();
    _callEventsSub = SocketService().callEvents.listen((event) {
      if (!mounted) return;
      if (event['type'] == 'call_log_generated') {
        final log = event['data']?['log'];
        if (log is Map && log['type'] == 'missed') {
          state = state.copyWith(
            missedCallsCount: state.missedCallsCount + 1,
          );
        }
      }
    });
  }

  void clearMessageBadge() {
    // Re-sync unread message count from server without over-fetching call logs
    Future.delayed(const Duration(milliseconds: 400), () {
      if (mounted) refreshMessageBadge();
    });
  }

  void clearMissedCallsBadge() {
    _missedCallsClearedEpoch++;
    _callService.markMissedCallsAsViewed();
    if (mounted) {
      state = state.copyWith(missedCallsCount: 0);
    }
  }
}

final badgeProvider = StateNotifierProvider<BadgeViewModel, BadgeState>((ref) {
  return BadgeViewModel();
});