import 'dart:convert';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hive/hive.dart';
import 'package:jwt_decoder/jwt_decoder.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import '../config.dart';
import '../config/storage_config.dart';
import '../main.dart';
import '../router.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'api_client.dart';
import 'call_service.dart';
import 'notification_service.dart';
import 'socket_service.dart';

import '../viewmodels/chat_view_model.dart';
import '../viewmodels/directory_view_model.dart';
import '../viewmodels/events_view_model.dart';
import '../viewmodels/profile_view_model.dart';
import '../viewmodels/dashboard_view_model.dart';
import '../viewmodels/updates_view_model.dart';
import '../viewmodels/badge_view_model.dart';

typedef AuthUserMap = Map<String, dynamic>;
typedef BiometricCredsMap = Map<String, String>;

class AuthService {
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;

  final ApiClient _api = ApiClient();
  static String? _tokenCache;
  final _secureStorage = StorageConfig.storage;

  static GoogleSignIn? _googleSignIn;
  static GoogleSignIn get googleSignIn => _googleSignIn ??= GoogleSignIn(
        clientId: kIsWeb ? AppConfig.googleWebClientId : null,
        serverClientId: kIsWeb ? null : AppConfig.googleWebClientId,
        scopes: ['email', 'profile'],
      );

  bool _isRefreshing = false;
  bool _isLoggingOut = false;
  int _sessionEpoch = 0;
  Completer<String?>? _refreshCompleter;
  Future<List<dynamic>>? _programmesInFlight;

  bool _isJwtExpiredOrMalformed(String token) {
    try {
      return JwtDecoder.isExpired(token) ||
          JwtDecoder.getRemainingTime(token).inSeconds < 60;
    } catch (_) {
      return true;
    }
  }

  AuthService._internal() {
    _api.onTokenRefresh = _performSilentRefresh;
  }

  void performGlobalSilentSync() {
    try {
      providerContainer.read(chatProvider.notifier).loadConversations();
      providerContainer.read(badgeProvider.notifier).refreshBadges();
      providerContainer.read(directoryProvider.notifier).loadDirectory();
      providerContainer.read(eventsProvider.notifier).loadEvents(silent: true);
      providerContainer.read(updatesProvider.notifier).loadData(silent: true);
      providerContainer.read(profileProvider.notifier).loadProfile(isRefresh: true);
      providerContainer.read(dashboardProvider.notifier).loadData(isRefresh: true);
      
      SocketService().announcePresence();
    } catch (e) {
      debugPrint("⚠️ Silent Sync Error: $e");
    }
  }

  Future<bool> get isAdmin async {
    try {
      final userMap = await getCachedUser();
      return userMap?['isAdmin'] == true;
    } catch (e) {
      return false;
    }
  }

  Future<bool> get canEdit async {
    try {
      final userMap = await getCachedUser();
      return userMap?['isAdmin'] == true && userMap?['canEdit'] == true;
    } catch (e) {
      return false;
    }
  }

