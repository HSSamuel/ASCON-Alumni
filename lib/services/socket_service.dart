// lib/services/socket_service.dart
import 'dart:async';
import 'package:flutter/foundation.dart'; 
import 'package:flutter/material.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import '../config.dart';
import '../config/storage_config.dart';
import 'api_client.dart';
import 'auth_service.dart';
import 'call_service.dart';

typedef SocketAckMap = Map<String, dynamic>;

class SocketService with WidgetsBindingObserver {
  IO.Socket? socket;
  final _storage = StorageConfig.storage;
  String? _currentUserId;
  String? _connectedUserId;
  Future<void>? _initInFlight;
  DateTime? _lastAuthRetryAt; 

  // ✅ ADDED THE MISSING GETTER HERE
  String? get currentUserId => _currentUserId; 

  // Timer to debounce socket disconnects and stabilize presence
  Timer? _offlineGracePeriodTimer;
  bool _isInBackground = false;

  final _userStatusController = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get userStatusStream => _userStatusController.stream;

  final _callEventsController = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get callEvents => _callEventsController.stream;

  final _messageStatusController = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get messageStatusStream => _messageStatusController.stream;

  final _socketReadyController = StreamController<IO.Socket>.broadcast();
  Stream<IO.Socket> get onSocketReady => _socketReadyController.stream;

  static final SocketService _instance = SocketService._internal();
  factory SocketService() => _instance;

  SocketService._internal() {
    WidgetsBinding.instance.addObserver(this);
  }

  void updateAuthToken(String token) {
    if (socket != null && token.isNotEmpty) {
      socket!.auth = {'token': token};
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _isInBackground = false;
      if (_offlineGracePeriodTimer != null &&
          _offlineGracePeriodTimer!.isActive) {
        _offlineGracePeriodTimer!.cancel();
        _offlineGracePeriodTimer = null;
        announcePresence();
        return;
      }

      AuthService().getToken().then((token) {
        if (_isInBackground) return;
        if (token != null && token.isNotEmpty) {
          if (socket == null) {
            initSocket();
          } else if (!socket!.connected) {
            socket!.auth = {'token': token};
            socket!.connect();
          } else {
            socket!.emit('go_online');
            announcePresence();
          }
        }
      });
    } else if (state == AppLifecycleState.detached) {
      _isInBackground = true;
      _offlineGracePeriodTimer?.cancel();
      if (!CallService().hasOngoingOrRingingCall &&
          socket != null &&
          socket!.connected) {
        socket!.emit('go_offline');
        socket!.disconnect();
      }
    } else if (state == AppLifecycleState.paused) {
      _isInBackground = true;
      if (kIsWeb || CallService().hasOngoingOrRingingCall) return;

      _offlineGracePeriodTimer?.cancel();
      _offlineGracePeriodTimer = Timer(const Duration(seconds: 4), () {
        if (!_isInBackground || CallService().hasOngoingOrRingingCall) return;
        if (socket != null && socket!.connected) {
          socket!.emit('go_offline');
          Future.delayed(const Duration(milliseconds: 100), () {
            if (_isInBackground &&
                !CallService().hasOngoingOrRingingCall &&
                socket != null &&
                socket!.connected) {
              socket!.disconnect();
            }
          });
        }
      });
    }
  }

  void announcePresence() {
    if (socket != null && socket!.connected && _currentUserId != null) {
      socket!.emit("user_connected", _currentUserId);
      debugPrint("📢 Presence explicitly announced to server for user: $_currentUserId");
    } else if (socket != null && !socket!.connected) {
      socket!.connect();
    }
  }

  IO.Socket? getSocket() {
    return socket;
  }

  Future<void> initSocket({String? userIdOverride}) async {
    if (_initInFlight != null) {
      await _initInFlight;
      if (userIdOverride == null || _connectedUserId == userIdOverride) {
        return;
      }
    }

    _initInFlight = _performInitSocket(userIdOverride: userIdOverride)
        .whenComplete(() => _initInFlight = null);
    await _initInFlight;
  }

