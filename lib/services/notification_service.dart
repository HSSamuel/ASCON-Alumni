// Full file content: lib/services/notification_service.dart
import 'dart:convert'; 
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http; 
import 'package:flutter_dotenv/flutter_dotenv.dart'; 
import 'dart:typed_data'; 
import '../config.dart';
import '../config/storage_config.dart';
import '../router.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/call_service.dart';
import '../services/socket_service.dart';

Future<String?> _refreshBackgroundAuthToken(String baseUrl) async {
  try {
    final refreshToken = await StorageConfig.storage.read(key: 'refresh_token');
    if (refreshToken == null || refreshToken.isEmpty) return null;

    final res = await http
        .post(
          Uri.parse('$baseUrl/api/auth/refresh'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'refreshToken': refreshToken}),
        )
        .timeout(const Duration(seconds: 12));

    if (res.statusCode == 200) {
      final body = jsonDecode(res.body);
      final newToken = body['token']?.toString();
      final newRefresh = body['refreshToken']?.toString();
      if (newToken != null && newToken.isNotEmpty) {
        await StorageConfig.storage.write(key: 'auth_token', value: newToken);
        if (newRefresh != null && newRefresh.isNotEmpty) {
          await StorageConfig.storage
              .write(key: 'refresh_token', value: newRefresh);
        }
        return newToken;
      }
    }
  } catch (e) {
    debugPrint("Background token refresh failed: $e");
  }
  return null;
}

