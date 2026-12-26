import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

import '../services/api_client.dart';
import '../services/socket_service.dart';
import '../services/auth_service.dart';
import '../models/chat_objects.dart';
import '../config.dart';
import '../utils/multipart_request_with_progress.dart'; 

class ChatDetailState {
  final List<ChatMessage> messages;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMoreMessages;
  final bool isPeerTyping;
  final bool isPeerOnline;
  final String? peerLastSeen;
  final String? conversationId;
  final String myUserId;
  final List<String> groupAdminIds;
  final bool isKicked;
  final Map<String, double> uploadProgresses;

  const ChatDetailState({
    this.messages = const [],
    this.isLoading = true,
    this.isLoadingMore = false,
    this.hasMoreMessages = true,
    this.isPeerTyping = false,
    this.isPeerOnline = false,
    this.peerLastSeen,
    this.conversationId,
    this.myUserId = "",
    this.groupAdminIds = const [],
    this.isKicked = false,
    this.uploadProgresses = const {},
  });

  ChatDetailState copyWith({
    List<ChatMessage>? messages,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMoreMessages,
    bool? isPeerTyping,
    bool? isPeerOnline,
    String? peerLastSeen,
    String? conversationId,
    String? myUserId,
    List<String>? groupAdminIds,
    bool? isKicked,
    Map<String, double>? uploadProgresses,
  }) {
    return ChatDetailState(
      messages: messages ?? this.messages,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMoreMessages: hasMoreMessages ?? this.hasMoreMessages,
      isPeerTyping: isPeerTyping ?? this.isPeerTyping,
      isPeerOnline: isPeerOnline ?? this.isPeerOnline,
      peerLastSeen: peerLastSeen ?? this.peerLastSeen,
      conversationId: conversationId ?? this.conversationId,
      myUserId: myUserId ?? this.myUserId,
      groupAdminIds: groupAdminIds ?? this.groupAdminIds,
      isKicked: isKicked ?? this.isKicked,
      uploadProgresses: uploadProgresses ?? this.uploadProgresses,
    );
  }
}

class ChatProviderArgs {
  final String receiverId;
  final bool isGroup;
  final String? groupId;
  final String? conversationId;

  ChatProviderArgs({
    required this.receiverId,
    required this.isGroup,
    this.groupId,
    this.conversationId,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ChatProviderArgs &&
        other.receiverId == receiverId &&
        other.isGroup == isGroup &&
        other.groupId == groupId &&
        other.conversationId == conversationId;
  }

  @override
  int get hashCode => Object.hash(receiverId, isGroup, groupId, conversationId);
}

class ChatDetailNotifier extends StateNotifier<ChatDetailState> {
  final ApiClient _api = ApiClient();
  final AuthService _auth = AuthService();
  final SocketService _socket = SocketService();
  
  Box? get _cacheBox =>
      Hive.isBoxOpen('ascon_cache') ? Hive.box('ascon_cache') : null;

  final String receiverId;
  final bool isGroup;
  final String? groupId;

  Timer? _typingExpiryTimer;
  StreamSubscription? _statusSubscription;
  StreamSubscription? _messageStatusSubscription;
  StreamSubscription? _socketReadySub; 

  ChatDetailNotifier({
    required this.receiverId, 
    required this.isGroup,
    this.groupId,
    String? conversationId,
    bool initialIsOnline = false,
    String? initialLastSeen,
  }) : super(ChatDetailState(
        conversationId: conversationId, 
        isPeerOnline: initialIsOnline, 
        peerLastSeen: initialLastSeen
      )) {
    _init();
  }

  @override
  void dispose() {
    _typingExpiryTimer?.cancel();
    _statusSubscription?.cancel();
    _messageStatusSubscription?.cancel();
    _socketReadySub?.cancel();
    sendStopTyping();

    // Never emit leave_room for groupId — SocketService keeps group rooms joined globally for badges/polls
    if (state.conversationId != null) {
      _socket.socket?.emit('leave_room', state.conversationId);
    }

    _detachDirectSocketListeners();
    super.dispose();
  }