  Future<void> _performInitSocket({String? userIdOverride}) async {
    final String? token = await AuthService().getToken();
    if (userIdOverride != null) {
      _currentUserId = userIdOverride;
    } else {
      try {
        _currentUserId = await _storage.read(key: "userId");
      } catch (e) {
        debugPrint("⚠️ Failed to read userId for socket: $e");
      }
    }

    if (token == null || token.isEmpty || _currentUserId == null) return;

    String socketUrl = AppConfig.baseUrl;
    if (socketUrl.endsWith('/')) {
      socketUrl = socketUrl.substring(0, socketUrl.length - 1);
    }
    if (socketUrl.endsWith('/api')) {
      socketUrl = socketUrl.substring(0, socketUrl.length - 4);
    }

    if (socket == null || _connectedUserId != _currentUserId) {
      if (socket != null) {
        socket!.disconnect();
        socket!.dispose();
      }

      socket = IO.io(socketUrl, <String, dynamic>{
        'transports': ['websocket'],
        'autoConnect': false,
        'reconnection': true,
        'reconnectionDelay': AppConfig.socketReconnectionDelayMs,
        'auth': {'token': token},
      });

      _setupListeners();
      _socketReadyController.add(socket!);
      socket!.connect();
      _connectedUserId = _currentUserId;
    } else if (!socket!.connected) {
      socket!.auth = {'token': token};
      socket!.connect();
    }
  }

  void _setupListeners() {
    if (socket == null) return;

    socket!.onConnect((_) {
      if (socket != null) {
        _socketReadyController.add(socket!);
      }
      if (_currentUserId != null) {
        socket!.emit("user_connected", _currentUserId);
      }
    });

    socket!.onReconnect((_) {
      if (_currentUserId != null) {
        socket!.emit("user_connected", _currentUserId);
      }
    });

    socket!.onConnectError((err) async {
      final errMsg = err?.toString().toLowerCase() ?? '';
      if (!errMsg.contains('authentication error')) return;

      final now = DateTime.now();
      if (_lastAuthRetryAt != null &&
          now.difference(_lastAuthRetryAt!).inSeconds < 5) {
        return;
      }
      _lastAuthRetryAt = now;

      debugPrint("🔄 Socket auth failed. Refreshing token...");
      final String? currentToken =
          socket?.auth is Map ? socket!.auth['token']?.toString() : null;
      String? freshToken;

      AuthService(); // Ensure ApiClient().onTokenRefresh is wired
      if (errMsg.contains('revoked') ||
          errMsg.contains('no longer exists') ||
          errMsg.contains('pending approval')) {
        freshToken = await ApiClient().onTokenRefresh?.call();
      } else {
        freshToken = await AuthService().getToken();
        if (freshToken == currentToken) {
          freshToken = await ApiClient().onTokenRefresh?.call();
        }
      }

      if (freshToken != null &&
          freshToken.isNotEmpty &&
          freshToken != currentToken &&
          socket != null) {
        socket!.auth = {'token': freshToken};
        if (!socket!.connected) {
          socket!.connect();
        }
      } else if (errMsg.contains('revoked') ||
          errMsg.contains('no longer exists') ||
          errMsg.contains('pending approval')) {
        disconnect();
      } else {
        debugPrint("⚠️ Keeping socket alive after transient auth refresh miss.");
      }
    });

    socket!.on('user_status_update', (data) {
      if (data is Map) {
        _userStatusController.add(Map<String, dynamic>.from(data));
      }
    });

    socket!.on('user_status_result', (data) {
      if (data is Map) {
        _userStatusController.add(Map<String, dynamic>.from(data));
      }
    });

    socket!.on('new_message', (data) {
      if (data != null &&
          data['isGroup'] != true &&
          data['message'] != null &&
          data['conversationId'] != null) {
        final msgId = (data['message']['_id'] ?? data['message']['id'])?.toString();
        final senderId = data['message']['sender'] is Map
            ? data['message']['sender']['_id']?.toString()
            : data['message']['sender']?.toString();

        if (msgId != null && msgId.isNotEmpty && senderId != _currentUserId) {
          markMessageAsDelivered(msgId, data['conversationId'].toString());
        }
      }
    });

    socket!.on('messages_read_update', (data) {
      _messageStatusController.add({'type': 'read', 'data': data});
    });

    socket!.on('messages_read', (data) {
      _messageStatusController.add({'type': 'read', 'data': data});
    });

    socket!.on('message_status_update', (data) {
       _messageStatusController.add({'type': 'status_update', 'data': data});
    });

    socket!.on('participant_info', (data) {
       if (data != null) {
          _callEventsController.add({'type': 'participant_info', 'data': data});
       }
    });

    socket!.on('incoming_call', (data) {
       _callEventsController.add({'type': 'incoming', 'data': data});
    });

    socket!.on('call_answered', (data) {
       _callEventsController.add({'type': 'answered', 'data': data});
    });

    socket!.on('call_ended', (data) {
      _callEventsController.add({'type': 'ended', 'data': data});
    });

    socket!.on('call_rejected', (data) {
      _callEventsController.add({'type': 'ended', 'data': data});
    });

    socket!.on('call_log_generated', (data) {
      _callEventsController.add({'type': 'call_log_generated', 'data': data});
    });
  }

