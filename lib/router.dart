// lib/router.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'; 
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:http/http.dart' as http;

import 'config.dart'; // Ensure this points to where AppConfig.baseUrl is stored

// Screens
import 'screens/alumni_detail_screen.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart'; 
import 'screens/events_screen.dart';
import 'screens/updates_screen.dart';
import 'screens/directory_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/chat_list_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/group_info_screen.dart';
import 'screens/about_screen.dart';
import 'screens/notification_permission_screen.dart';
import 'screens/call_screen.dart';
import 'screens/notifications_screen.dart';
import 'screens/event_detail_screen.dart';
import 'screens/programme_detail_screen.dart';
import 'screens/update_screen.dart';

// Web Screens
import 'screens/web_pages/landing_screen.dart';
import 'screens/web_pages/reset_password_screen.dart';

// Services
import 'main.dart' show pendingDeepLink;
import 'services/auth_service.dart';
import 'services/notification_service.dart';
import 'utils/call_utils.dart';

// Global Keys used for Context-less Navigation
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<NavigatorState> homeNavKey = GlobalKey<NavigatorState>();
final GlobalKey<NavigatorState> chatNavKey = GlobalKey<NavigatorState>();
final GlobalKey<NavigatorState> updatesNavKey = GlobalKey<NavigatorState>();
final GlobalKey<NavigatorState> directoryNavKey = GlobalKey<NavigatorState>();
final GlobalKey<NavigatorState> profileNavKey = GlobalKey<NavigatorState>();

// ✅ HELPER: Compares current version against the required minimum version
bool isUpdateRequired(String currentVersion, String minRequiredVersion) {
  try {
    List<int> parseSemver(String v) => v
        .split(RegExp(r'[-+]'))
        .first
        .split('.')
        .map((e) => int.tryParse(e.trim()) ?? 0)
        .toList();

    final currentParts = parseSemver(currentVersion);
    final minParts = parseSemver(minRequiredVersion);

    for (int i = 0; i < minParts.length; i++) {
      int currentPart = i < currentParts.length ? currentParts[i] : 0;
      if (currentPart < minParts[i]) return true;
      if (currentPart > minParts[i]) return false;
    }
  } catch (e) {
    debugPrint("Version parsing error: $e");
    return false;
  }
  return false;
}

bool _isPublicPath(String path) {
  final normalized =
      path.length > 1 && path.endsWith('/') ? path.substring(0, path.length - 1) : path;
  return normalized == '/' ||
      normalized == '/landing' ||
      normalized == '/login' ||
      normalized == '/update' ||
      normalized == '/notification_permission' ||
      normalized == '/reset-password';
}

bool _handledLegacyWebFragment = false;

