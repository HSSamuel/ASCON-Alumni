import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:hive/hive.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/socket_service.dart';

class ChatState {
  final List<dynamic> conversations;
  final List<dynamic> filteredConversations;
  final List<dynamic> onlineUsers; 
  final bool isLoading;
  final String myId;
  final Map<String, bool> typingStatus;

  const ChatState({
    this.conversations = const [],
    this.filteredConversations = const [],
    this.onlineUsers = const [], 
    this.isLoading = true,
    this.myId = "",
    this.typingStatus = const {},
  });

  ChatState copyWith({
    List<dynamic>? conversations,
    List<dynamic>? filteredConversations,
    List<dynamic>? onlineUsers,
    bool? isLoading,
    String? myId,
    Map<String, bool>? typingStatus,
  }) {
    return ChatState(
      conversations: conversations ?? this.conversations,
      filteredConversations: filteredConversations ?? this.filteredConversations,
      onlineUsers: onlineUsers ?? this.onlineUsers,
      isLoading: isLoading ?? this.isLoading,
      myId: myId ?? this.myId,
      typingStatus: typingStatus ?? this.typingStatus,
    );
  }
}

class ChatNotifier extends StateNotifier<ChatState> {
  final ApiClient _api = ApiClient();
  final AuthService _auth = AuthService();
  final SocketService _socket = SocketService();
  
  Box? get _cacheBox =>
      Hive.isBoxOpen('ascon_cache') ? Hive.box('ascon_cache') : null;
  StreamSubscription? _statusSubscription;
  StreamSubscription? _socketReadySub;
  Future<void>? _loadInFlight;
  final Map<String, Timer> _typingTimers = {};
  String _searchQuery = "";

  ChatNotifier() : super(const ChatState()) {
    init();
  }

  Future<void> init() async {
    final id = (await _auth.currentUserId ?? "").trim();
    if (!mounted) return;
    if (id.isNotEmpty) {
      state = state.copyWith(myId: id);
    }
    _setupSocket();
    await loadConversations();
  }

  void clearState() {
    _searchQuery = "";
    for (final timer in _typingTimers.values) {
      timer.cancel();
    }
    _typingTimers.clear();
    if (mounted) {
      state = const ChatState();
    }
  }

  @override
  void dispose() {
    _statusSubscription?.cancel();
    _socketReadySub?.cancel();
    for (final timer in _typingTimers.values) {
      timer.cancel();
    }
    _typingTimers.clear();
    final socket = _socket.socket;
    if (socket != null) {
      socket.off('new_message', _onNewMessage);
      socket.off('messages_read', _onMessagesRead);
      socket.off('messages_read_update', _onMessagesRead);
      socket.off('message_status_update', _onMessageStatusUpdate);
      socket.off('messages_deleted_bulk', _onMessagesDeletedOrEdited);
      socket.off('message_edited', _onMessagesDeletedOrEdited);
      socket.off('typing_start', _onTypingStart);
      socket.off('typing_stop', _onTypingStop);
      socket.off('connect', _onConnect);
      socket.off('reconnect', _onReconnect);
    }
    super.dispose();
  }

  Future<void> _processPendingBackgroundChats() async {
    try {
      final rawPending =
          _cacheBox?.get('pending_background_chats', defaultValue: []);
      final List<dynamic> pendingChats =
          rawPending is List ? List<dynamic>.from(rawPending) : [];
      if (pendingChats.isNotEmpty) {
        for (var fcmData in pendingChats) {
          if (fcmData is Map) {
            final bool isGroupMsg =
                fcmData['isGroup']?.toString().toLowerCase() == 'true';
            final payload = {
              'conversationId': fcmData['conversationId'],
              'isGroup': isGroupMsg,
              if (fcmData['groupId'] != null) 'groupId': fcmData['groupId'],
              if (fcmData['groupName'] != null)
                'groupName': fcmData['groupName'],
              'message': {
                'text': fcmData['body'] ?? "Message",
                'createdAt': DateTime.now().toIso8601String(),
                'status': 'delivered',
                'isRead': false,
                'senderId': fcmData['senderId'],
                'senderName': fcmData['senderName'],
                'senderProfilePic':
                    fcmData['profilePicture'] ?? fcmData['senderProfilePic'],
                'isGroup': isGroupMsg,
              }
            };
            _handleIncomingMessage(payload);
          }
        }
        await _cacheBox?.put('pending_background_chats', []);
      }
    } catch (e) {
      debugPrint("Error processing background chats: $e");
    }
  }