  void _detachDirectSocketListeners() {
    final socket = _socket.socket;
    if (socket == null) return;
    socket.off('connect', _onConnect);
    socket.off('reconnect', _onReconnect);
    socket.off('new_message', _onNewMessage);
    socket.off('message_reaction_update', _onMessageReactionUpdate);
    socket.off('message_edited', _onMessageEdited);
    socket.off('typing_start', _onTypingStart);
    socket.off('typing_stop', _onTypingStop);
    socket.off('messages_deleted_bulk', _onMessagesDeletedBulk);
    socket.off('removed_from_group', _onRemovedFromGroup);
  }

  Future<void> _init() async {
    final myId = await _auth.currentUserId ?? "";
    if (!mounted) return;
    state = state.copyWith(myUserId: myId);

    // Attach listeners BEFORE initial HTTP fetches so live events during load aren't dropped
    _setupSocketListeners();

    if (isGroup && groupId != null) {
      _socket.socket?.emit('join_room', groupId);
      await _fetchGroupAdmins();
    } else {
      _startStatusHeartbeat();
    }

    if (!mounted) return;

    if (state.conversationId != null) {
      _socket.socket?.emit('join_room', state.conversationId);
      await loadMessages(initial: true);
    } else {
      try {
        await _findOrCreateConversation();
      } catch (e) {
        debugPrint("Initial chat check failed: $e");
        if (mounted) state = state.copyWith(isLoading: false);
      }
    }
  }

  static final RegExp _objectIdRegex = RegExp(r'^[0-9a-fA-F]{24}$');

  void _saveThreadCache(List<ChatMessage> messages) {
    final convId = state.conversationId;
    if (convId == null || convId.isEmpty) return;
    try {
      // Cache up to the latest 40 persisted server messages
      final serverMessages = messages
          .where((m) =>
              m.status != MessageStatus.sending &&
              m.status != MessageStatus.error)
          .toList();
      final tail = serverMessages.length > 40
          ? serverMessages.sublist(serverMessages.length - 40)
          : serverMessages;
      _cacheBox?.put(
        'chat_thread_$convId',
        jsonEncode(tail.map((m) => m.toJson()).toList()),
      );
    } catch (e) {
      debugPrint("Chat cache save error: $e");
    }
  }

  Future<void> _fetchGroupAdmins() async {
    if (groupId == null) return;
    try {
      final result = await _api.get('/api/groups/$groupId/info');
      if (!mounted) return;

      if (result['success'] == true) {
        final data = result['data'];
        final dynamic inner =
            (data is Map && data['data'] is Map) ? data['data'] : data;
        final List<dynamic> admins =
            (inner is Map && inner['admins'] is List) ? inner['admins'] : [];
        if (mounted) {
          state = state.copyWith(
            groupAdminIds: admins.map((e) => e.toString()).toList(),
          );
        }
      }
    } catch (e) {
      debugPrint("Failed to fetch group admins: $e");
    }
  }

  Future<String?> _findOrCreateConversation() async {
    try {
      final result = await _api.post('/api/chat/start', {
        'receiverId': receiverId, 
        'groupId': isGroup ? groupId : null
      });
      
      if (!mounted) return null;

      if (result['success'] == true) {
        if (result['data'] == null) {
          if (mounted) state = state.copyWith(isLoading: false); 
          return null;
        }

        final body = result['data'];
        final innerData = (body is Map && body.containsKey('data')) ? body['data'] : body;
        
        if (innerData == null || innerData is! Map) {
          if (mounted) state = state.copyWith(isLoading: false); 
          return null;
        }

        final newId = innerData['_id'] ?? innerData['id'];
        
        if (newId != null && mounted) {
          state = state.copyWith(conversationId: newId.toString());
          _socket.socket?.emit('join_room', newId.toString());
          await loadMessages(initial: true);
          return newId.toString();
        }
      }
      if (mounted) state = state.copyWith(isLoading: false);
      return null;
    } catch (e) {
      debugPrint("❌ Chat Initialization Error: $e");
      if (mounted) state = state.copyWith(isLoading: false);
      return null;
    }
  }

  Future<void> refreshMessages() async {
    if (state.conversationId != null) {
      await loadMessages(initial: false); 
    }
  }