final GoRouter appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/',
  redirect: (context, state) async {
    if (kIsWeb && !_handledLegacyWebFragment) {
      final String fragment = Uri.base.fragment;
      if (fragment.startsWith('/')) {
        _handledLegacyWebFragment = true;
        if (state.uri.path == '/' || state.uri.path == '/landing') {
          return fragment;
        }
      }
    }

    if (!_isPublicPath(state.uri.path)) {
      final valid = await AuthService().isSessionValid();
      if (!valid) {
        final segments = state.uri.pathSegments;
        if (segments.length == 2 && segments[1].isNotEmpty) {
          final String first = segments[0];
          final String targetId = segments[1];
          if (first == 'events') {
            pendingDeepLink = {'route': 'event_detail', 'id': targetId};
            return '/login';
          } else if (first == 'programmes') {
            pendingDeepLink = {'route': 'programme_detail', 'id': targetId};
            return '/login';
          } else if (first == 'alumni') {
            pendingDeepLink = {'route': 'alumni_detail', 'userId': targetId};
            return '/login';
          }
        } else if (state.uri.path == '/updates') {
          pendingDeepLink = {'route': 'updates'};
          return '/login';
        }
        return kIsWeb ? '/landing' : '/login';
      }
    }
    return null;
  },

  routes: [
    GoRoute(
      path: '/landing',
      builder: (context, state) => const LandingScreen(),
    ),
    GoRoute(
      path: '/reset-password',
      builder: (context, state) {
        final token = state.uri.queryParameters['token'];
        return ResetPasswordScreen(token: token);
      },
    ),

    GoRoute(
      path: '/',
      builder: (context, state) => const _SplashGateScreen(),
    ),

    GoRoute(
      path: '/update',
      builder: (context, state) {
        final storeUrl = state.extra as String? ??
            "https://play.google.com/store/apps/details?id=com.ascon.app";
        return UpdateScreen(playStoreUrl: storeUrl);
      },
    ),

    GoRoute(
      path: '/notification_permission',
      builder: (context, state) {
        if (state.extra is Map) {
          final map = Map<String, dynamic>.from(state.extra as Map);
          return NotificationPermissionScreen(
            nextPath: map['nextPath']?.toString() ?? '/login',
            pendingNavigation: map['pendingNavigation'] is Map
                ? Map<String, dynamic>.from(map['pendingNavigation'] as Map)
                : null,
          );
        }
        final nextPath = state.extra as String? ?? '/login';
        return NotificationPermissionScreen(nextPath: nextPath);
      },
    ),

    GoRoute(
      path: '/login',
      builder: (context, state) {
        Map<String, dynamic>? pendingNav = state.extra is Map
            ? Map<String, dynamic>.from(state.extra as Map)
            : null;
        if (pendingNav == null && pendingDeepLink != null) {
          pendingNav = Map<String, dynamic>.from(pendingDeepLink!);
          pendingDeepLink = null;
        }
        return LoginScreen(pendingNavigation: pendingNav);
      },
    ),

    GoRoute(
      path: '/notifications',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const NotificationsScreen(),
    ),

    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return HomeScreen(navigationShell: navigationShell);
      },
      branches: [
        StatefulShellBranch(
          navigatorKey: homeNavKey, 
          routes: [
            GoRoute(
              path: '/home',
              builder: (context, state) => const DashboardView(),
            ),
          ],
        ),
        StatefulShellBranch(
          navigatorKey: chatNavKey,
          routes: [
            GoRoute(
              path: '/chat',
              builder: (context, state) => const ChatListScreen(), 
            ),
          ],
        ),
        StatefulShellBranch(
          navigatorKey: updatesNavKey, 
          routes: [
            GoRoute(
              path: '/updates',
              builder: (context, state) => const UpdatesScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          navigatorKey: directoryNavKey, 
          routes: [
            GoRoute(
              path: '/directory',
              builder: (context, state) => const DirectoryScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          navigatorKey: profileNavKey, 
          routes: [
            GoRoute(
              path: '/profile',
              builder: (context, state) {
                final name = state.extra as String?;
                return ProfileScreen(userName: name);
              },
            ),
          ],
        ),
      ],
    ),

    GoRoute(
      path: '/events',
      parentNavigatorKey: rootNavigatorKey, 
      builder: (context, state) => const EventsScreen(),
    ),

    GoRoute(
      path: '/events/:id',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) {
        final String id = state.pathParameters['id'] ?? '';
        if (id.isEmpty) return const EventsScreen();
        return EventDetailScreen(
          eventData: {'_id': id, 'title': 'Loading...'},
        );
      },
    ),

    GoRoute(
      path: '/programmes/:id',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) {
        final String id = state.pathParameters['id'] ?? '';
        if (id.isEmpty) return const EventsScreen();
        return ProgrammeDetailScreen(
          programme: {'_id': id, 'title': 'Loading...'},
        );
      },
    ),

    GoRoute(
      path: '/alumni/:id',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) {
        final String id = state.pathParameters['id'] ?? '';
        if (id.isEmpty) return const DirectoryScreen();
        return AlumniDetailScreen(
          alumniData: {'_id': id, 'userId': id, 'fullName': 'Alumni'},
        );
      },
    ),
    
    GoRoute(
      path: '/chat_detail',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) {
        final args = state.extra is Map
            ? Map<String, dynamic>.from(state.extra as Map)
            : null;
        if (args == null || args['receiverId'] == null) {
          return const ChatListScreen();
        }
        return ChatScreen(
          conversationId: args['conversationId']?.toString(),
          receiverId: args['receiverId'].toString(),
          receiverName: args['receiverName']?.toString() ?? 'Alumni Member',
          receiverProfilePic: args['receiverProfilePic']?.toString(),
          isOnline: args['isOnline'] == true,
          lastSeen: args['lastSeen']?.toString(),
          isGroup: args['isGroup'] == true,
          groupId: args['groupId']?.toString(),
        );
      },
    ),

    GoRoute(
      path: '/group_info',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) {
        final args = state.extra is Map
            ? Map<String, dynamic>.from(state.extra as Map)
            : null;
        final String groupId = args?['groupId']?.toString() ?? '';
        if (groupId.isEmpty) return const ChatListScreen();
        return GroupInfoScreen(
          groupId: groupId,
          groupName: args?['groupName']?.toString() ?? 'Group',
        );
      },
    ),

    GoRoute(
      path: '/about',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const AboutScreen(),
    ),

    GoRoute(
      path: '/call',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) {
        final args = state.extra is Map
            ? Map<String, dynamic>.from(state.extra as Map)
            : null;
        if (args == null) return const ChatListScreen();
        final List<String>? targetIds = args['targetIds'] is List
            ? (args['targetIds'] as List).map((e) => e.toString()).toList()
            : null;
        return CallScreen(
          isGroupCall: args['isGroupCall'] == true,
          isVideoCall: args['isVideoCall'] == true,
          groupId: args['groupId']?.toString(),
          targetIds: targetIds,
          remoteName: args['remoteName']?.toString() ?? "Unknown",
          remoteId: args['remoteId']?.toString(),
          channelName: args['channelName']?.toString() ??
              generateCallChannelName(
                groupId: args['isGroupCall'] == true
                    ? args['groupId']?.toString()
                    : null,
              ),
          remoteAvatar: args['remoteAvatar']?.toString(),
          isIncoming: args['isIncoming'] == true,
          autoAccept: args['autoAccept'] == true,
          currentUserName: args['currentUserName']?.toString(),
          currentUserAvatar: args['currentUserAvatar']?.toString(),
        );
      },
    ),

    GoRoute(
      path: '/event_detail',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) {
        final args = state.extra is Map
            ? Map<String, dynamic>.from(state.extra as Map)
            : null;
        if (args == null || args['eventData'] is! Map) {
          return const EventsScreen();
        }
        return EventDetailScreen(
          eventData: Map<String, dynamic>.from(args['eventData'] as Map),
        );
      },
    ),

    GoRoute(
      path: '/programme_detail',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) {
        final args = state.extra is Map
            ? Map<String, dynamic>.from(state.extra as Map)
            : null;
        if (args == null || args['programme'] is! Map) {
          return const EventsScreen();
        }
        return ProgrammeDetailScreen(
          programme: Map<String, dynamic>.from(args['programme'] as Map),
        );
      },
    ),

    GoRoute(
      path: '/alumni_detail',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) {
        final args = state.extra is Map
            ? Map<String, dynamic>.from(state.extra as Map)
            : <String, dynamic>{};

        if (args['alumniData'] is Map) {
          return AlumniDetailScreen(
            alumniData: Map<String, dynamic>.from(args['alumniData'] as Map),
          );
        }

        final String profileId = args['profileId']?.toString().trim() ?? '';
        final String userId =
            (args['userId'] ?? args['id'] ?? '').toString().trim();
        if (profileId.isEmpty && userId.isEmpty) {
          return const DirectoryScreen();
        }
        final String fullName = args['fullName']?.toString() ?? 'Alumni';

        final Map<String, dynamic> reconstructedData = {
          '_id': profileId.isNotEmpty ? profileId : userId,
          'userId': userId.isNotEmpty ? userId : profileId,
          'fullName': fullName,
        };

        return AlumniDetailScreen(alumniData: reconstructedData);
      },
    ),
  ],
);