  Future<void> loadConversations() async {
    if (_loadInFlight != null) return _loadInFlight!;
    _loadInFlight = _performLoadConversations()
        .whenComplete(() => _loadInFlight = null);
    return _loadInFlight!;
  }

  Future<void> _performLoadConversations() async {
    const String cacheKey = 'chat_list_cache';
    _attachSocketListeners();

    if (state.myId.isEmpty) {
      final resolvedId = (await _auth.currentUserId ?? "").trim();
      if (!mounted) return;
      if (resolvedId.isNotEmpty) {
        state = state.copyWith(myId: resolvedId);
      }
    }

    final String? cachedDataString = _cacheBox?.get(cacheKey);
    if (cachedDataString != null) {
      try {
        final List<dynamic> rawCached = jsonDecode(cachedDataString);
        // Never show stale green online dots from prior sessions before live sync
        final List<dynamic> cachedList = rawCached.map((c) {
          if (c is! Map || c['isGroup'] == true) return c;
          final mapC = Map<String, dynamic>.from(c);
          if (mapC['participants'] is List) {
            mapC['participants'] = (mapC['participants'] as List).map((p) {
              if (p is Map) {
                return {...Map<String, dynamic>.from(p), 'isOnline': false};
              }
              return p;
            }).toList();
          }
          return mapC;
        }).toList();
        _updateStateWithData(cachedList, isFromCache: true);
      } catch (e) {
        debugPrint("Chat Cache read error: $e");
      }
    } else if (state.conversations.isEmpty) {
      state = state.copyWith(isLoading: true);
    }

    final connectivityResult = await (Connectivity().checkConnectivity());
    bool isOffline = connectivityResult.contains(ConnectivityResult.none);

    if (isOffline) {
      if (mounted && state.isLoading) state = state.copyWith(isLoading: false);
      await _processPendingBackgroundChats();
      return;
    }

    bool serverSynced = false;
    try {
      final res = await _api.get('/api/chat');

      if (res['success'] == true) {
        final body = res['data'];
        List<dynamic> data = [];

        if (body is Map && body.containsKey('data')) {
          data = body['data'] is List ? body['data'] : [];
        } else if (body is List) {
          data = body;
        }

        serverSynced = true;
        await _cacheBox?.put(cacheKey, jsonEncode(data));
        // Fresh server data already includes background messages — clear queue to prevent double counting
        await _cacheBox?.put('pending_background_chats', []);
        _updateStateWithData(data, isFromCache: false);
      } else {
        if (mounted && state.isLoading) state = state.copyWith(isLoading: false);
      }
    } catch (e) {
      if (mounted && state.isLoading) state = state.copyWith(isLoading: false);
    }

    if (!serverSynced) {
      await _processPendingBackgroundChats();
    }
  }

  void _updateStateWithData(List<dynamic> data, {required bool isFromCache}) {
    if (!mounted) return;

    final String activeMyId = state.myId;
    final Set<String> seenConvIds = {};
    final Set<String> seenDmPeerIds = {};
    final List<dynamic> deduped = [];

    for (final item in data) {
      if (item is! Map) continue;
      final mapC = Map<String, dynamic>.from(item);
      final String convId = (mapC['_id'] ?? '').toString().trim();
      if (convId.isNotEmpty && !seenConvIds.add(convId)) continue;

      if (mapC['isGroup'] != true && activeMyId.isNotEmpty) {
        final other = _getOtherParticipant(mapC, activeMyId);
        final String otherId = (other['_id'] ?? '').toString().trim();
        if (otherId == activeMyId) continue;
        if (otherId.isNotEmpty && !seenDmPeerIds.add(otherId)) continue;
      }

      deduped.add(mapC);
    }

    final Set<String> seenOnlinePeerIds = {};
    final List<dynamic> online = [];
    if (activeMyId.isNotEmpty) {
      for (final item in deduped) {
        if (online.length >= 10) break;
        if (item is! Map || item['isGroup'] == true) continue;
        final mapC = Map<String, dynamic>.from(item);
        final other = _getOtherParticipant(mapC, activeMyId);
        final String otherId = (other['_id'] ?? '').toString().trim();
        if (other['isOnline'] == true &&
            otherId.isNotEmpty &&
            otherId != activeMyId &&
            seenOnlinePeerIds.add(otherId)) {
          online.add(mapC);
        }
      }
    }

    state = state.copyWith(
      conversations: deduped,
      filteredConversations: _applySearchFilter(deduped),
      onlineUsers: online,
      isLoading: false,
    );
  }