  Future<void> loadMessages({bool initial = false}) async {
    if (state.conversationId == null) return;
    
    final String cacheKey = 'chat_thread_${state.conversationId}';

    if (initial) {
      final String? cachedThread = _cacheBox?.get(cacheKey);
      if (cachedThread != null) {
        try {
          final List<dynamic> rawList = jsonDecode(cachedThread);
          final newMessages = rawList.map((m) => ChatMessage.fromJson(m)).toList();
          if (mounted) {
            state = state.copyWith(
              messages: newMessages,
              isLoading: false,
              hasMoreMessages: newMessages.length >= 20
            );
            debugPrint("⚡ Loaded ${newMessages.length} messages instantly from cache.");
          }
        } catch (e) {
          debugPrint("Chat Thread Cache read error: $e");
        }
      } else if (state.messages.isEmpty && mounted) {
        state = state.copyWith(isLoading: true);
      }
    }

    final connectivityResult = await (Connectivity().checkConnectivity());
    bool isOffline = connectivityResult.contains(ConnectivityResult.none);
    
    if (isOffline) {
      debugPrint("🚫 Offline. Relying entirely on chat thread cache.");
      if (mounted && state.isLoading) state = state.copyWith(isLoading: false);
      return; 
    }

    try {
      final result = await _api.get('/api/chat/${state.conversationId}');
      if (!mounted) return;

      if (result['success'] == true) {
        final body = result['data'];
        final rawList = (body is Map && body.containsKey('data')) ? body['data'] : body;

        if (rawList is List) {
          await _cacheBox?.put(cacheKey, jsonEncode(rawList));

          final fetchedLatest = rawList
              .whereType()
              .map((m) => ChatMessage.fromJson(Map<String, dynamic>.from(m)))
              .toList();

          if (mounted) {
            List<ChatMessage> merged;
            if (initial || state.messages.isEmpty) {
              merged = fetchedLatest;
            } else {
              // Keep older paginated messages and any unsent local optimistic messages
              final fetchedIds = fetchedLatest.map((m) => m.id).toSet();
              final earliestFetchedTime = fetchedLatest.isNotEmpty
                  ? fetchedLatest.first.createdAt
                  : null;
              final keptOlder = state.messages.where((m) {
                if (fetchedIds.contains(m.id)) return false;
                if (m.status == MessageStatus.sending ||
                    m.status == MessageStatus.error) {
                  return false;
                }
                return earliestFetchedTime != null &&
                    m.createdAt.isBefore(earliestFetchedTime);
              }).toList();
              final pendingOptimistic = state.messages
                  .where((m) =>
                      m.status == MessageStatus.sending ||
                      m.status == MessageStatus.error)
                  .toList();
              merged = [...keptOlder, ...fetchedLatest, ...pendingOptimistic];
            }

            state = state.copyWith(
              messages: merged,
              isLoading: false,
              hasMoreMessages: initial
                  ? fetchedLatest.length >= 20
                  : state.hasMoreMessages,
            );
            markUnreadAsRead();
          }
        }
      }
    } on ApiException catch (e) {
      if (mounted) {
        state = state.copyWith(
          isLoading: false,
          isKicked: (isGroup && e.statusCode == 403) ? true : state.isKicked,
        );
      }
    } catch (e) {
      if (mounted) state = state.copyWith(isLoading: false);
    }
  }

  Future<void> loadMoreMessages() async {
    if (!mounted ||
        state.isLoadingMore ||
        !state.hasMoreMessages ||
        state.messages.isEmpty ||
        state.conversationId == null) {
      return;
    }

    // Find oldest real MongoDB ObjectId (never pass an optimistic millisecond tempId)
    String? oldestId;
    for (final msg in state.messages) {
      if (_objectIdRegex.hasMatch(msg.id)) {
        oldestId = msg.id;
        break;
      }
    }
    if (oldestId == null) return;

    state = state.copyWith(isLoadingMore: true);

    final connectivityResult = await (Connectivity().checkConnectivity());
    if (connectivityResult.contains(ConnectivityResult.none)) {
      if (mounted) state = state.copyWith(isLoadingMore: false);
      return;
    }

    try {
      final result =
          await _api.get('/api/chat/${state.conversationId}?beforeId=$oldestId');
      if (!mounted) return;
      if (result['success'] == true) {
        final body = result['data'];
        final rawList =
            (body is Map && body.containsKey('data')) ? body['data'] : body;
        if (rawList is List) {
          final existingIds = state.messages.map((m) => m.id).toSet();
          final olderMessages = rawList
              .whereType()
              .map((m) => ChatMessage.fromJson(Map<String, dynamic>.from(m)))
              .where((m) => !existingIds.contains(m.id))
              .toList();
          if (mounted) {
            state = state.copyWith(
              messages: [...olderMessages, ...state.messages],
              hasMoreMessages: rawList.length >= 20,
              isLoadingMore: false,
            );
          }
          return;
        }
      }
      if (mounted) state = state.copyWith(isLoadingMore: false);
    } on ApiException catch (e) {
      if (mounted) {
        state = state.copyWith(
          isLoadingMore: false,
          isKicked: (isGroup && e.statusCode == 403) ? true : state.isKicked,
        );
      }
    } catch (e) {
      if (mounted) state = state.copyWith(isLoadingMore: false);
    }
  }