  Future<String?> get currentUserId async {
    try {
      final userMap = await getCachedUser();
      final String? cachedId =
          (userMap?['id'] ?? userMap?['_id'])?.toString().trim();
      if (cachedId != null && cachedId.isNotEmpty) return cachedId;

      final String? storedId =
          (await _secureStorage.read(key: 'userId'))?.trim();
      if (storedId != null && storedId.isNotEmpty) return storedId;

      final String? token =
          _tokenCache ?? await _secureStorage.read(key: 'auth_token');
      if (token != null && token.isNotEmpty) {
        final decoded = JwtDecoder.decode(token);
        final String? jwtId = decoded['_id']?.toString().trim();
        if (jwtId != null && jwtId.isNotEmpty) return jwtId;
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  Future<void> enableBiometrics(String email, String password) async {
    await _secureStorage.write(key: 'use_biometrics', value: 'true');
    await _secureStorage.write(key: 'bio_email', value: email);
    await _secureStorage.write(key: 'bio_password', value: password);
  }

  Future<void> disableBiometrics() async {
    try {
      await _secureStorage.delete(key: 'use_biometrics');
      await _secureStorage.delete(key: 'bio_email');
      await _secureStorage.delete(key: 'bio_password');
    } catch (e) {
      debugPrint("⚠️ Failed to disable biometrics: $e");
    }
  }

  Future<BiometricCredsMap?> getBiometricCredentials() async {
    try {
      final String? email = await _secureStorage.read(key: 'bio_email');
      final String? password = await _secureStorage.read(key: 'bio_password');
      if (email != null && password != null) {
        return {'email': email, 'password': password};
      }
    } catch (e) {
      debugPrint("⚠️ Failed to read biometric credentials: $e");
    }
    return null;
  }

  Future<bool> isBiometricEnabled() async {
    try {
      final String? enabled = await _secureStorage.read(key: 'use_biometrics');
      return enabled == 'true';
    } catch (e) {
      debugPrint("⚠️ Failed to read biometric flag: $e");
      return false;
    }
  }

  Future<String?> _getFcmToken() async {
    try {
      if (kIsWeb) {
        final bool supported = await FirebaseMessaging.instance.isSupported();
        if (!supported) return null;
        final String? vapidKey = dotenv.env['FIREBASE_VAPID_KEY'];
        if (vapidKey == null || vapidKey.isEmpty) return null;
        return await FirebaseMessaging.instance.getToken(vapidKey: vapidKey);
      } else {
        return await FirebaseMessaging.instance.getToken();
      }
    } catch (e) {
      return null;
    }
  }

  Future<Map<String, dynamic>> login(String email, String password) async {
    try {
      final String? fcmToken = await _getFcmToken();
      final result = await _api.post('/api/auth/login', {
        'email': email,
        'password': password,
        'fcmToken': fcmToken ?? "",
      }, requiresAuth: false);

      if (result['success']) {
        final data = result['data'];
        await _saveUserSession(data['token'], data['user'],
            refreshToken: data['refreshToken']);

        // Keep stored biometric credentials updated if enabled for this account
        if (await isBiometricEnabled()) {
          final stored = await getBiometricCredentials();
          final storedEmail = stored?['email']?.toLowerCase().trim();
          if (storedEmail == email.toLowerCase().trim()) {
            await enableBiometrics(email, password);
          }
        }

        await NotificationService().init();
        await NotificationService().syncToken(retry: true);
      }
      return result;
    } catch (e) {
      return {'success': false, 'message': _cleanError(e)};
    }
  }

  Future<Map<String, dynamic>> register({
    required String fullName,
    required String email,
    required String password,
    required String programmeTitle,
    required String yearOfAttendance,
    String? customProgramme,
    String? jobTitle,
    String? organization,
    String? bio,
    String? googleToken,
    Uint8List? profileImageBytes, 
    String? profileImageName,     
  }) async {
    try {
      final String? fcmToken = await _getFcmToken();
      
      var uri = Uri.parse('${AppConfig.baseUrl}/api/auth/register');
      var request = http.MultipartRequest('POST', uri);

      request.fields['fullName'] = fullName;
      request.fields['email'] = email;
      request.fields['password'] = password;
      request.fields['programmeTitle'] = programmeTitle;
      request.fields['yearOfAttendance'] = yearOfAttendance;
      request.fields['customProgramme'] = customProgramme ?? "";
      request.fields['jobTitle'] = jobTitle ?? "";
      request.fields['organization'] = organization ?? "";
      request.fields['bio'] = bio ?? "";
      
      if (googleToken != null) request.fields['googleToken'] = googleToken;
      if (fcmToken != null) request.fields['fcmToken'] = fcmToken;

      if (profileImageBytes != null && profileImageName != null) {
        final lowerName = profileImageName.toLowerCase();
        String mimeType = 'image/jpeg';
        if (lowerName.endsWith('.png')) {
          mimeType = 'image/png';
        } else if (lowerName.endsWith('.webp')) {
          mimeType = 'image/webp';
        }
        request.files.add(
          http.MultipartFile.fromBytes(
            'profilePicture',
            profileImageBytes,
            filename: profileImageName,
            contentType: MediaType.parse(mimeType),
          ),
        );
      }

      var streamedResponse = await request.send().timeout(AppConfig.apiTimeout);
      var response = await http.Response.fromStream(streamedResponse)
          .timeout(AppConfig.apiTimeout);

      dynamic resultBody = {};
      try {
        if (response.body.isNotEmpty) {
          resultBody = jsonDecode(response.body);
        }
      } catch (_) {
        resultBody = {'message': 'Unexpected server response (${response.statusCode})'};
      }
      bool isSuccess = response.statusCode >= 200 && response.statusCode < 300;

      final String errorMsg =
          (resultBody is Map && resultBody['message'] != null)
              ? resultBody['message'].toString()
              : 'Registration failed (${response.statusCode})';

      Map<String, dynamic> formattedResult = {
        'success': isSuccess,
        if (isSuccess) 'data': resultBody,
        if (!isSuccess) 'message': errorMsg,
      };

      if (formattedResult['success'] && formattedResult['data']['token'] != null) {
        final data = formattedResult['data'];
        await _saveUserSession(data['token'], data['user'] ?? {}, refreshToken: data['refreshToken']);
        await NotificationService().init();
        await NotificationService().syncToken(retry: true);
      }
      
      return formattedResult;

    } catch (e) {
      return {'success': false, 'message': _cleanError(e)};
    }
  }

  Future<Map<String, dynamic>> googleLogin(
    String? idToken, {
    bool triggerSync = true,
  }) async {
    try {
      String? tokenToSend = idToken;

      if (tokenToSend == null && !kIsWeb) {
        try {
          final GoogleSignInAccount? googleUser = await googleSignIn.signIn();
          if (googleUser == null) return {'success': false, 'message': 'Sign in cancelled'};
          final GoogleSignInAuthentication googleAuth = await googleUser.authentication;
          tokenToSend = googleAuth.idToken ?? googleAuth.accessToken;
        } catch (e) {
          return {'success': false, 'message': 'Google Sign-In failed'};
        }
      }

      if (tokenToSend == null) return {'success': false, 'message': 'No Google Token'};

      final String? fcmToken = await _getFcmToken();
      final result = await _api.post('/api/auth/google', {
        'token': tokenToSend,
        'fcmToken': fcmToken ?? "",
      }, requiresAuth: false);

      if (result['success']) {
        final data = result['data'];
        await _saveUserSession(
          data['token'],
          data['user'],
          refreshToken: data['refreshToken'],
          triggerSync: triggerSync,
        );
        if (triggerSync) {
          await NotificationService().init();
          await NotificationService().syncToken(retry: true);
        }
      }
      return result;
    } catch (e) {
      return {'success': false, 'message': _cleanError(e)};
    }
  }

  Future<Map<String, dynamic>> forgotPassword(String email) async {
    try {
      return await _api.post('/api/auth/forgot-password', {'email': email}, requiresAuth: false);
    } catch (e) {
      return {'success': false, 'message': _cleanError(e)};
    }
  }

  Future<List<dynamic>> getProgrammes({bool throwOnError = false}) async {
    Future<List<dynamic>> fetchFresh() async {
      final result = await _api.get('/api/admin/programmes');
      if (result['success']) {
        final data = result['data'];
        return (data is Map && data.containsKey('programmes'))
            ? List<dynamic>.from(data['programmes'] as List)
            : (data is List ? List<dynamic>.from(data) : <dynamic>[]);
      }
      throw Exception("Failed to load programmes");
    }

    try {
      _programmesInFlight ??=
          fetchFresh().whenComplete(() => _programmesInFlight = null);
      return await _programmesInFlight!;
    } catch (e) {
      if (throwOnError) rethrow;
      return [];
    }
  }

  Future<void> markWelcomeSeen() async {
    try {
      await _api.put('/api/profile/welcome-seen', {});
      
      final userMap = await getCachedUser();
      if (userMap != null) {
        userMap['hasSeenWelcome'] = true;
        await _secureStorage.write(key: 'cached_user', value: jsonEncode(userMap));
      }
    } catch (e) {
      debugPrint("Failed to mark welcome as seen: $e");
    }
  }

  Future<String?> _performSilentRefresh() async {
    if (_isLoggingOut) return null;
    if (_isRefreshing) {
      return await _refreshCompleter?.future;
    }

    _isRefreshing = true;
    final int refreshEpoch = _sessionEpoch;
    _refreshCompleter = Completer<String?>();

    try {
      String? originalRefreshToken = await _secureStorage.read(key: 'refresh_token');
      if (originalRefreshToken == null || originalRefreshToken.isEmpty) {
        _refreshCompleter?.complete(null);
        return null;
      }

      final result = await http
          .post(
            Uri.parse('${AppConfig.baseUrl}/api/auth/refresh'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'refreshToken': originalRefreshToken}),
          )
          .timeout(AppConfig.apiTimeout);

      // Abort if user logged out or started a new login while refresh was in flight
      if (_isLoggingOut || refreshEpoch != _sessionEpoch) {
        final String? resolved = _isLoggingOut ? null : _tokenCache;
        _refreshCompleter?.complete(resolved);
        return resolved;
      }

      if (result.statusCode == 200) {
        final body = jsonDecode(result.body);
        final newToken = body['token'];
        final newRefreshToken = body['refreshToken'];

        if (newToken != null && newToken.isNotEmpty) {
          _tokenCache = newToken;
          await _secureStorage.write(key: 'auth_token', value: newToken);

          if (newRefreshToken != null) {
            await _secureStorage.write(
                key: 'refresh_token', value: newRefreshToken);
          }

          _api.setAuthToken(newToken);
          SocketService().updateAuthToken(newToken);
          _refreshCompleter?.complete(newToken);
          return newToken;
        }
      } else if (result.statusCode == 401 ||
          result.statusCode == 403 ||
          result.statusCode == 400) {
        bool isGenuineRejection = false;
        try {
          final body = jsonDecode(result.body);
          if (body is Map &&
              (body.containsKey('message') || body.containsKey('error'))) {
            isGenuineRejection = true;
          }
        } catch (_) {
          isGenuineRejection = false;
        }

        if (!isGenuineRejection) {
          debugPrint(
              "⚠️ Proxy/WAF error (${result.statusCode}) during refresh. Keeping local session alive.");
          _refreshCompleter?.complete(null);
          return null;
        }

        String? currentRefreshToken =
            await _secureStorage.read(key: 'refresh_token');
        if (currentRefreshToken != originalRefreshToken &&
            currentRefreshToken != null) {
          debugPrint(
              "✅ Refresh aborted: User manually logged in during background refresh.");
          _refreshCompleter?.complete(_tokenCache);
          return _tokenCache;
        }

        if (!kIsWeb) {
          try {
            if (await googleSignIn.isSignedIn()) {
              final googleUser = await googleSignIn.signInSilently();
              if (googleUser != null) {
                final auth = await googleUser.authentication;
                final res = await googleLogin(
                  auth.idToken ?? auth.accessToken,
                  triggerSync: false,
                );
                if (res['success'] == true) {
                  _refreshCompleter?.complete(_tokenCache);
                  return _tokenCache;
                }
              }
            }
          } catch (e) {
            debugPrint("Silent Google Auth failed: $e");
          }
        }

        debugPrint(
            "🚫 Token explicitly rejected by server (${result.statusCode}). Forcing logout.");
        if (_refreshCompleter != null && !_refreshCompleter!.isCompleted) {
          _refreshCompleter!.complete(null);
        }
        await logout();
        return null;
      } else {
        debugPrint(
            "⚠️ Server error during refresh (${result.statusCode}). Keeping local session alive.");
        _refreshCompleter?.complete(null);
        return null;
      }

      _refreshCompleter?.complete(null);
      return null;
    } catch (e) {
      debugPrint(
          "⚠️ Network error during refresh: $e. Keeping local session alive.");
      _refreshCompleter?.complete(null);
      return null;
    } finally {
      _isRefreshing = false;
      _refreshCompleter = null;
    }
  }

  Future<void> _saveUserSession(
    String token,
    Map<String, dynamic> user, {
    String? refreshToken,
    bool triggerSync = true,
  }) async {
    try {
      _sessionEpoch++;
      _tokenCache = token;
      _api.setAuthToken(token);

      await _secureStorage.write(key: 'auth_token', value: token);

      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('bg_auth_token');

      if (refreshToken != null) {
        await _secureStorage.write(key: 'refresh_token', value: refreshToken);
      }

      await _secureStorage.write(key: 'cached_user', value: jsonEncode(user));

      // Clear stored biometric credentials if a different account logs in on this device
      final String? loggedInEmail = user['email']?.toString().toLowerCase().trim();
      final String? storedBioEmail =
          (await _secureStorage.read(key: 'bio_email'))?.toLowerCase().trim();
      if (loggedInEmail != null &&
          storedBioEmail != null &&
          storedBioEmail.isNotEmpty &&
          storedBioEmail != loggedInEmail) {
        await _secureStorage.delete(key: 'use_biometrics');
        await _secureStorage.delete(key: 'bio_email');
        await _secureStorage.delete(key: 'bio_password');
      }

      final userId = (user['id'] ?? user['_id'])?.toString();
      if (userId != null && userId.isNotEmpty) {
        await _secureStorage.write(key: 'userId', value: userId);
        SocketService().updateAuthToken(token);
        if (triggerSync) {
          SocketService().connectUser(userId);
          performGlobalSilentSync();
        }
      }

      if (user['fullName'] != null) await prefs.setString('user_name', user['fullName']);
      if (user['alumniId'] != null) await prefs.setString('alumni_id', user['alumniId']);
    } catch (e) {
      debugPrint("⚠️ Session Save Error: $e");
    }
  }

  Future<String?> getToken() async {
    if (_isLoggingOut) return null;
    try {
      if (_tokenCache != null && _tokenCache!.isNotEmpty) {
        if (!_isJwtExpiredOrMalformed(_tokenCache!)) return _tokenCache;
      }

      String? token = await _secureStorage.read(key: 'auth_token');
      String? refreshToken = await _secureStorage.read(key: 'refresh_token');

      if (token == null) {
        final prefs = await SharedPreferences.getInstance();
        token = prefs.getString('auth_token');
        if (token != null) {
          await _secureStorage.write(key: 'auth_token', value: token);
          await prefs.remove('auth_token');
        }
      }

      if (token == null) {
        if (refreshToken != null && refreshToken.isNotEmpty) {
          return await _performSilentRefresh();
        }
        return null;
      }

      if (_isJwtExpiredOrMalformed(token)) {
        if (refreshToken != null && refreshToken.isNotEmpty) {
          return await _performSilentRefresh();
        }
        _tokenCache = null;
        return null;
      }

      _tokenCache = token;
      _api.setAuthToken(token);
      return token;
    } catch (e) {
      return null;
    }
  }

  /// Fast offline-safe session check for GoRouter redirects and cold-start gating.
  /// Keeps offline users signed in when an access token expires while a refresh token exists;
  /// genuine server rejections (401/403) still trigger logout() once online.
  bool _isRefreshTokenValid(String? token) {
    if (token == null || token.isEmpty) return false;
    try {
      return !JwtDecoder.isExpired(token);
    } catch (_) {
      return false;
    }
  }

  Future<bool> hasLocalSession() async {
    if (_isLoggingOut) return false;
    if (_tokenCache != null &&
        _tokenCache!.isNotEmpty &&
        !_isJwtExpiredOrMalformed(_tokenCache!)) {
      return true;
    }
    try {
      String? token = await _secureStorage.read(key: 'auth_token');
      if (token == null || token.isEmpty) {
        final prefs = await SharedPreferences.getInstance();
        token = prefs.getString('auth_token');
      }

      if (token != null &&
          token.isNotEmpty &&
          !_isJwtExpiredOrMalformed(token)) {
        _tokenCache = token;
        _api.setAuthToken(token);
        return true;
      }

      final String? refreshToken =
          await _secureStorage.read(key: 'refresh_token');
      return _isRefreshTokenValid(refreshToken);
    } catch (_) {
      return false;
    }
  }

  Future<bool> isSessionValid() async {
    return hasLocalSession();
  }

  Future<AuthUserMap?> getCachedUser() async {
    try {
      final userData = await _secureStorage.read(key: 'cached_user');
      if (userData == null || userData.isEmpty) return null;
      final decoded = jsonDecode(userData);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (e) {
      debugPrint("⚠️ Failed to decode cached_user: $e");
      return null;
    }
  }

  Future<AuthUserMap> deleteAccount({
    String? password,
    bool confirmDelete = true,
  }) async {
    try {
      final res = await _api.delete(
        '/api/profile/me',
        body: {
          if (password != null && password.isNotEmpty) 'password': password,
          'confirmDelete': confirmDelete,
        },
      );
      if (res['success'] == true) {
        await logout(clearBiometrics: true, skipRemoteLogout: true);
        return {'success': true};
      }
      return {
        'success': false,
        'message': res['message']?.toString() ?? 'Failed to delete account.',
      };
    } catch (e) {
      return {'success': false, 'message': _cleanError(e)};
    }
  }

  Future<void> logout({
    bool clearBiometrics = false,
    bool skipRemoteLogout = false,
  }) async {
    if (_isLoggingOut) return;
    _isLoggingOut = true;
    _sessionEpoch++;
    pendingDeepLink = null;

    if (!skipRemoteLogout) {
      try {
        await Future(() async {
          final String? fcmToken = await _getFcmToken()
              .timeout(const Duration(seconds: 1), onTimeout: () => null);
          final String? refreshToken =
              await _secureStorage.read(key: 'refresh_token');
          final String? activeToken =
              _tokenCache ?? await _secureStorage.read(key: 'auth_token');

          final bool hasAccess = activeToken != null && activeToken.isNotEmpty;
          final bool hasRefresh =
              refreshToken != null && refreshToken.isNotEmpty;

          if (hasAccess || hasRefresh) {
            await http.post(
              Uri.parse('${AppConfig.baseUrl}/api/auth/logout'),
              headers: {
                'Content-Type': 'application/json',
                if (hasAccess) 'auth-token': activeToken,
                if (hasAccess) 'Authorization': 'Bearer $activeToken',
              },
              body: jsonEncode({
                'fcmToken': fcmToken ?? "",
                'refreshToken': refreshToken ?? "",
              }),
            );
          }

          if (!kIsWeb) {
            await googleSignIn.signOut();
          }
        }).timeout(const Duration(seconds: 3));
      } catch (e) {
        debugPrint(
            "⚠️ Remote cleanup timed out or failed: $e. Proceeding to local cleanup.");
      }
    } else if (!kIsWeb) {
      try {
        await googleSignIn.signOut().timeout(const Duration(seconds: 2));
      } catch (_) {}
    }

    // 1. Tear down active calls, CallKit UI, and realtime socket first
    try {
      await CallService().leaveCall();
      if (!kIsWeb) {
        await FlutterCallkitIncoming.endAllCalls().catchError((_) {});
      }
    } catch (_) {}
    SocketService().disconnect();

    // 2. Wipe in-memory tokens and persistent auth/cache BEFORE navigating or invalidating providers
    _tokenCache = null;
    _api.clearAuthToken();

    try {
      await _secureStorage.delete(key: 'auth_token');
      await _secureStorage.delete(key: 'refresh_token');
      await _secureStorage.delete(key: 'userId');
      await _secureStorage.delete(key: 'cached_user');

      if (clearBiometrics) {
        await _secureStorage.delete(key: 'use_biometrics');
        await _secureStorage.delete(key: 'bio_email');
        await _secureStorage.delete(key: 'bio_password');
      }
    } catch (_) {}

    try {
      if (Hive.isBoxOpen('ascon_cache')) {
        await Hive.box('ascon_cache').clear();
      }
    } catch (e) {
      debugPrint("⚠️ Hive sweep error: $e");
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('auth_token');
    await prefs.remove('bg_auth_token');
    await prefs.remove('user_name');
    await prefs.remove('alumni_id');
    await prefs.remove('cached_events');
    await prefs.remove('cached_updates');
    await prefs.remove('cached_directory');
    await prefs.remove('cached_smart_matches');
    await prefs.remove('pending_background_chats');
    await prefs.remove('last_viewed_call_logs_at');

    if (kIsWeb) await Future.delayed(const Duration(milliseconds: 200));

    // 3. Navigate off HomeScreen BEFORE invalidating Riverpod providers so mounted tabs don't re-fetch
    appRouter.go(kIsWeb ? '/landing' : '/login');

    Future.microtask(() {
      try {
        providerContainer.invalidate(chatProvider);
        providerContainer.invalidate(directoryProvider);
        providerContainer.invalidate(eventsProvider);
        providerContainer.invalidate(profileProvider);
        providerContainer.invalidate(updatesProvider);
        providerContainer.invalidate(badgeProvider);
        providerContainer.invalidate(dashboardProvider);
      } catch (e) {
        debugPrint("⚠️ Memory sweep error: $e");
      } finally {
        _isLoggingOut = false;
      }
    });
  }

  String _cleanError(Object e) {
    String error = e.toString();
    if (error.contains("SocketException") || error.contains("Network is unreachable")) {
      return "No internet connection. Please check your network.";
    }
    if (error.contains("TimeoutException")) {
      return "Server took too long to respond.";
    }
    return error.replaceAll("Exception: ", "").replaceAll("ApiException: ", "");
  }
}