  List<dynamic> _applySearchFilter(List<dynamic> list) {
    if (_searchQuery.trim().isEmpty) return list;
    final q = _searchQuery.trim().toLowerCase();
    return list.where((c) {
      try {
        if (c == null || c is! Map) return false;
        final mapC = Map<String, dynamic>.from(c);
        final other = _getOtherParticipant(mapC, state.myId);
        final name =
            (other['fullName'] ?? other['name'] ?? "").toString().toLowerCase();

        String lastMsgText = "";
        if (mapC['lastMessage'] is Map) {
          lastMsgText = (mapC['lastMessage']['text'] ?? "").toString();
        } else if (mapC['lastMessage'] != null) {
          lastMsgText = mapC['lastMessage'].toString();
        }

        return name.contains(q) || lastMsgText.toLowerCase().contains(q);
      } catch (e) {
        return false;
      }
    }).toList();
  }

  void searchConversations(String query) {
    _searchQuery = query;
    state = state.copyWith(
      filteredConversations: _applySearchFilter(state.conversations),
    );
  }

  Future<void> deleteConversation(String id) async {
    final previousConvs = List<dynamic>.from(state.conversations);
    final newConvs = state.conversations
        .where((c) => c != null && c is Map && c['_id']?.toString() != id)
        .toList();
    _updateStateWithData(newConvs, isFromCache: false);

    try {
      await _api.delete('/api/chat/conversation/$id');
      await _cacheBox?.put('chat_list_cache', jsonEncode(newConvs));
    } catch (e) {
      if (mounted) {
        _updateStateWithData(previousConvs, isFromCache: false);
      }
    }
  }

  Future<bool> isFileDownloaded(String? fileName, {String? messageId}) async {
    if (kIsWeb || fileName == null || fileName.isEmpty) return false;
    try {
      final dir = await getTemporaryDirectory();
      final safeFileName = fileName.replaceAll(RegExp(r'[^\w\s\.-]'), '_');
      final path = messageId != null
          ? "${dir.path}/${messageId}_$safeFileName"
          : "${dir.path}/$safeFileName";
      return await File(path).exists();
    } catch (e) {
      return false;
    }
  }

  void _onConnect(dynamic data) {
    if (mounted) loadConversations();
  }

  void _onReconnect(dynamic data) {
    if (mounted) loadConversations();
  }

  void _onNewMessage(dynamic data) {
    if (mounted) _handleIncomingMessage(data);
  }

  void _onMessagesDeletedOrEdited(dynamic data) {
    if (!mounted) return;
    loadConversations();
  }

  void _onMessagesRead(dynamic data) {
    if (!mounted || data is! Map) return;
    final convId = (data['conversationId'] ?? data['chatId'])?.toString();
    final readerId = data['readerId']?.toString();

    final updated = List<dynamic>.from(state.conversations);
    final index = updated
        .indexWhere((c) => c != null && c is Map && c['_id']?.toString() == convId);

    if (index != -1) {
      var chat = Map<String, dynamic>.from(updated[index]);

      if (readerId == state.myId) {
        chat['unreadCount'] = 0;
      } else {
        chat['lastMessageStatus'] = 'read';
        chat['lastMessageIsRead'] = true;

        if (chat['lastMessage'] is Map) {
          var lastMsg = Map<String, dynamic>.from(chat['lastMessage']);
          lastMsg['isRead'] = true;
          lastMsg['status'] = 'read';
          chat['lastMessage'] = lastMsg;
        }
      }

      updated[index] = chat;
      state = state.copyWith(
        conversations: updated,
        filteredConversations: _applySearchFilter(updated),
      );
      _cacheBox?.put('chat_list_cache', jsonEncode(updated));
    }
  }

  void _onMessageStatusUpdate(dynamic data) {
    if (!mounted || data is! Map) return;
    final convId = data['chatId']?.toString();
    final status = data['status'];

    final updated = List<dynamic>.from(state.conversations);
    final index = updated
        .indexWhere((c) => c != null && c is Map && c['_id']?.toString() == convId);

    if (index != -1) {
      var chat = Map<String, dynamic>.from(updated[index]);

      if (chat['lastMessageStatus'] != 'read' &&
          chat['lastMessageIsRead'] != true) {
        chat['lastMessageStatus'] = status;
      }

      if (chat['lastMessage'] is Map) {
        var lastMsg = Map<String, dynamic>.from(chat['lastMessage']);
        if (lastMsg['status'] != 'read' && lastMsg['isRead'] != true) {
          lastMsg['status'] = status;
          chat['lastMessage'] = lastMsg;
        }
      }

      updated[index] = chat;
      state = state.copyWith(
        conversations: updated,
        filteredConversations: _applySearchFilter(updated),
      );
      _cacheBox?.put('chat_list_cache', jsonEncode(updated));
    }
  }