  Future<bool> editMessage(String messageId, String newText) async {
    try {
      await _api.put('/api/chat/message/$messageId', {'text': newText});
      if (!mounted) return true;
      // ✅ FIX: Use .copyWith to enforce Riverpod strict immutability
      final updated = state.messages.map((m) {
        if (m.id == messageId) {
          return m.copyWith(text: newText, isEdited: true);
        }
        return m;
      }).toList();
      state = state.copyWith(messages: List.from(updated));
      _saveThreadCache(state.messages);
      return true;
    } catch (e) {
      return false;
    }
  }

  Future<void> deleteMessages(List<String> ids, {required bool deleteForEveryone}) async {
    try {
      if (mounted) {
        // Backend performs hard delete for deleteForEveryone and soft hide for deleteForMe
        final updated = state.messages.where((m) => !ids.contains(m.id)).toList();
        state = state.copyWith(messages: List.from(updated));
        _saveThreadCache(state.messages);
      }

      final serverIds = ids.where((id) => _objectIdRegex.hasMatch(id)).toList();
      if (serverIds.isEmpty) return;

      await _api.post('/api/chat/delete-multiple', {
        'messageIds': serverIds,
        'deleteForEveryone': deleteForEveryone
      });
    } catch (e) {
      debugPrint("Delete failed: $e");
      refreshMessages();
    }
  }

  void sendReaction(String messageId, String emoji) {
    if (!_objectIdRegex.hasMatch(messageId)) return;
    if (state.conversationId == null ||
        _socket.socket == null ||
        !_socket.socket!.connected) {
      return;
    }
    final updated = state.messages.map((m) {
      if (m.id == messageId) {
        final existingReactions = List<dynamic>.from(m.reactions);
        final alreadyReactedSame = existingReactions.any(
          (r) => r['userId'] == state.myUserId && r['emoji'] == emoji,
        );
        existingReactions.removeWhere((r) => r['userId'] == state.myUserId);
        if (!alreadyReactedSame) {
          existingReactions.add({'userId': state.myUserId, 'emoji': emoji});
        }
        return m.copyWith(reactions: existingReactions);
      }
      return m;
    }).toList();
    
    state = state.copyWith(messages: List.from(updated));
    _saveThreadCache(state.messages);

    if (state.conversationId != null) {
      _socket.socket?.emit('add_reaction', {
        'messageId': messageId,
        'chatId': state.conversationId,
        'emoji': emoji,
        'userId': state.myUserId
      });
    }
  }

