import 'dart:async'; 
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'; 
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart'; 
import 'package:firebase_crashlytics/firebase_crashlytics.dart'; 
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart'; 
import 'package:flutter_callkit_incoming/entities/entities.dart'; 
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'; 
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http; 
import 'package:shared_preferences/shared_preferences.dart'; 
import 'firebase_options.dart';

import 'widgets/web_download_banner.dart';
import 'services/api_client.dart';
import 'services/notification_service.dart';
import 'services/socket_service.dart'; 
import 'services/auth_service.dart';
import 'config/theme.dart';
import 'config/storage_config.dart';
import 'config.dart';
import 'router.dart';
import 'services/call_service.dart';
import 'utils/call_utils.dart';
import 'utils/error_handler.dart';

final GlobalKey<NavigatorState> navigatorKey = rootNavigatorKey;
final ValueNotifier<ThemeMode> themeNotifier = ValueNotifier(ThemeMode.system);
final ProviderContainer providerContainer = ProviderContainer();

typedef _JsonMap = Map<String, dynamic>;

Map<String, dynamic>? pendingDeepLink;

// CallKit UUID & channel helpers live in lib/utils/call_utils.dart

int _safeNotificationId(RemoteMessage message) {
  final dynamic key =
      message.messageId ?? message.data['messageId'] ?? message.hashCode;
  final int masked = key.hashCode & 0x7fffffff;
  return masked == 0 ? 1 : masked;
}

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }
  try {
    if (!dotenv.isInitialized) {
      await dotenv.load(fileName: "env.txt");
    }
  } catch (e) {
    debugPrint("Background dotenv load failed: $e");
  }

  if (kIsWeb) return;

  final type = message.data['type'];
  final isForeground =
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  final silentSystemEvents = ['call_ended', 'call_rejected', 'silent_sync', 'login_sync', 'sync', 'heartbeat'];
  if (silentSystemEvents.contains(type)) {
    if (type == 'call_ended' || type == 'call_rejected') {
      final String? rawCallKey =
          (message.data['channelName'] ?? message.data['id'])?.toString();
      if (rawCallKey != null && rawCallKey.isNotEmpty) {
        final String callKitId = callKitUuidFromChannel(rawCallKey);
        await FlutterCallkitIncoming.endCall(callKitId);
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.remove('pending_callkit_$callKitId');
        } catch (_) {}
      }
    }
    return;
  }

  if ((type == 'incoming_call' || type == 'call_offer' || type == 'video_call') && isForeground) {
    return;
  }

  if (type == 'chat_message') {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      List<String> pendingChatsJson =
          List<String>.from(prefs.getStringList('pending_background_chats') ?? []);
      pendingChatsJson.add(jsonEncode(message.data));
      await prefs.setStringList('pending_background_chats', pendingChatsJson);
    } catch (e) {
      debugPrint("Pre-emptive SharedPreferences cache error: $e");
    }

    final String? messageId = message.data['messageId'];
    if (messageId != null) {
      String? token = await StorageConfig.storage.read(key: 'auth_token');

      if (token != null && token.isNotEmpty) {
        try {
          await http
              .put(
                Uri.parse(
                    '${AppConfig.baseUrl}/api/chat/message/$messageId/delivered'),
                headers: {'auth-token': token},
              )
              .timeout(const Duration(seconds: 10));
        } catch (e) {
          debugPrint("Delivery receipt failed: $e");
        }
      }
    }
  }

  if (type == 'incoming_call' || type == 'call_offer' || type == 'video_call') {
    final String rawChannel = message.data['channelName']?.toString().trim() ?? '';
    if (!rawChannel.startsWith('call_')) {
      debugPrint("⚠️ Ignoring incoming call push without valid channelName.");
      return;
    }

    final String callKitId = callKitUuidFromChannel(rawChannel);
    final bool isVideo =
        message.data['isVideoCall']?.toString().toLowerCase() == 'true' ||
            type == 'video_call';
    final Map<String, dynamic> callExtra = <String, dynamic>{
      'channelName': rawChannel,
      'callerId': message.data['callerId']?.toString() ?? '',
      'callerName': message.data['callerName']?.toString() ?? 'Alumni User',
      'callerAvatar': message.data['callerAvatar']?.toString() ?? '',
      'isVideoCall': isVideo ? 'true' : 'false',
      'isGroupCall': message.data['isGroupCall']?.toString() ?? 'false',
      'groupId': message.data['groupId']?.toString() ?? '',
      'groupName': message.data['groupName']?.toString() ?? '',
      'receivedAt': DateTime.now().millisecondsSinceEpoch,
    };

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('pending_callkit_$callKitId', jsonEncode(callExtra));
    } catch (e) {
      debugPrint("Failed to cache CallKit payload: $e");
    }

    CallKitParams callKitParams = CallKitParams(
      id: callKitId,
      nameCaller: callExtra['callerName'],
      appName: 'ASCON Connect',
      avatar: callExtra['callerAvatar'],
      handle: isVideo ? 'Incoming Video Call' : 'Incoming Call',
      type: isVideo ? 1 : 0,
      missedCallNotification: const NotificationParams(
        showNotification: true,
        isShowCallback: false,
        subtitle: 'Missed call',
        callbackText: 'Call back',
      ),
      duration: 60000,
      extra: callExtra,
      android: const AndroidParams(
        isCustomNotification: true,
        isShowLogo: false,
        ringtonePath: 'system_ringtone_default',
        backgroundColor: '#0F3621',
        actionColor: '#4CAF50',
        textAccept: 'Accept', // ✅ Moved from root
        textDecline: 'Decline', // ✅ Moved from root
      ),
      ios: const IOSParams(
        iconName: 'CallKitIcon',
        handleType: 'generic',
        supportsVideo: true,
        maximumCallGroups: 2,
        maximumCallsPerCallGroup: 1,
        audioSessionMode: 'default',
        audioSessionActive: true,
        audioSessionPreferredSampleRate: 44100.0,
        audioSessionPreferredIOBufferDuration: 0.005,
        supportsDTMF: true,
        supportsHolding: true,
        supportsGrouping: false,
        supportsUngrouping: false,
        ringtonePath: 'system_ringtone_default',
      ),
    );

    await FlutterCallkitIncoming.showCallkitIncoming(callKitParams);
  } 
  else if (message.notification == null && message.data.isNotEmpty) {
    if (message.data['title'] == null && message.data['body'] == null && type != 'chat_message') {
      return; 
    }

    final FlutterLocalNotificationsPlugin localNotifications = FlutterLocalNotificationsPlugin();
    
    const AndroidInitializationSettings androidSettings = AndroidInitializationSettings('ic_notification');
    await localNotifications.initialize(
      const InitializationSettings(android: androidSettings),
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground, 
    );

    String title = message.data['title'] ?? "New Notification";
    String body = message.data['body'] ?? "You have a new update";
    String? imageUrl = message.data['image'] ?? message.data['profilePicture'];

    ByteArrayAndroidBitmap? largeIcon;
    StyleInformation? styleInfo;

    if (imageUrl != null &&
        imageUrl.isNotEmpty &&
        imageUrl.startsWith('http') &&
        !imageUrl.contains('default-user')) {
      try {
        final response = await http
            .get(Uri.parse(imageUrl))
            .timeout(const Duration(seconds: 5));
        if (response.statusCode == 200 &&
            response.bodyBytes.length <= 2 * 1024 * 1024) {
          largeIcon = ByteArrayAndroidBitmap(response.bodyBytes);

          if (type == 'chat_message') {
            styleInfo = BigTextStyleInformation(
              body,
              contentTitle: title,
              htmlFormatContentTitle: false,
              htmlFormatBigText: false,
            );
          } else {
            styleInfo = BigPictureStyleInformation(
              largeIcon,
              largeIcon: largeIcon,
              contentTitle: title,
              summaryText: body,
              htmlFormatContentTitle: false,
              htmlFormatSummaryText: false,
            );
          }
        }
      } catch (e) {
        debugPrint("Bg Image download failed: $e");
      }
    }

    if (styleInfo == null && type == 'chat_message') {
      styleInfo = BigTextStyleInformation(
        body,
        contentTitle: title,
        htmlFormatContentTitle: false,
        htmlFormatBigText: false,
      );
    }

    List<AndroidNotificationAction> actions = [];
    if (type == 'chat_message') {
      actions = [
        const AndroidNotificationAction(
          'REPLY_ACTION', 'Reply', allowGeneratedReplies: true, showsUserInterface: false, 
          inputs: [AndroidNotificationActionInput(label: 'Type a message...')]
        ),
        const AndroidNotificationAction('MARK_READ_ACTION', 'Mark as Read', showsUserInterface: false),
      ];
    }

    final AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      AppConfig.notificationChannelId,
      AppConfig.notificationChannelName,
      channelDescription: AppConfig.notificationChannelDesc,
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

    await localNotifications.show(
      _safeNotificationId(message),
      title,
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
}

void main() async {
  ErrorHandler.init();

  var defaultDebugPrint = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {
    if (message != null) {
      if (message.contains("GSI_LOGGER")) return;
      if (message.contains("access_token")) return;
      if (message.contains("auth-token")) return;
      if (message.contains("refreshToken")) return;
    }
    defaultDebugPrint(message, wrapWidth: wrapWidth);
  };

  await runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();

    usePathUrlStrategy();
    
    try {
      await dotenv.load(fileName: "env.txt");
    } catch (e) {
      debugPrint("⚠️ Failed to load env.txt: $e");
    }

    try {
      await Hive.initFlutter();
      await Hive.openBox('ascon_cache');
    } catch (e) {
      debugPrint("⚠️ Hive cache corrupted, resetting box: $e");
      try {
        await Hive.deleteBoxFromDisk('ascon_cache');
        await Hive.openBox('ascon_cache');
      } catch (retryErr) {
        debugPrint("⚠️ Hive recovery failed (running without disk cache): $retryErr");
      }
    }
    
    final prefs = await SharedPreferences.getInstance();
    final savedTheme = prefs.getString('app_theme_mode');
    if (savedTheme == 'dark') {
      themeNotifier.value = ThemeMode.dark;
    } else if (savedTheme == 'light') {
      themeNotifier.value = ThemeMode.light;
    }

    try {
      await prefs.setString('bg_api_url', AppConfig.baseUrl);
    } catch (e) {
      debugPrint("Failed to cache background API URL: $e");
    }
    
    final bool isMobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final bool isDesktop = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.macOS);

    if (kIsWeb || isMobile || isDesktop) {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
    }

    if (isMobile) {
      FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
    }

    final bool hasValidSession = await AuthService().isSessionValid();
    if (hasValidSession) {
      SocketService().initSocket();
    }

    runApp(UncontrolledProviderScope(
      container: providerContainer,
      child: const MyApp(),
    ));
  }, (error, stack) {
    debugPrint("🔴 Uncaught Zone Error: $error\n$stack");
    final bool isMobilePlatform = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    if (isMobilePlatform && Firebase.apps.isNotEmpty) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    }
  });
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  StreamSubscription? _callSubscription;
  StreamSubscription? _callKitSubscription;
  StreamSubscription? _fcmOpenSubscription;
  static bool _isNavigatingToCall = false;
  bool _wasBackgrounded = false;
  bool _isWebCallBannerOpen = false;
  String? _webBannerChannelName;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _listenForIncomingCalls();
    _listenForCallKitEvents();
    _setupInteractedMessage();
    _triggerColdStartSync();
    _checkActiveCallsOnColdStart();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _callSubscription?.cancel();
    _callKitSubscription?.cancel();
    _fcmOpenSubscription?.cancel();
    super.dispose();
  }

  Future<void> _ingestBackgroundMessages() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      List<String> pendingChatsJson =
          prefs.getStringList('pending_background_chats') ?? [];
      
      if (pendingChatsJson.isNotEmpty) {
        var chatBox = Hive.isBoxOpen('ascon_cache') 
            ? Hive.box('ascon_cache') 
            : await Hive.openBox('ascon_cache');
            
        final rawExisting =
            chatBox.get('pending_background_chats', defaultValue: []);
        final List<dynamic> existingChats =
            rawExisting is List ? List<dynamic>.from(rawExisting) : [];
        
        for (String jsonStr in pendingChatsJson) {
          existingChats.add(jsonDecode(jsonStr));
        }
        
        await chatBox.put('pending_background_chats', existingChats);
        await prefs.remove('pending_background_chats'); 
      }
    } catch (e) {
      debugPrint("Error ingesting background messages: $e");
    }
  }

  Future<_JsonMap> _extractCallKitExtra(
      dynamic rawExtra, String? callId) async {
    final Map<String, dynamic> merged = {};

    if (callId != null && callId.isNotEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.reload();
        final cached = prefs.getString('pending_callkit_$callId');
        if (cached != null && cached.isNotEmpty) {
          final decoded = jsonDecode(cached);
          if (decoded is Map) {
            merged.addAll(Map<String, dynamic>.from(decoded));
          }
        }
      } catch (_) {}
    }

    if (rawExtra is Map) {
      rawExtra.forEach((key, value) {
        if (key != null && value != null && value.toString().isNotEmpty) {
          merged[key.toString()] = value;
        }
      });
    } else if (rawExtra is String && rawExtra.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(rawExtra);
        if (decoded is Map) {
          decoded.forEach((key, value) {
            if (key != null && value != null && value.toString().isNotEmpty) {
              merged[key.toString()] = value;
            }
          });
        }
      } catch (_) {}
    }

    return merged;
  }

  Future<void> _clearCachedCallKitPayload(String? callId) async {
    if (callId == null || callId.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('pending_callkit_$callId');
    } catch (_) {}
  }

  Future<void> _checkActiveCallsOnColdStart() async {
    if (kIsWeb) return;
    try {
      final activeCalls = await FlutterCallkitIncoming.activeCalls();
      if (activeCalls.isEmpty) return;

      final dynamic call = activeCalls[0];
      final String? callId = (call is Map ? call['id'] : call.id)?.toString();
      final dynamic rawExtra = call is Map ? call['extra'] : call.extra;
      final Map<String, dynamic> data =
          await _extractCallKitExtra(rawExtra, callId);

      final String channelName = (data['channelName'] ?? '').toString().trim();
      if (!channelName.startsWith('call_')) {
        if (callId != null && callId.isNotEmpty) {
          await FlutterCallkitIncoming.endCall(callId).catchError((_) {});
        }
        return;
      }

      // Discard stale CallKit entries older than 75 seconds if not yet joined
      final int? receivedAtMs = int.tryParse(data['receivedAt']?.toString() ?? '');
      if (receivedAtMs != null &&
          DateTime.now().millisecondsSinceEpoch - receivedAtMs > 75000) {
        if (callId != null && callId.isNotEmpty) {
          await FlutterCallkitIncoming.endCall(callId).catchError((_) {});
          await _clearCachedCallKitPayload(callId);
        }
        return;
      }

      final dynamic callType = call is Map ? call['type'] : call.type;
      final dynamic rawAccepted =
          call is Map ? call['isAccepted'] : null;
      final bool wasAccepted = rawAccepted == true ||
          rawAccepted?.toString().toLowerCase() == 'true';

      final String callerName =
          (call is Map ? call['nameCaller'] : call.nameCaller)?.toString() ??
              data['callerName']?.toString() ??
              "Alumni User";
      final String? callAvatar =
          (call is Map ? call['avatar'] : call.avatar)?.toString();

      final bool isVideo = callType == 1 ||
          callType == '1' ||
          data['isVideoCall']?.toString().toLowerCase() == 'true';
      final bool isGroup =
          data['isGroupCall'] == 'true' || data['isGroupCall'] == true;
      final String callerId = (data['callerId'] ?? "").toString();
      final String callerAvatar =
          (data['callerAvatar'] ?? callAvatar ?? "").toString();
      final String? groupId = data['groupId']?.toString().isNotEmpty == true
          ? data['groupId'].toString()
          : null;

      if (!await AuthService().isSessionValid()) return;
      SocketService().initSocket();

      final currentPath =
          appRouter.routerDelegate.currentConfiguration.uri.path;

      if (currentPath.isEmpty || currentPath == '/') {
        pendingDeepLink = {
          'type': isVideo ? 'video_call' : 'incoming_call',
          'callerName': callerName,
          'callerId': callerId,
          'channelName': channelName,
          'callerAvatar': callerAvatar,
          'isGroupCall': isGroup,
          'isVideoCall': isVideo,
          'groupId': groupId,
          'autoAccept': wasAccepted,
        };
        return;
      }

      final currentRoute =
          appRouter.routerDelegate.currentConfiguration.uri.toString();
      if (_isNavigatingToCall ||
          currentRoute.contains('/call') ||
          CallService().hasOngoingOrRingingCall) {
        return;
      }
      _isNavigatingToCall = true;

      try {
        final userMap = await AuthService().getCachedUser();
        final currentUserName = userMap?['fullName'] ?? "Alumni User";
        final currentUserAvatar = userMap?['profilePicture'];

        appRouter.push('/call', extra: {
          'isGroupCall': isGroup,
          'isVideoCall': isVideo,
          'groupId': groupId,
          'remoteName': callerName,
          'remoteId': callerId,
          'channelName': channelName,
          'remoteAvatar': callerAvatar,
          'isIncoming': true,
          'autoAccept': wasAccepted,
          'currentUserName': currentUserName,
          'currentUserAvatar': currentUserAvatar,
        }).whenComplete(() => _isNavigatingToCall = false);
      } catch (e) {
        _isNavigatingToCall = false;
        debugPrint("Cold start call push error: $e");
      }
    } catch (e) {
      debugPrint("Cold start CallKit check failed: $e");
    }
  }

  Future<void> _triggerColdStartSync() async {
    await _ingestBackgroundMessages();

    if (await AuthService().isSessionValid()) {
      await NotificationService().init();
      AuthService().performGlobalSilentSync();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    // SocketService owns background pause/resume disconnect (with active-call protection).
    // MyApp only syncs background chats and state on resume.
    if (state == AppLifecycleState.paused) {
      _wasBackgrounded = true;
    } else if (state == AppLifecycleState.resumed && _wasBackgrounded) {
      _wasBackgrounded = false;
      _ingestBackgroundMessages();

      if (!CallService().hasOngoingOrRingingCall) {
        AuthService().isSessionValid().then((isValid) {
          if (isValid && !CallService().hasOngoingOrRingingCall) {
            AuthService().performGlobalSilentSync();
          }
        });
      }
    }
  }

  Future<void> _setupInteractedMessage() async {
    RemoteMessage? initialMessage =
        await FirebaseMessaging.instance.getInitialMessage();
    if (initialMessage != null) {
      _handleNotificationClick(initialMessage);
    }
    _fcmOpenSubscription =
        FirebaseMessaging.onMessageOpenedApp.listen(_handleNotificationClick);
  }

  void _handleNotificationClick(RemoteMessage message) {
    final currentPath = appRouter.routerDelegate.currentConfiguration.uri.path;

    if (currentPath.isEmpty || currentPath == '/') {
      pendingDeepLink = message.data;
    } else {
      _executeDeepLink(message.data);
    }
  }

  void _executeDeepLink(Map<String, dynamic> data) async {
    if (data['type'] == 'incoming_call' || data['type'] == 'video_call') {
      final currentRoute =
          appRouter.routerDelegate.currentConfiguration.uri.toString();
      if (_isNavigatingToCall || currentRoute.contains('/call')) return;
      _isNavigatingToCall = true;

      try {
        final userMap = await AuthService().getCachedUser();
        final currentUserName = userMap?['fullName'] ?? "Alumni User";
        final currentUserAvatar = userMap?['profilePicture'];

        WidgetsBinding.instance.addPostFrameCallback((_) {
          try {
            appRouter.push('/call', extra: {
              'isGroupCall':
                  data['isGroupCall'] == 'true' || data['isGroupCall'] == true,
              'isVideoCall':
                  data['isVideoCall'] == 'true' || data['isVideoCall'] == true,
              'groupId': data['groupId']?.toString(),
              'remoteName':
                  data['callerName'] ?? data['groupName'] ?? "Alumni User",
              'remoteId': data['callerId'] ?? "",
              'channelName': data['channelName'] ?? "",
              'remoteAvatar': data['callerAvatar'] ?? data['callerPic'],
              'isIncoming': true,
              'autoAccept': data['autoAccept'] == true,
              'currentUserName': currentUserName,
              'currentUserAvatar': currentUserAvatar,
            }).whenComplete(() => _isNavigatingToCall = false);
          } catch (e) {
            _isNavigatingToCall = false;
            debugPrint("Deep link call push error: $e");
          }
        });
      } catch (e) {
        _isNavigatingToCall = false;
        debugPrint("Deep link call error: $e");
      }
    } else {
      NotificationService().handleNavigation(data);
    }
  }

  void _listenForCallKitEvents() {
    if (kIsWeb) return;
    _callKitSubscription =
        FlutterCallkitIncoming.onEvent.listen((dynamic eventObj) async {
      if (eventObj == null) return;

      final String eventName = eventObj.event.toString();
      final Map<String, dynamic> data = eventObj.body is Map
          ? Map<String, dynamic>.from(eventObj.body as Map)
          : <String, dynamic>{};
      final String? callId = data['id']?.toString();

      if (eventName.contains('actionCallAccept')) {
        final extra = await _extractCallKitExtra(data['extra'], callId);
        final String channelName =
            (extra['channelName'] ?? '').toString().trim();

        if (!channelName.startsWith('call_')) {
          debugPrint("⚠️ CallKit accept ignored: missing valid channelName.");
          if (callId != null && callId.isNotEmpty) {
            await FlutterCallkitIncoming.endCall(callId).catchError((_) {});
          }
          return;
        }

        if (!await AuthService().isSessionValid()) {
          if (callId != null && callId.isNotEmpty) {
            await FlutterCallkitIncoming.endCall(callId).catchError((_) {});
          }
          return;
        }

        // Wake socket immediately in parallel with route transition
        SocketService().initSocket();

        final String callerId = (extra['callerId'] ?? '').toString();
        final String callerName = data['nameCaller']?.toString() ??
            extra['callerName']?.toString() ??
            "Alumni User";
        final String callerAvatar =
            (extra['callerAvatar'] ?? data['avatar'] ?? '').toString();
        final bool isGroup = extra['isGroupCall'] == 'true' ||
            extra['isGroupCall'] == true;
        final bool isVideo = data['type'] == 1 ||
            data['type'] == '1' ||
            extra['isVideoCall'] == 'true' ||
            extra['isVideoCall'] == true;
        final String? groupId =
            extra['groupId']?.toString().isNotEmpty == true
                ? extra['groupId'].toString()
                : null;

        final currentPath =
            appRouter.routerDelegate.currentConfiguration.uri.path;

        if (currentPath.isEmpty || currentPath == '/') {
          pendingDeepLink = {
            'type': isVideo ? 'video_call' : 'incoming_call',
            'callerName': callerName,
            'callerId': callerId,
            'channelName': channelName,
            'callerAvatar': callerAvatar,
            'isGroupCall': isGroup,
            'isVideoCall': isVideo,
            'groupId': groupId,
            'autoAccept': true,
          };
          return;
        }

        // Prevent duplicate /call push if cold-start pendingDeepLink already queued it
        pendingDeepLink = null;

        final currentRoute =
            appRouter.routerDelegate.currentConfiguration.uri.toString();
        if (_isNavigatingToCall ||
            currentRoute.contains('/call') ||
            CallService().hasOngoingOrRingingCall) {
          return;
        }
        _isNavigatingToCall = true;

        try {
          final userMap = await AuthService().getCachedUser();
          final currentUserName = userMap?['fullName'] ?? "Alumni User";
          final currentUserAvatar = userMap?['profilePicture'];

          appRouter.push('/call', extra: {
            'isGroupCall': isGroup,
            'isVideoCall': isVideo,
            'groupId': groupId,
            'remoteName': callerName,
            'remoteId': callerId,
            'channelName': channelName,
            'remoteAvatar': callerAvatar,
            'isIncoming': true,
            'autoAccept': true,
            'currentUserName': currentUserName,
            'currentUserAvatar': currentUserAvatar,
          }).whenComplete(() => _isNavigatingToCall = false);
        } catch (e) {
          _isNavigatingToCall = false;
          debugPrint("CallKit accept error: $e");
        }
      } else if (eventName.contains('actionCallDecline')) {
        final extra = await _extractCallKitExtra(data['extra'], callId);
        await _clearCachedCallKitPayload(callId);

        final String? callerId = extra['callerId']?.toString().trim();
        final String rawChannel =
            (extra['channelName'] ?? '').toString().trim();
        final String? validChannel =
            rawChannel.startsWith('call_') ? rawChannel : null;

        final socket = SocketService().socket;
        if (socket != null && socket.connected) {
          socket.emit('reject_call', {
            if (callerId != null && callerId.isNotEmpty)
              'targetUserId': callerId,
            if (validChannel != null) 'channelName': validChannel,
            'reason': 'declined',
          });
        } else if (validChannel != null ||
            (callerId != null && callerId.isNotEmpty)) {
          // Backgrounded/locked fallback: notify caller immediately via REST
          ApiClient().post('/api/calls/decline', {
            if (validChannel != null) 'channelName': validChannel,
            if (callerId != null && callerId.isNotEmpty)
              'targetUserId': callerId,
            'reason': 'declined',
          }).catchError((e) {
            debugPrint("REST decline fallback failed: $e");
            return <String, dynamic>{};
          });
        }
      } else if (eventName.contains('actionCallEnded') ||
          eventName.contains('actionCallTimeout')) {
        await _clearCachedCallKitPayload(callId);
      }
    });
  }

  void _listenForIncomingCalls() {
    _callSubscription = SocketService().callEvents.listen((event) async {
      if (kIsWeb && event['type'] == 'ended' && _isWebCallBannerOpen) {
        final endedChannel = event['data'] is Map
            ? event['data']['channelName']?.toString()
            : null;
        if (endedChannel == null || endedChannel == _webBannerChannelName) {
          final ctx = navigatorKey.currentContext;
          if (ctx != null &&
              ctx.mounted &&
              Navigator.of(ctx, rootNavigator: true).canPop()) {
            Navigator.of(ctx, rootNavigator: true).pop();
          }
        }
        return;
      }

      if (event['type'] == 'incoming') {
        final data = event['data'];
        
        bool isGroup = data['callerData']?['isGroupCall'] ?? false;
        String displayRemoteName = isGroup 
            ? (data['callerData']?['groupName'] ?? "Group Call") 
            : (data['callerData']?['callerName'] ?? "Alumni User");

        final currentPath = appRouter.routerDelegate.currentConfiguration.uri.path;
        
        final isBlockedScreen = currentPath.isEmpty ||
            currentPath == '/' ||
            currentPath == '/login' ||
            currentPath == '/landing' ||
            currentPath == '/update' ||
            currentPath == '/notification_permission' ||
            currentPath.startsWith('/reset-password');
        final isAlreadyInCall = currentPath == '/call' ||
            CallService().isJoined ||
            CallService().isCallActive;

        if (isAlreadyInCall) {
          SocketService().socket?.emit('reject_call', {
            'targetUserId': data['callerId'],
            if (data['channelName'] != null) 'channelName': data['channelName'],
            'reason': 'user_busy',
          });
          return;
        }

        if (!isBlockedScreen) {
          if (!kIsWeb) {
            if (_isNavigatingToCall) return;
            _isNavigatingToCall = true;
          }

          try {
            final userMap = await AuthService().getCachedUser();
            final currentUserName = userMap?['fullName'] ?? "Alumni User";
            final currentUserAvatar = userMap?['profilePicture'];

            final callArgs = {
              'isGroupCall': isGroup,
              'isVideoCall': data['callerData']?['isVideoCall'] ?? false,
              'groupId': data['callerData']?['groupId']?.toString(),
              'remoteName': displayRemoteName,
              'remoteId': data['callerId'] ?? "",
              'channelName': data['channelName'] ?? "",
              'remoteAvatar': data['callerData']?['callerAvatar'],
              'isIncoming': true,
              'currentUserName': currentUserName,
              'currentUserAvatar': currentUserAvatar,
            };

            if (kIsWeb) {
              _showWebCallBanner(callArgs);
            } else {
              appRouter
                  .push('/call', extra: callArgs)
                  .whenComplete(() => _isNavigatingToCall = false);
            }
          } catch (e) {
            _isNavigatingToCall = false;
            debugPrint("Incoming call navigation error: $e");
          }
        }
      }
    });
  }

  void _showWebCallBanner(Map<String, dynamic> callArgs) {
    if (_isWebCallBannerOpen) return;
    final context = navigatorKey.currentContext;
    if (context == null) return;

    _isWebCallBannerOpen = true;
    _webBannerChannelName = callArgs['channelName']?.toString();

    showGeneralDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black45,
      transitionDuration: const Duration(milliseconds: 400),
      pageBuilder: (context, anim1, anim2) {
        final screenWidth = MediaQuery.of(context).size.width;
        final isSmallScreen = screenWidth < 400;

        return Align(
          alignment: Alignment.topCenter,
          child: SafeArea(
            child: Material(
              color: Colors.transparent,
              child: Container(
                margin: EdgeInsets.only(top: 16, left: isSmallScreen ? 8 : 16, right: isSmallScreen ? 8 : 16),
                padding: EdgeInsets.all(isSmallScreen ? 12 : 16),
                constraints: const BoxConstraints(maxWidth: 500),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2), 
                      blurRadius: 20, 
                      offset: const Offset(0, 10)
                    )
                  ]
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: isSmallScreen ? 20 : 26,
                      backgroundColor: Colors.grey[200],
                      backgroundImage: (callArgs['remoteAvatar'] != null && callArgs['remoteAvatar'].toString().isNotEmpty && !callArgs['remoteAvatar'].toString().contains('default-user')) 
                          ? NetworkImage(callArgs['remoteAvatar']) 
                          : null,
                      child: (callArgs['remoteAvatar'] == null || callArgs['remoteAvatar'].toString().isEmpty || callArgs['remoteAvatar'].toString().contains('default-user')) 
                          ? Icon(Icons.person, color: Colors.grey[600], size: isSmallScreen ? 20 : 28) 
                          : null,
                    ),
                    SizedBox(width: isSmallScreen ? 10 : 16),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            callArgs['remoteName'], 
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: isSmallScreen ? 14 : 17),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          SizedBox(height: isSmallScreen ? 2 : 4),
                          Text(
                            callArgs['isVideoCall'] ? "Incoming Video Call..." : "Incoming Voice Call...", 
                            style: TextStyle(color: Theme.of(context).primaryColor, fontSize: isSmallScreen ? 11 : 13, fontWeight: FontWeight.w600),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: isSmallScreen ? 6 : 8),
                    GestureDetector(
                      onTap: () {
                        Navigator.pop(context);
                        SocketService().socket?.emit('reject_call', {
                          'targetUserId': callArgs['remoteId'],
                          if (callArgs['channelName'] != null)
                            'channelName': callArgs['channelName'],
                          'reason': 'declined',
                        });
                      },
                      child: Container(
                        padding: EdgeInsets.all(isSmallScreen ? 10 : 14),
                        decoration: const BoxDecoration(color: Colors.redAccent, shape: BoxShape.circle),
                        child: Icon(Icons.call_end, color: Colors.white, size: isSmallScreen ? 18 : 22),
                      ),
                    ),
                    SizedBox(width: isSmallScreen ? 8 : 12),
                    GestureDetector(
                      onTap: () {
                        Navigator.pop(context);
                        appRouter.push('/call', extra: {
                          ...callArgs,
                          'autoAccept': true,
                        });
                      },
                      child: Container(
                        padding: EdgeInsets.all(isSmallScreen ? 10 : 14),
                        decoration: const BoxDecoration(color: Color(0xFF4CAF50), shape: BoxShape.circle),
                        child: Icon(callArgs['isVideoCall'] ? Icons.videocam : Icons.call, color: Colors.white, size: isSmallScreen ? 18 : 22),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (context, anim1, anim2, child) {
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, -1), 
            end: Offset.zero
          ).animate(CurvedAnimation(parent: anim1, curve: Curves.easeOutBack)),
          child: child,
        );
      },
    ).whenComplete(() {
      _isWebCallBannerOpen = false;
      _webBannerChannelName = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (context, currentMode, _) {
        return MaterialApp.router(
          routerConfig: appRouter, 
          title: 'ASCON Alumni',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: currentMode,
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            final double baseScale = mq.textScaler.scale(1.0);
            final double effectiveScale = kIsWeb
                ? (baseScale * 0.90).clamp(0.85, 1.08)
                : baseScale.clamp(0.9, 1.2);
            return MediaQuery(
              data: mq.copyWith(
                textScaler: TextScaler.linear(effectiveScale),
              ),
              child: WebDownloadBanner(
                child: child ?? const SizedBox.shrink(),
              ),
            );
          },
        );
      },
    );
  }
}