  void _onTypingStart(dynamic data) {
    if (!mounted || data is! Map) return;
    if (data['senderId']?.toString() == state.myId) return;
    final convId = data['conversationId']?.toString();
    if (convId == null || convId.isEmpty) return;

    final newStatus = Map<String, bool>.from(state.typingStatus);
    newStatus[convId] = true;
    state = state.copyWith(typingStatus: newStatus);

    _typingTimers[convId]?.cancel();
    _typingTimers[convId] = Timer(const Duration(seconds: 5), () {
      _typingTimers.remove(convId);
      if (!mounted) return;
      final cleared = Map<String, bool>.from(state.typingStatus);
      cleared[convId] = false;
      state = state.copyWith(typingStatus: cleared);
    });
  }

  void _onTypingStop(dynamic data) {
    if (!mounted || data is! Map) return;
    final convId = data['conversationId']?.toString();
    if (convId == null || convId.isEmpty) return;

    _typingTimers.remove(convId)?.cancel();
    final newStatus = Map<String, bool>.from(state.typingStatus);
    newStatus[convId] = false;
    state = state.copyWith(typingStatus: newStatus);
  }

  void _attachSocketListeners() {
    final socket = _socket.socket;
    if (socket == null) return;

    socket.off('connect', _onConnect);
    socket.off('reconnect', _onReconnect);
    socket.off('new_message', _onNewMessage);
    socket.off('messages_read', _onMessagesRead);
    socket.off('messages_read_update', _onMessagesRead);
    socket.off('message_status_update', _onMessageStatusUpdate);
    socket.off('messages_deleted_bulk', _onMessagesDeletedOrEdited);
    socket.off('message_edited', _onMessagesDeletedOrEdited);
    socket.off('typing_start', _onTypingStart);
    socket.off('typing_stop', _onTypingStop);

    socket.on('connect', _onConnect);
    socket.on('reconnect', _onReconnect);
    socket.on('new_message', _onNewMessage);
    socket.on('messages_read', _onMessagesRead);
    socket.on('messages_read_update', _onMessagesRead);
    socket.on('message_status_update', _onMessageStatusUpdate);
    socket.on('messages_deleted_bulk', _onMessagesDeletedOrEdited);
    socket.on('message_edited', _onMessagesDeletedOrEdited);
    socket.on('typing_start', _onTypingStart);
    socket.on('typing_stop', _onTypingStop);
  }

  void _setupSocket() {
    _statusSubscription?.cancel();
    _statusSubscription = _socket.userStatusStream.listen((data) {
      if (!mounted) return;
      final targetId = data['userId']?.toString();
      if (targetId == null || targetId == state.myId) return;
      final isOnline = data['isOnline'] == true;
      final dynamic lastSeen = data['lastSeen'];

      bool changed = false;
      final updated = state.conversations.map((c) {
        if (c is! Map || c['isGroup'] == true) return c;
        final participants = c['participants'];
        if (participants is! List) return c;
        bool matched = false;
        final newParticipants = participants.map((p) {
          if (p is Map && p['_id']?.toString() == targetId) {
            if (p['isOnline'] != isOnline ||
                (lastSeen != null && p['lastSeen'] != lastSeen)) {
              matched = true;
              return {
                ...Map<String, dynamic>.from(p),
                'isOnline': isOnline,
                if (lastSeen != null) 'lastSeen': lastSeen,
              };
            }
          }
          return p;
        }).toList();
        if (matched) {
          changed = true;
          return {
            ...Map<String, dynamic>.from(c),
            'participants': newParticipants,
          };
        }
        return c;
      }).toList();

      if (changed) {
        _updateStateWithData(updated, isFromCache: false);
      }
    });

    _socketReadySub?.cancel();
    _socketReadySub = _socket.onSocketReady.listen((_) {
      if (mounted) _attachSocketListeners();
    });

    _attachSocketListeners();
  }