  Future<String?> sendMessage({
    String? text, 
    String? filePath, 
    Uint8List? fileBytes, 
    String? fileName, 
    String type = 'text', 
    String? replyToId,
    ChatMessage? replyingToMessage,
  }) async {
    if (!mounted) return "View disposed";

    final token = await _auth.getToken();
    if (!mounted) return "View disposed";
    if (token == null) return "Auth error";

    ChatMessage? actualReplyingToMessage = replyingToMessage;
    if (actualReplyingToMessage == null && replyToId != null) {
      try {
        actualReplyingToMessage = state.messages.firstWhere((m) => m.id == replyToId);
      } catch (_) {} 
    }

    final String cleanText = (text ?? "").trim();
    final tempId = DateTime.now().microsecondsSinceEpoch.toString();
    final tempMessage = ChatMessage(
      id: tempId,
      senderId: state.myUserId,
      text: cleanText,
      type: type,
      fileUrl: filePath,
      fileName: fileName ?? (filePath != null ? filePath.split('/').last : "File"),
      localBytes: fileBytes,
      replyToId: replyToId,
      replyToText: actualReplyingToMessage != null &&
              actualReplyingToMessage.text.isNotEmpty
          ? actualReplyingToMessage.text
          : (actualReplyingToMessage?.type == 'image' ? "📷 Photo" : 
             actualReplyingToMessage?.type == 'file' ? "📄 Document" : "Message"),
      replyToSenderName: actualReplyingToMessage != null 
          ? (actualReplyingToMessage.senderId == state.myUserId ? "You" : (actualReplyingToMessage.senderName ?? "User")) 
          : null,
      replyToType: actualReplyingToMessage?.type,
      createdAt: DateTime.now(),
      status: MessageStatus.sending, 
    );

    state = state.copyWith(messages: [...state.messages, tempMessage]);

    try {
      final baseUrl = AppConfig.baseUrl.endsWith('/')
          ? AppConfig.baseUrl.substring(0, AppConfig.baseUrl.length - 1)
          : AppConfig.baseUrl;
      final url = Uri.parse('$baseUrl/api/chat/message/send');

      MediaType? resolveMediaType(String? name, String msgType) {
        final lower = (name ?? '').toLowerCase();
        if (lower.endsWith('.png')) return MediaType('image', 'png');
        if (lower.endsWith('.webp')) return MediaType('image', 'webp');
        if (lower.endsWith('.gif')) return MediaType('image', 'gif');
        if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
          return MediaType('image', 'jpeg');
        }
        if (lower.endsWith('.m4a')) return MediaType('audio', 'mp4');
        if (lower.endsWith('.mp3')) return MediaType('audio', 'mpeg');
        if (lower.endsWith('.wav')) return MediaType('audio', 'wav');
        if (lower.endsWith('.pdf')) return MediaType('application', 'pdf');
        if (msgType == 'image') return MediaType('image', 'jpeg');
        if (msgType == 'audio') return MediaType('audio', 'mp4');
        return null;
      }

      Future<http.Response?> dispatchUpload(String activeToken) async {
        final request = MultipartRequestWithProgress(
          'POST',
          url,
          onProgress: (bytes, total) {
            if (!mounted || total <= 0) return;
            final progress = (bytes / total).clamp(0.0, 1.0);
            final currentP = state.uploadProgresses[tempId] ?? 0.0;
            if (progress - currentP > 0.05 || progress == 1.0) {
              final newMap = Map<String, double>.from(state.uploadProgresses);
              newMap[tempId] = progress;
              state = state.copyWith(uploadProgresses: newMap);
            }
          },
        );

        request.headers['auth-token'] = activeToken;
        request.headers['Authorization'] = 'Bearer $activeToken';
        request.fields['text'] = cleanText;
        request.fields['type'] = type;
        if (replyToId != null && _objectIdRegex.hasMatch(replyToId)) {
          request.fields['replyToId'] = replyToId;
        }
        if (state.conversationId != null) {
          request.fields['conversationId'] = state.conversationId!;
        }
        if (receiverId.isNotEmpty) {
          request.fields['recipientId'] = receiverId;
        }
        if (isGroup && groupId != null) {
          request.fields['groupId'] = groupId!;
        }

        if (fileBytes != null) {
          final resolvedName = fileName ?? 'upload';
          request.files.add(http.MultipartFile.fromBytes(
            'file',
            fileBytes,
            filename: resolvedName,
            contentType: resolveMediaType(resolvedName, type),
          ));
        } else if (filePath != null) {
          final resolvedName = fileName ?? filePath.split('/').last;
          final multipartFile = await http.MultipartFile.fromPath(
            'file',
            filePath,
            filename: resolvedName,
            contentType: resolveMediaType(resolvedName, type),
          );
          if (!mounted) return null;
          request.files.add(multipartFile);
        }

        final streamedResponse =
            await request.send().timeout(AppConfig.apiTimeout);
        return http.Response.fromStream(streamedResponse)
            .timeout(AppConfig.apiTimeout);
      }

      var response = await dispatchUpload(token);
      if (response != null &&
          response.statusCode == 401 &&
          _api.onTokenRefresh != null) {
        final newToken = await _api.onTokenRefresh!();
        if (newToken != null && newToken.isNotEmpty && mounted) {
          response = await dispatchUpload(newToken);
        }
      }

      if (!mounted || response == null) return "Cancelled";

      if (response.statusCode >= 200 && response.statusCode < 300) {
        try {
          final data = jsonDecode(response.body);
          final realMessage = ChatMessage.fromJson(data);

          if (data['newConversationId'] != null) {
            state = state.copyWith(
                conversationId: data['newConversationId'].toString());
            _socket.socket
                ?.emit('join_room', data['newConversationId'].toString());
          }

          final updated = state.messages
              .map((m) => m.id == tempId ? realMessage : m)
              .toList();

          final newProgressMap =
              Map<String, double>.from(state.uploadProgresses)..remove(tempId);

          state = state.copyWith(
              messages: List.from(updated), uploadProgresses: newProgressMap);
          _saveThreadCache(state.messages);

          if (!kIsWeb && type == 'audio' && filePath != null) {
            File(filePath).delete().catchError((_) => File(filePath));
          }
          return null;
        } catch (e) {
          debugPrint("Send Parse Error: $e");
          _markMessageError(tempId);
          return "Server error";
        }
      } else {
        _markMessageError(tempId);
        try {
          final decoded = jsonDecode(response.body);
          if (decoded is Map && decoded['message'] != null) {
            return decoded['message'].toString();
          }
        } catch (_) {}
        return "Failed: ${response.statusCode}";
      }
    } catch (e) {
      if (mounted) _markMessageError(tempId);
      return "Connection error";
    }
  }