class _SplashGateScreen extends StatefulWidget {
  const _SplashGateScreen();

  @override
  State<_SplashGateScreen> createState() => _SplashGateScreenState();
}

class _SplashGateScreenState extends State<_SplashGateScreen> {
  @override
  void initState() {
    super.initState();
    _resolveStartRoute();
  }

  Future<bool> _checkForceUpdate() async {
    if (kIsWeb) return false;
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      final response = await http
          .get(Uri.parse('${AppConfig.baseUrl}/api/config/version'))
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final minVersion = data['min_version']?.toString();
        if (minVersion != null && minVersion.isNotEmpty) {
          return isUpdateRequired(packageInfo.version, minVersion);
        }
      }
    } catch (e) {
      debugPrint("App version check failed: $e");
    }
    return false;
  }

  void _runBackgroundVersionCheck() {
    _checkForceUpdate().then((needsUpdate) {
      if (!needsUpdate) return;
      final currentPath =
          appRouter.routerDelegate.currentConfiguration.uri.path;
      if (currentPath.startsWith('/call')) return;
      final storeUrl = defaultTargetPlatform == TargetPlatform.iOS
          ? "https://asconalumni.org"
          : "https://play.google.com/store/apps/details?id=com.ascon.app";
      appRouter.go('/update', extra: storeUrl);
    });
  }

  Future<void> _resolveStartRoute() async {
    // Run version check asynchronously so offline or cold-start launches never stall on splash
    _runBackgroundVersionCheck();

    final results = await Future.wait<dynamic>([
      AuthService().isSessionValid(),
      SharedPreferences.getInstance(),
    ]);

    final bool sessionValid = results[0] as bool;
    final prefs = results[1] as SharedPreferences;
    final hasSeen = prefs.getBool('has_seen_notification_prompt') ?? false;

    if (!mounted) return;

    if (sessionValid) {
      context.go('/home');

      if (pendingDeepLink != null) {
        final deepLink = Map<String, dynamic>.from(pendingDeepLink!);
        pendingDeepLink = null;
        Future.delayed(const Duration(milliseconds: 500), () {
          NotificationService().handleNavigation(deepLink);
        });
      }
    } else if (kIsWeb) {
      context.go('/landing');
    } else if (!hasSeen) {
      final deferredLink = pendingDeepLink;
      pendingDeepLink = null;
      context.go('/notification_permission', extra: {
        'nextPath': '/login',
        if (deferredLink != null) 'pendingNavigation': deferredLink,
      });
    } else {
      context.go('/login', extra: pendingDeepLink);
      pendingDeepLink = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/logo.png',
              width: 84,
              height: 84,
              errorBuilder: (_, __, ___) => const SizedBox(height: 84),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: Theme.of(context).primaryColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}