  void _handleIncomingMessage(dynamic data) {
    if (data == null || data['message'] == null) return;
    final convId = data['conversationId']?.toString();
    final msg = data['message'];
    final dynamic rawSender = msg['sender'];
    final String senderId = (rawSender is Map
            ? rawSender['_id']
            : (msg['senderId'] ?? rawSender))
        ?.toString() ??
        '';
    final String senderName = (rawSender is Map
            ? rawSender['fullName']
            : msg['senderName'])
        ?.toString() ??
        "Alumni Member";
    final String senderPic = (rawSender is Map
            ? rawSender['profilePicture']
            : (msg['senderProfilePic'] ?? msg['profilePicture']))
        ?.toString() ??
        "";

    final String preview = (msg['text'] != null && msg['text'].toString().isNotEmpty)
        ? msg['text'].toString()
        : (msg['type'] == 'image'
            ? "Sent an image"
            : msg['type'] == 'audio'
                ? "Sent a voice note"
                : msg['type'] == 'file'
                    ? "Sent a document"
                    : "Media");

    final updated = List<dynamic>.from(state.conversations);
    final index = updated
        .indexWhere((c) => c != null && c is Map && c['_id']?.toString() == convId);

    if (index != -1) {
      var chat = Map<String, dynamic>.from(updated.removeAt(index));
      chat['lastMessage'] = preview;
      chat['lastMessageSender'] = senderId;
      chat['lastMessageAt'] =
          msg['createdAt'] ?? DateTime.now().toIso8601String();
      chat['lastMessageStatus'] = msg['status'] ?? 'sent';
      chat['lastMessageIsRead'] = msg['isRead'] ?? false;

      if (senderId.isNotEmpty && senderId != state.myId) {
        chat['unreadCount'] = (chat['unreadCount'] ?? 0) + 1;
      }

      updated.insert(0, chat);
      state = state.copyWith(
        conversations: updated,
        filteredConversations: _applySearchFilter(updated),
      );
      _cacheBox?.put('chat_list_cache', jsonEncode(updated));
    } else {
      final bool isGroupMsg =
          data['isGroup'] == true || msg['isGroup'] == true;
      final String? groupIdStr =
          (data['groupId'] ?? msg['groupId'])?.toString();
      final String? groupNameStr =
          (data['groupName'] ?? msg['groupName'])?.toString();

      final newConversationShell = {
        '_id': convId,
        'isGroup': isGroupMsg,
        if (isGroupMsg && groupIdStr != null)
          'groupId': {'_id': groupIdStr, 'name': groupNameStr ?? 'Group Chat'},
        if (isGroupMsg) 'groupName': groupNameStr ?? 'Group Chat',
        'participants': isGroupMsg
            ? []
            : [
                {
                  '_id': senderId,
                  'fullName': senderName,
                  'profilePicture': senderPic,
                }
              ],
        'lastMessage': preview,
        'lastMessageSender': senderId,
        'lastMessageAt': msg['createdAt'] ?? DateTime.now().toIso8601String(),
        'lastMessageStatus': msg['status'] ?? 'delivered',
        'lastMessageIsRead': msg['isRead'] ?? false,
        'unreadCount': senderId == state.myId ? 0 : 1,
      };

      updated.insert(0, newConversationShell);
      state = state.copyWith(
        conversations: updated,
        filteredConversations: _applySearchFilter(updated),
      );
      _cacheBox?.put('chat_list_cache', jsonEncode(updated));
      loadConversations();
    }
  }

  Map<String, dynamic> _getOtherParticipant(Map<String, dynamic> conversation, String myId) {
    if (conversation['isGroup'] == true) {
      final group = conversation['groupId'];
      if (group is Map) {
        return {
          '_id': group['_id'] ?? '',
          'fullName': group['name'] ?? "Group",
          'profilePicture': group['icon'],
          'isOnline': false, 
          'isGroup': true
        };
      } else {
         return {'fullName': "Group Chat", 'isGroup': true, 'isOnline': false};
      }
    }

    final participants = conversation['participants'] as List?;
    if (participants == null || participants.isEmpty) {
      return {'fullName': 'Unknown User', 'profilePicture': '', 'isOnline': false};
    }

    final other = participants.firstWhere(
      (p) {
        if (p == null) return false;
        if (p is Map) return (p['_id'] ?? '').toString() != myId;
        return p.toString() != myId;
      },
      orElse: () => null,
    );
    
    if (other == null || other is! Map) {
      return {'fullName': 'Deleted User', 'profilePicture': '', 'isOnline': false};
    }
    
    return Map<String, dynamic>.from(other);
  }
}

final chatProvider = StateNotifierProvider<ChatNotifier, ChatState>((ref) {
  return ChatNotifier();
});