  void _markMessageError(String tempId) {
    if (!mounted) return;
    // ✅ FIX: Use .copyWith to enforce Riverpod strict immutability
    final updated = state.messages.map((m) => m.id == tempId ? m.copyWith(status: MessageStatus.error) : m).toList();
    final newProgressMap = Map<String, double>.from(state.uploadProgresses)..remove(tempId);
    state = state.copyWith(messages: List.from(updated), uploadProgresses: newProgressMap);
  }

  void dismissFailedMessage(String tempId, {bool deleteLocalFile = true}) {
    if (!mounted) return;
    if (deleteLocalFile && !kIsWeb) {
      for (final m in state.messages) {
        if (m.id == tempId &&
            m.type == 'audio' &&
            m.fileUrl != null &&
            m.fileUrl!.isNotEmpty &&
            !m.fileUrl!.startsWith('http')) {
          File(m.fileUrl!).delete().catchError((_) => File(m.fileUrl!));
          break;
        }
      }
    }
    final updated = state.messages.where((m) => m.id != tempId).toList();
    final newProgressMap = Map<String, double>.from(state.uploadProgresses)
      ..remove(tempId);
    state = state.copyWith(
      messages: updated,
      uploadProgresses: newProgressMap,
    );
  }

  Future<String?> retryFailedMessage(String tempId) async {
    if (!mounted) return "View disposed";
    final idx = state.messages.indexWhere(
      (m) => m.id == tempId && m.status == MessageStatus.error,
    );
    if (idx == -1) return null;
    final failed = state.messages[idx];
    dismissFailedMessage(tempId, deleteLocalFile: false);

    return sendMessage(
      text: failed.text,
      filePath: failed.localBytes == null ? failed.fileUrl : null,
      fileBytes: failed.localBytes,
      fileName: failed.fileName,
      type: failed.type,
      replyToId: failed.replyToId,
    );
  }

  void markUnreadAsRead() {
    if (state.conversationId == null) return;

    final unreadIds = state.messages
        .where((msg) =>
            msg.senderId != state.myUserId &&
            (msg.status != MessageStatus.read && !msg.isRead))
        .map((msg) => msg.id)
        .toList();

    // Always update group watermark on open; for DMs, only when unread messages exist
    if (isGroup || unreadIds.isNotEmpty) {
      _api
          .put('/api/chat/read/${state.conversationId}', {})
          .catchError((_) => <String, dynamic>{});

      if (unreadIds.isNotEmpty) {
        final updated = state.messages.map((m) {
          if (unreadIds.contains(m.id)) {
            return m.copyWith(isRead: true, status: MessageStatus.read);
          }
          return m;
        }).toList();
        state = state.copyWith(messages: updated);
        _saveThreadCache(state.messages);
      }
    }
  }