  void markMessagesAsRead(String chatId, List<String> messageIds, String userId) {
    if (socket != null && socket!.connected) {
      socket!.emit('mark_messages_read', {
        'chatId': chatId,
        'messageIds': messageIds,
        'userId': userId,
      });
    }
  }

  void markMessageAsDelivered(String messageId, String chatId) {
    if (socket != null && socket!.connected) {
      socket!.emit('message_delivered', {
        'messageId': messageId,
        'chatId': chatId,
      });
    }
  }

  Future<SocketAckMap> initiateCall(
    String targetUserId,
    String channelName,
    SocketAckMap callerData,
  ) async {
    if (socket == null || !socket!.connected) {
      return {'ok': false, 'reason': 'socket_disconnected'};
    }
    final completer = Completer<SocketAckMap>();
    socket!.emitWithAck(
      'initiate_call',
      {
        'targetUserId': targetUserId,
        'channelName': channelName,
        'callerData': callerData,
      },
      ack: (dynamic response) {
        if (!completer.isCompleted) {
          if (response is Map) {
            completer.complete(Map<String, dynamic>.from(response));
          } else {
            completer.complete({'ok': true});
          }
        }
      },
    );
    return completer.future.timeout(
      const Duration(seconds: 4),
      onTimeout: () => {'ok': false, 'reason': 'timeout'},
    );
  }

  Future<bool> joinRoomWithAck(String room) async {
    if (socket == null || !socket!.connected || room.trim().isEmpty) {
      return false;
    }
    final completer = Completer<bool>();
    socket!.emitWithAck(
      'join_room',
      room.trim(),
      ack: (dynamic response) {
        if (!completer.isCompleted) {
          completer.complete(response is Map ? response['ok'] == true : true);
        }
      },
    );
    return completer.future.timeout(
      const Duration(seconds: 3),
      onTimeout: () => false,
    );
  }

  void answerCall(String targetUserId, String channelName) {
    if (socket != null) {
      socket!.emit('answer_call', {'targetUserId': targetUserId, 'channelName': channelName});
    }
  }

  void rejectCall(
    String targetUserId, {
    String? channelName,
    String reason = 'declined',
  }) {
    if (socket != null) {
      socket!.emit('reject_call', {
        'targetUserId': targetUserId,
        if (channelName != null && channelName.isNotEmpty)
          'channelName': channelName,
        'reason': reason,
      });
    }
  }

  void endCall(String targetUserId, String channelName) {
    if (socket != null) {
      socket!.emit('end_call', {'targetUserId': targetUserId, 'channelName': channelName});
    }
  }

  void checkUserStatus(String targetUserId) {
    if (socket != null && socket!.connected) {
      socket!.emit("check_user_status", {'userId': targetUserId});
    }
  }

  void sendCallHeartbeat(String channelName) {
    if (socket != null && socket!.connected) {
      socket!.emit('call_heartbeat', {'channelName': channelName});
    }
  }

  void connectUser(String userId) {
    if (_currentUserId != userId || socket == null || !socket!.connected) {
      _currentUserId = userId;
      initSocket(userIdOverride: userId);
    }
  }

  void logoutUser() {
    if (socket != null && _currentUserId != null) {
      socket!.emit('user_logout', _currentUserId);
      Future.delayed(const Duration(milliseconds: 100), () {
        disconnect();
        _currentUserId = null;
      });
    } else {
      disconnect();
      _currentUserId = null;
    }
  }

  void disconnect() {
    _offlineGracePeriodTimer?.cancel();
    if (socket != null) {
      socket!.disconnect();
      socket!.dispose();
      socket = null;
    }
    _connectedUserId = null;
    _currentUserId = null;
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _offlineGracePeriodTimer?.cancel();
    _userStatusController.close();
    _callEventsController.close();
    _messageStatusController.close();
    _socketReadyController.close();
  }
}