@pragma('vm:entry-point')
Future<void> notificationTapBackground(NotificationResponse response) async {
  WidgetsFlutterBinding.ensureInitialized();
  final FlutterLocalNotificationsPlugin localNotifications =
      FlutterLocalNotificationsPlugin();

  try {
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('ic_notification');
    await localNotifications
        .initialize(const InitializationSettings(android: androidSettings));
  } catch (e) {
    debugPrint("Background notification plugin init error: $e");
  }

  if (response.payload == null) return;

  try {
    final data = jsonDecode(response.payload!);
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();

    String? token = await StorageConfig.storage.read(key: 'auth_token');
    token ??= prefs.getString('bg_auth_token');

    String? baseUrl = prefs.getString('bg_api_url');
    if (baseUrl == null || baseUrl.isEmpty) {
      if (!dotenv.isInitialized) {
        await dotenv.load(fileName: "env.txt");
      }
      baseUrl = AppConfig.baseUrl;
    }
    baseUrl = baseUrl.replaceAll(RegExp(r'/+$'), '');

    if (token == null || token.isEmpty) {
      token = await _refreshBackgroundAuthToken(baseUrl);
    }
    if (token == null || token.isEmpty) return;

    Future<http.Response> sendWithRefresh(
      Future<http.Response> Function(String activeToken) requestFn,
    ) async {
      var res = await requestFn(token!);
      if (res.statusCode == 401) {
        final refreshed = await _refreshBackgroundAuthToken(baseUrl!);
        if (refreshed != null && refreshed.isNotEmpty) {
          token = refreshed;
          res = await requestFn(refreshed);
        }
      }
      return res;
    }

    if (response.actionId == 'REPLY_ACTION') {
      final String? replyText = response.input?.trim();
      final String? conversationId = data['conversationId']?.toString();
      final String? receiverId = data['senderId']?.toString();

      if (conversationId != null &&
          replyText != null &&
          replyText.isNotEmpty) {
        final res = await sendWithRefresh(
          (activeToken) => http
              .post(
                Uri.parse('$baseUrl/api/chat/reply'),
                headers: {
                  'Content-Type': 'application/json',
                  'auth-token': activeToken,
                  'Authorization': 'Bearer $activeToken',
                },
                body: jsonEncode({
                  'conversationId': conversationId,
                  'receiverId': receiverId,
                  'message': replyText,
                }),
              )
              .timeout(const Duration(seconds: 15)),
        );

        if (res.statusCode >= 200 && res.statusCode < 300) {
          if (response.id != null) {
            await localNotifications.cancel(response.id!);
          }
        }
      }
    } else if (response.actionId == 'MARK_READ_ACTION') {
      final String? conversationId = data['conversationId']?.toString();
      if (conversationId != null) {
        final res = await sendWithRefresh(
          (activeToken) => http
              .put(
                Uri.parse('$baseUrl/api/chat/read/$conversationId'),
                headers: {
                  'auth-token': activeToken,
                  'Authorization': 'Bearer $activeToken',
                },
              )
              .timeout(const Duration(seconds: 15)),
        );
        if (res.statusCode >= 200 && res.statusCode < 300) {
          if (response.id != null) {
            await localNotifications.cancel(response.id!);
          }
        }
      }
    }
  } catch (e) {
    debugPrint("Background Action Error: $e");
  }
}

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  FirebaseMessaging get _firebaseMessaging => FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications = FlutterLocalNotificationsPlugin();

  bool _isInitialized = false;
  Future<void>? _initInFlight;
  Future<void>? _syncTokenInFlight;
  bool? _messagingSupportedCache;

  Future<void> init() async {
    if (_isInitialized) return;
    _initInFlight ??= _performInit().whenComplete(() => _initInFlight = null);
    await _initInFlight;
  }

  Future<void> _performInit() async {
    if (_isInitialized) return;

    if (kIsWeb && !await _isMessagingSupported()) {
      debugPrint("⚠️ Skipping FCM Web init: Push APIs unavailable in this browser context.");
      return;
    }

    if (!kIsWeb) {
      await _firebaseMessaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      const AndroidInitializationSettings androidSettings = AndroidInitializationSettings('ic_notification');
      const DarwinInitializationSettings iosSettings = DarwinInitializationSettings();
      const InitializationSettings initSettings = InitializationSettings(android: androidSettings, iOS: iosSettings);

      await _localNotifications.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (NotificationResponse response) async {
          if (response.actionId != null && response.actionId!.isNotEmpty) {
            await _handleForegroundNotificationAction(response);
            return;
          }
          if (response.payload != null) {
            try {
              final data = jsonDecode(response.payload!);
              handleNavigation(data);
            } catch (e) {
              debugPrint("Error parsing payload: $e");
            }
          }
        },
        onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
      );

      const AndroidNotificationChannel callChannel = AndroidNotificationChannel(
        AppConfig.callChannelId,
        AppConfig.callChannelName,
        description: AppConfig.callChannelDesc,
        importance: Importance.max, 
        enableVibration: true,
        playSound: true,
      );

      const AndroidNotificationChannel standardChannel = AndroidNotificationChannel(
        AppConfig.notificationChannelId,
        AppConfig.notificationChannelName,
        description: AppConfig.notificationChannelDesc,
        importance: Importance.max,
        enableVibration: true,
        playSound: true,
      );

      final plugin = _localNotifications.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (plugin != null) {
        await plugin.createNotificationChannel(callChannel);
        await plugin.createNotificationChannel(standardChannel);
      }
    }

    try {
      FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
        const suppressedForegroundTypes = [
          'call_offer',
          'video_call',
          'incoming_call',
          'call_ended',
          'call_rejected',
          'silent_sync',
          'login_sync',
          'sync',
          'heartbeat',
        ];
        if (suppressedForegroundTypes.contains(message.data['type'])) {
          return;
        }

        if (message.notification != null || message.data.isNotEmpty) {
          // iOS natively presents foreground `notification` pushes via setForegroundNotificationPresentationOptions
          final bool handledByIosNative = !kIsWeb &&
              defaultTargetPlatform == TargetPlatform.iOS &&
              message.notification != null;
          if (!kIsWeb && !handledByIosNative) {
            _showLocalNotification(message);
          }
        }
      });

      _firebaseMessaging.onTokenRefresh.listen((newToken) {
        syncToken(tokenOverride: newToken, retry: true);
      });

      _isInitialized = true;
      syncToken(retry: true);
    } catch (e) {
      debugPrint("⚠️ FCM listener setup skipped: $e");
    }
  }

  Future<void> _handleForegroundNotificationAction(
      NotificationResponse response) async {
    if (response.payload == null) return;
    try {
      final decoded = jsonDecode(response.payload!);
      if (decoded is! Map) return;
      final data = Map<String, dynamic>.from(decoded);
      final String? conversationId = data['conversationId']?.toString();
      if (conversationId == null || conversationId.isEmpty) return;

      if (response.actionId == 'REPLY_ACTION') {
        final String? replyText = response.input?.trim();
        if (replyText == null || replyText.isEmpty) return;
        await ApiClient().post('/api/chat/reply', {
          'conversationId': conversationId,
          'receiverId': data['senderId']?.toString(),
          'message': replyText,
        });
        if (response.id != null) {
          await _localNotifications.cancel(response.id!);
        }
      } else if (response.actionId == 'MARK_READ_ACTION') {
        await ApiClient().put('/api/chat/read/$conversationId', {});
        if (response.id != null) {
          await _localNotifications.cancel(response.id!);
        }
      }
    } catch (e) {
      debugPrint("Foreground Notification Action Error: $e");
    }
  }

  Future<void> handleNavigation(Map<String, dynamic> data) async {
    int waitCount = 0;
    while (appRouter.routerDelegate.currentConfiguration.uri.path == '/' && waitCount < 50) {
      await Future.delayed(const Duration(milliseconds: 100)); 
      waitCount++;
    }
    final String? route = data['route'];
    final String? type = data['type'];
    final String? id = data['id'] ?? data['eventId'] ?? data['_id'];

    if (appRouter.routerDelegate.currentConfiguration.uri.path == '/update') {
      return;
    }

    final bool hasValidSession = await AuthService().isSessionValid();
    if (!hasValidSession) {
      appRouter.go('/login', extra: data);
      return;
    }

    if (type == 'call_offer' || type == 'video_call' || type == 'incoming_call') {
      final String incomingChannel =
          data['channelName']?.toString().trim() ?? '';
      if (!incomingChannel.startsWith('call_')) {
        debugPrint("⚠️ Ignoring call deep-link without valid channelName.");
        return;
      }

      final String currentRoute =
          appRouter.routerDelegate.currentConfiguration.uri.toString();
      if (currentRoute.contains('/call') ||
          CallService().hasOngoingOrRingingCall) {
        return;
      }

      SocketService().initSocket();
      final bool isVideo =
          data['isVideoCall'].toString().toLowerCase() == 'true' ||
              type == 'video_call';
      final bool isGroup =
          data['isGroupCall'].toString().toLowerCase() == 'true';

      final userMap = await AuthService().getCachedUser();
      final currentUserName = userMap?['fullName'] ?? "Alumni User";
      final currentUserAvatar = userMap?['profilePicture'];

      appRouter.push('/call', extra: {
        'remoteName': data['callerName'] ?? "Unknown Caller",
        'remoteId': data['callerId'],
        'remoteAvatar': data['callerAvatar'] ?? data['callerPic'],
        'isIncoming': true,
        'autoAccept': data['autoAccept'] == true,
        'isVideoCall': isVideo,
        'isGroupCall': isGroup,
        'groupId': data['groupId']?.toString(),
        'channelName': incomingChannel,
        'currentUserName': currentUserName,
        'currentUserAvatar': currentUserAvatar,
      });
      return;
    }

    if (type == 'chat_message' || route == 'group_chat') {
      final conversationId = data['conversationId'];
      final senderId = data['senderId'];
      final isGroup = route == 'group_chat' ||
          data['isGroup'].toString().toLowerCase() == 'true';
      final groupId = data['groupId'] ?? (isGroup ? id : null);

      String displayName = isGroup
          ? (data['groupName'] ?? "Group Chat")
          : (data['senderName'] ?? "Alumni Member");

      final senderProfilePic =
          data['senderProfilePic'] ?? data['profilePicture'] ?? data['image'];

      if (conversationId != null || (isGroup && groupId != null)) {
        SocketService().initSocket();

        appRouter.push('/chat_detail', extra: {
          'conversationId': conversationId,
          'receiverId': isGroup ? (groupId ?? senderId ?? '') : (senderId ?? ''),
          'receiverName': displayName,
          'receiverProfilePic': senderProfilePic,
          'isGroup': isGroup,
          'groupId': groupId,
          'isOnline': false,
        });
      }
      return;
    }

    if (type == 'post_like' || type == 'post_comment') {
      appRouter.go('/updates');
      return;
    }

    if (route == 'alumni_detail' || type == 'new_alumni' || type == 'new_match') {
      appRouter.push('/alumni_detail', extra: {
        'alumniData': {
          '_id': data['profileId'] ?? id?.toString() ?? '', 
          'userId': data['userId'] ?? id?.toString() ?? '', 
          'fullName': data['fullName'] ?? 'New Alumni',
          // ✅ FIX 1: Safely inject the profile picture from the match payload
          'profilePicture': data['profilePicture'] ?? data['image'] ?? '', 
          'isOnline': false,
        }
      });
      return;
    }

    if (type == 'new_update' || route == 'updates') {
      appRouter.go('/updates'); 
      return;
    }

    if (type == 'welcome' || route == 'profile') {
      appRouter.go('/profile'); 
      return;
    }

    if (route == 'group_info' && id != null && id.toString().isNotEmpty) {
      appRouter.push('/group_info', extra: {
        'groupId': id.toString(),
        'groupName': data['groupName']?.toString() ?? 'Group',
      });
      return;
    }

    if (id != null) {
      if (route == 'event_detail' || type == 'event') {
        appRouter.push('/event_detail', extra: {'eventData': {'_id': id.toString(), 'title': 'Loading...'}});
      } else if (route == 'programme_detail' || type == 'programme') {
        appRouter.push('/programme_detail', extra: {'programme': {'_id': id.toString(), 'title': 'Loading...'}});
      } 
    }
  }

  Future<Uint8List?> _downloadImageBytes(String url) async {
    try {
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 200 &&
          response.bodyBytes.length <= 2 * 1024 * 1024) {
        return response.bodyBytes;
      }
    } catch (e) {
      debugPrint('Failed to download notification image: $e');
    }
    return null;
  }

  Future<void> _showLocalNotification(RemoteMessage message) async {
    String originalTitle = message.data['title'] ?? message.notification?.title ?? 'New Message';
    String body = message.data['body'] ?? message.notification?.body ?? '';
    
    bool isCall = message.data['type'] == 'call_offer' || message.data['type'] == 'video_call' || message.data['type'] == 'incoming_call';
    String channelId = isCall ? AppConfig.callChannelId : AppConfig.notificationChannelId;
    String channelName = isCall ? AppConfig.callChannelName : AppConfig.notificationChannelName;

    String? imageUrl = message.data['image'] ?? message.data['profilePicture'] ?? message.notification?.android?.imageUrl;
    
    ByteArrayAndroidBitmap? largeIcon;
    StyleInformation? styleInfo;

    if (imageUrl != null && imageUrl.isNotEmpty && imageUrl.startsWith('http') && !imageUrl.contains('default-user')) {
      final imageBytes = await _downloadImageBytes(imageUrl);
      if (imageBytes != null) {
        largeIcon = ByteArrayAndroidBitmap(imageBytes);

        if (message.data['type'] == 'event' ||
            message.data['type'] == 'programme') {
          styleInfo = BigPictureStyleInformation(
            ByteArrayAndroidBitmap(imageBytes),
            largeIcon: ByteArrayAndroidBitmap(imageBytes),
            contentTitle: originalTitle,
            summaryText: body,
            htmlFormatContentTitle: false,
            htmlFormatSummaryText: false,
          );
        }
      }
    }

    styleInfo ??= BigTextStyleInformation(
        body,
        contentTitle: originalTitle,
        htmlFormatContentTitle: false,
        htmlFormatBigText: false,
      );

    List<AndroidNotificationAction> actions = [];
    if (message.data['type'] == 'chat_message') {
      actions = [
        const AndroidNotificationAction(
          'REPLY_ACTION',
          'Reply',
          allowGeneratedReplies: true,
          showsUserInterface: false, 
          inputs: [
            // ✅ FIX: Removed the 'id' parameter here as well.
            AndroidNotificationActionInput(
              label: 'Type a message...',
            ),
          ],
        ),
        const AndroidNotificationAction(
          'MARK_READ_ACTION',
          'Mark as Read',
          showsUserInterface: false,
        ),
      ];
    }

    final AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      importance: Importance.max,
      priority: Priority.high, 
      color: const Color(0xFF1B5E3A),
      icon: 'ic_notification',
      largeIcon: largeIcon, 
      styleInformation: styleInfo, 
      actions: actions,
      enableVibration: true,
      playSound: true, 
    );

    final dynamic idSeed =
        message.messageId ?? message.data['messageId'] ?? message.hashCode;
    final int safeNotifId = (idSeed.hashCode & 0x7fffffff) == 0
        ? 1
        : (idSeed.hashCode & 0x7fffffff);

    await _localNotifications.show(
      safeNotifId,
      originalTitle,
      body,
      NotificationDetails(
        android: androidDetails,
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      payload: jsonEncode(message.data),
    );
  }

  Future<bool> _isMessagingSupported() async {
    if (!kIsWeb) return true;
    if (_messagingSupportedCache != null) return _messagingSupportedCache!;
    try {
      _messagingSupportedCache = await _firebaseMessaging.isSupported();
      return _messagingSupportedCache!;
    } catch (e) {
      debugPrint("⚠️ Web Push unavailable in this browser context: $e");
      _messagingSupportedCache = false;
      return false;
    }
  }

  Future<AuthorizationStatus> getAuthorizationStatus() async {
    if (!await _isMessagingSupported()) {
      return AuthorizationStatus.notDetermined;
    }
    try {
      return (await _firebaseMessaging.getNotificationSettings())
          .authorizationStatus;
    } catch (e) {
      debugPrint("⚠️ getAuthorizationStatus skipped: $e");
      return AuthorizationStatus.notDetermined;
    }
  }

  Future<void> requestPermission() async {
    if (!await _isMessagingSupported()) return;
    try {
      final settings = await _firebaseMessaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );
      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        syncToken(retry: false);
      }
    } catch (e) {
      debugPrint("⚠️ requestPermission skipped: $e");
    }
  }

  Future<void> syncToken({String? tokenOverride, bool retry = false}) {
    if (_syncTokenInFlight != null && tokenOverride == null) {
      return _syncTokenInFlight!;
    }
    _syncTokenInFlight =
        _performSyncToken(tokenOverride: tokenOverride, retry: retry)
            .whenComplete(() => _syncTokenInFlight = null);
    return _syncTokenInFlight!;
  }

  Future<void> _performSyncToken({String? tokenOverride, bool retry = false}) async {
    try {
      if (tokenOverride == null && !await _isMessagingSupported()) return;
      String? fcmToken = tokenOverride;
      if (fcmToken == null) {
        if (kIsWeb) {
          final String? vapidKey = dotenv.env['FIREBASE_VAPID_KEY'];
          if (vapidKey == null || vapidKey.isEmpty) return;
          fcmToken = await _firebaseMessaging.getToken(vapidKey: vapidKey);
        } else {
          fcmToken = await _firebaseMessaging.getToken();
        }
      }

      if (fcmToken == null || fcmToken.trim().isEmpty) return;

      final String? authToken = await AuthService().getToken();
      if (authToken == null || authToken.isEmpty) return;

      final int maxAttempts = retry ? 2 : 1;
      for (int attempt = 0; attempt < maxAttempts; attempt++) {
        try {
          await ApiClient().post(
            '/api/notifications/save-token',
            {'fcmToken': fcmToken.trim()},
          );
          return;
        } catch (e) {
          if (attempt < maxAttempts - 1) {
            await Future.delayed(const Duration(seconds: 2));
          } else {
            debugPrint("Sync Error: $e");
          }
        }
      }
    } catch (e) {
      debugPrint("Sync Error: $e");
    }
  }
}