  void _rejoinAndRefresh() {
    if (!mounted) return;
    if (state.conversationId != null) {
      _socket.socket?.emit('join_room', state.conversationId);
    }
    refreshMessages();
  }

  void _onConnect(dynamic data) => _rejoinAndRefresh();
  void _onReconnect(dynamic data) => _rejoinAndRefresh();
  
  void _onNewMessage(dynamic data) {
    if (!mounted || data is! Map || data['message'] is! Map) return;
    if (data['conversationId']?.toString() == state.conversationId) {
      try {
        final newMessage =
            ChatMessage.fromJson(Map<String, dynamic>.from(data['message']));
        if (state.messages.any((m) => m.id == newMessage.id)) return;

        // Avoid duplicating an optimistic message currently uploading on this device
        if (newMessage.senderId == state.myUserId &&
            state.messages.any((m) =>
                m.status == MessageStatus.sending &&
                m.text == newMessage.text &&
                m.type == newMessage.type)) {
          return;
        }

        _typingExpiryTimer?.cancel();
        final updated = [...state.messages, newMessage];
        state = state.copyWith(
          messages: updated,
          isPeerTyping: false,
        );
        _saveThreadCache(updated);
        if (newMessage.senderId != state.myUserId) {
          markUnreadAsRead();
        }
      } catch (e) {
        debugPrint("Error parsing incoming message: $e");
      }
    }
  }

  void _onMessageEdited(dynamic data) {
    if (!mounted || data is! Map) return;
    if (data['conversationId']?.toString() != state.conversationId) return;
    final String? msgId = data['messageId']?.toString();
    final String? newText = data['text']?.toString();
    if (msgId == null || newText == null) return;

    final updated = state.messages.map((m) {
      if (m.id == msgId) {
        return m.copyWith(text: newText, isEdited: true);
      }
      return m;
    }).toList();
    state = state.copyWith(messages: updated);
    _saveThreadCache(state.messages);
  }

  void _onMessageReactionUpdate(dynamic data) {
    if (!mounted || data is! Map) return;
    if (data['conversationId']?.toString() == state.conversationId) {
      final msgId = data['messageId']?.toString();
      final reactions = data['reactions'] is List
          ? List<dynamic>.from(data['reactions'])
          : <dynamic>[];

      final updated = state.messages.map((m) {
        if (m.id == msgId) {
          return m.copyWith(reactions: reactions);
        }
        return m;
      }).toList();

      state = state.copyWith(messages: List.from(updated));
      _saveThreadCache(state.messages);
    }
  }

  void _onTypingStart(dynamic data) {
    if (!mounted || data is! Map) return;
    if (data['conversationId']?.toString() == state.conversationId &&
        data['senderId']?.toString() != state.myUserId) {
      _typingExpiryTimer?.cancel();
      state = state.copyWith(isPeerTyping: true);
      _typingExpiryTimer = Timer(const Duration(seconds: 5), () {
        if (mounted) state = state.copyWith(isPeerTyping: false);
      });
    }
  }

  void _onTypingStop(dynamic data) {
    if (!mounted || data is! Map) return;
    if (data['conversationId']?.toString() == state.conversationId &&
        data['senderId']?.toString() != state.myUserId) {
      _typingExpiryTimer?.cancel();
      state = state.copyWith(isPeerTyping: false);
    }
  }

  void _onMessagesDeletedBulk(dynamic data) {
    if (!mounted || data is! Map) return;
    if (data['conversationId']?.toString() == state.conversationId &&
        data['messageIds'] is List) {
      final ids = (data['messageIds'] as List).map((e) => e.toString()).toSet();
      final updated =
          state.messages.where((m) => !ids.contains(m.id)).toList();
      state = state.copyWith(messages: List.from(updated));
      _saveThreadCache(state.messages);
    }
  }

  void _onRemovedFromGroup(dynamic data) {
    if (!mounted || data is! Map) return;
    if (isGroup && groupId == data['groupId']?.toString()) {
      state = state.copyWith(isKicked: true);
    }
  }

  void _attachDirectSocketListeners() {
    final socket = _socket.socket;
    if (socket == null) return;

    _detachDirectSocketListeners();
    socket.on('connect', _onConnect);
    socket.on('reconnect', _onReconnect);
    socket.on('new_message', _onNewMessage);
    socket.on('message_reaction_update', _onMessageReactionUpdate);
    socket.on('message_edited', _onMessageEdited);
    socket.on('typing_start', _onTypingStart);
    socket.on('typing_stop', _onTypingStop);
    socket.on('messages_deleted_bulk', _onMessagesDeletedBulk);
    socket.on('removed_from_group', _onRemovedFromGroup);
  }

  void _setupSocketListeners() {
    _attachDirectSocketListeners();

    _socketReadySub?.cancel();
    _socketReadySub = _socket.onSocketReady.listen((_) {
      if (!mounted) return;
      _attachDirectSocketListeners();
      if (isGroup && groupId != null) {
        _socket.socket?.emit('join_room', groupId);
      }
      if (state.conversationId != null) {
        _socket.socket?.emit('join_room', state.conversationId);
      }
    });

    _messageStatusSubscription = _socket.messageStatusStream.listen((event) {
      if (!mounted) return;
      
      final dynamic rawData = event['data'];
      if (rawData is! Map) return;
      final Map<String, dynamic> data = Map<String, dynamic>.from(rawData);

      if (event['type'] == 'read') {
        if (isGroup) return;
        final String? readerId = data['readerId']?.toString();
        if (readerId != null && readerId == state.myUserId) return;

        final String? targetChatId =
            (data['chatId'] ?? data['conversationId'])?.toString();
        if (targetChatId == state.conversationId) {
          final Set<String>? readIds = data['messageIds'] is List
              ? (data['messageIds'] as List).map((e) => e.toString()).toSet()
              : null;
          final updated = state.messages.map((m) {
            if (m.senderId == state.myUserId &&
                (readIds == null || readIds.contains(m.id))) {
              if (!m.isRead || m.status != MessageStatus.read) {
                return m.copyWith(isRead: true, status: MessageStatus.read);
              }
            }
            return m;
          }).toList();
          state = state.copyWith(messages: updated);
        }
      } else if (event['type'] == 'status_update') {
        if (data['chatId']?.toString() == state.conversationId &&
            data['status'] == 'delivered') {
          final String? msgId = data['messageId']?.toString();
          final updated = state.messages.map((m) {
            if (m.id == msgId && m.status != MessageStatus.read) {
              return m.copyWith(status: MessageStatus.delivered);
            }
            return m;
          }).toList();
          state = state.copyWith(messages: updated);
        }
      }
    });

    if (!isGroup) {
      _statusSubscription = _socket.userStatusStream.listen((data) {
        if (!mounted) return;
        if (data['userId'] == receiverId) {
          state = state.copyWith(
            isPeerOnline: data['isOnline'] == true,
            peerLastSeen: data['lastSeen']?.toString() ?? state.peerLastSeen
          );
        }
      });
    }
  }

  void sendTyping() {
    if (state.conversationId != null) {
      _socket.socket?.emit('typing', {
        'receiverId': receiverId,
        'conversationId': state.conversationId,
        'groupId': isGroup ? groupId : null
      });
    }
  }

  void sendStopTyping() {
    try {
      if (state.conversationId != null) {
        _socket.socket?.emit('stop_typing', {
          'receiverId': receiverId,
          'conversationId': state.conversationId,
          'groupId': isGroup ? groupId : null
        });
      }
    } catch (_) {} 
  }

  void _startStatusHeartbeat() {
    // Perform one initial presence lookup; subsequent changes arrive live via userStatusStream
    _checkStatusSafe();
  }

  void _checkStatusSafe() {
    if(!isGroup) _socket.checkUserStatus(receiverId);
  }
}

final chatDetailProvider = StateNotifierProvider.family.autoDispose<ChatDetailNotifier, ChatDetailState, ChatProviderArgs>((ref, args) {
  return ChatDetailNotifier(
    receiverId: args.receiverId,
    isGroup: args.isGroup,
    groupId: args.groupId,
    conversationId: args.conversationId,
    initialIsOnline: false, 
  );
});