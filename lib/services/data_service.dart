import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http_parser/http_parser.dart';
import '../config.dart';
import 'api_client.dart';
import 'auth_service.dart';

typedef JsonMap = Map<String, dynamic>;

class DataService {
  static final DataService _instance = DataService._internal();
  factory DataService() => _instance;
  DataService._internal();

  final ApiClient _api = ApiClient();
  Future<JsonMap?>? _profileInFlight;
  Future<List<dynamic>>? _eventsInFlight;

  Future<void> _cacheData(String key, dynamic data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, jsonEncode(data));
  }

  Future<dynamic> _getCachedData(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? cachedString = prefs.getString(key);
      if (cachedString != null) {
        debugPrint("📱 Loaded $key from Cache (Offline Mode)");
        return jsonDecode(cachedString);
      }
    } catch (e) {
      debugPrint("⚠️ Corrupted cache for $key: $e");
    }
    return null;
  }

  MediaType _imageMediaType(String filename) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.png')) return MediaType('image', 'png');
    if (lower.endsWith('.webp')) return MediaType('image', 'webp');
    return MediaType('image', 'jpeg');
  }

  // ==========================================
  // 1. USER PROFILE
  // ==========================================
  Future<JsonMap?> fetchProfile() {
    _profileInFlight ??= _performFetchProfile()
        .whenComplete(() => _profileInFlight = null);
    return _profileInFlight!;
  }

  Future<JsonMap?> _performFetchProfile() async {
    try {
      final res = await _api.get('/api/profile/me');
      final data = res['data'];
      if (data is Map<String, dynamic> && data['data'] is Map) {
        return Map<String, dynamic>.from(data['data']);
      }
      if (data is Map) return Map<String, dynamic>.from(data);
      return null;
    } catch (e) {
      debugPrint("⚠️ Profile fetch error: $e");
      return null;
    }
  }

  Future<JsonMap?> updateProfile(
      Map<String, String> fields, XFile? imageFile) async {
    final bytes = imageFile != null ? await imageFile.readAsBytes() : null;
    final res = await _api.multipart(
      'PUT',
      '/api/profile/update',
      fields: fields,
      buildFiles: imageFile != null && bytes != null
          ? () async => [
                http.MultipartFile.fromBytes(
                  'profilePicture',
                  bytes,
                  filename: imageFile.name,
                  contentType: _imageMediaType(imageFile.name),
                ),
              ]
          : null,
    );

    final data = res['data'];
    if (data is Map) {
      return Map<String, dynamic>.from(data);
    }
    return {};
  }

  // ==========================================
  // 2. EVENTS
  // ==========================================
  Future<List<dynamic>> fetchEvents() {
    _eventsInFlight ??= _performFetchEvents()
        .whenComplete(() => _eventsInFlight = null);
    return _eventsInFlight!;
  }

  Future<List<dynamic>> _performFetchEvents() async {
    const String cacheKey = 'cached_events';
    try {
      final res = await _api.get('/api/events');
      final data = res['data'];

      List<dynamic> events = [];
      if (data is List) {
        events = data;
      } else if (data is Map && data['events'] is List) {
        events = data['events'];
      } else if (data is Map && data['data'] is List) {
        events = data['data'];
      }
      await _cacheData(cacheKey, events);
      return events;
    } catch (e) {
      final cached = await _getCachedData(cacheKey);
      if (cached is List) return cached;
      rethrow;
    }
  }

  Future<JsonMap?> fetchEventById(String id) async {
    try {
      final res = await _api.get('/api/events/$id');
      final data = res['data'];
      if (data is Map && data['data'] is Map) {
        return Map<String, dynamic>.from(data['data']);
      }
      if (data is Map) return Map<String, dynamic>.from(data);
      return null;
    } catch (e) {
      debugPrint("❌ Error fetching single event: $e");
      return null;
    }
  }

  // ==========================================
  // 3. PROGRAMMES
  // ==========================================
  Future<JsonMap?> fetchProgrammeById(String id) async {
    try {
      final res = await _api.get('/api/admin/programmes/$id');
      final data = res['data'];
      if (data is Map && data['data'] is Map) {
        return Map<String, dynamic>.from(data['data']);
      }
      if (data is Map) return Map<String, dynamic>.from(data);
    } catch (e) {
      debugPrint("Error fetching programme: $e");
    }
    return null;
  }

  // ==========================================
  // 4. UPDATES (Social Feed)
  // ==========================================
  Future<List<dynamic>> fetchUpdates() async {
    const String cacheKey = 'cached_updates';
    try {
      final res = await _api.get('/api/updates');
      final data = res['data'];

      List<dynamic> updates = [];
      if (data is List) {
        updates = data;
      } else if (data is Map && data['data'] is List) {
        updates = data['data'];
      }

      await _cacheData(cacheKey, updates);
      return updates;
    } catch (e) {
      final cached = await _getCachedData(cacheKey);
      if (cached is List) return cached;
      rethrow;
    }
  }

  // ==========================================
  // 5. DIRECTORY & GROUPS
  // ==========================================
  Future<JsonMap?> fetchAlumniById(String userId) async {
    try {
      final res = await _api.get('/api/directory/$userId');
      final data = res['data'];
      if (data is Map && data['data'] is Map) {
        return Map<String, dynamic>.from(data['data']);
      }
      if (data is Map) return Map<String, dynamic>.from(data);
      return null;
    } catch (e) {
      debugPrint("❌ Error fetching full alumni profile: $e");
      return null;
    }
  }

  Future<List<dynamic>> fetchDirectory({
    String query = "",
    bool throwOnError = false,
  }) async {
    final bool isDefaultFetch = query.isEmpty;
    const String cacheKey = 'cached_directory';
    try {
      String endpoint = '/api/directory';
      if (query.isNotEmpty) {
        endpoint += '?search=${Uri.encodeQueryComponent(query)}';
      }

      final res = await _api.get(endpoint);
      final data = res['data'];

      List<dynamic> alumni = [];
      if (data is List) {
        alumni = data;
      } else if (data is Map && data['data'] is List) {
        alumni = data['data'];
      }

      if (isDefaultFetch) await _cacheData(cacheKey, alumni);
      return alumni;
    } catch (e) {
      if (throwOnError) rethrow;
      if (isDefaultFetch) {
        final cached = await _getCachedData(cacheKey);
        if (cached is List) return cached;
      }
      return [];
    }
  }

  Future<List<dynamic>> fetchMyGroups() async {
    try {
      final res = await _api.get('/api/groups/my-groups');
      final data = res['data'];
      if (data is Map && data['data'] is List) {
        return data['data'];
      }
      if (data is List) return data;
      return [];
    } catch (e) {
      debugPrint("Fetch Groups Error: $e");
      return [];
    }
  }

  Future<JsonMap?> fetchGroupDetails(String groupId) async {
    return await fetchGroupInfo(groupId);
  }

  Future<JsonMap?> fetchGroupInfo(String groupId) async {
    try {
      final res = await _api.get('/api/groups/$groupId/info');
      final data = res['data'];
      if (data is Map && data['data'] is Map) {
        return Map<String, dynamic>.from(data['data']);
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  Future<bool> updateGroupIcon(String groupId, XFile imageFile) async {
    try {
      final token = await AuthService().getToken();
      if (token == null || token.isEmpty) return false;

      final uri = Uri.parse('${AppConfig.baseUrl}/api/groups/$groupId/icon');
      final bytes = await imageFile.readAsBytes();

      Future<http.Response> sendReq(String activeToken) async {
        final request = http.MultipartRequest('PUT', uri);
        request.headers.addAll({
          'auth-token': activeToken,
          'Authorization': 'Bearer $activeToken',
        });
        request.files.add(http.MultipartFile.fromBytes(
          'icon',
          bytes,
          filename: imageFile.name,
          contentType: _imageMediaType(imageFile.name),
        ));
        final streamed = await request.send().timeout(AppConfig.apiTimeout);
        return http.Response.fromStream(streamed).timeout(AppConfig.apiTimeout);
      }

      var response = await sendReq(token);
      if (response.statusCode == 401 && _api.onTokenRefresh != null) {
        final refreshed = await _api.onTokenRefresh!();
        if (refreshed != null && refreshed.isNotEmpty) {
          response = await sendReq(refreshed);
        }
      }

      return response.statusCode == 200;
    } catch (e) {
      debugPrint("❌ Group Icon Update Error: $e");
      return false;
    }
  }

  Future<bool> toggleGroupAdmin(String groupId, String targetUserId) async {
    try {
      await _api.put(
        '/api/groups/$groupId/toggle-admin',
        {'targetUserId': targetUserId},
      );
      return true;
    } catch (e) {
      debugPrint("Toggle Group Admin Error: $e");
      return false;
    }
  }

  Future<bool> removeGroupMember(String groupId, String targetUserId) async {
    try {
      await _api.put(
        '/api/groups/$groupId/remove-member',
        {'targetUserId': targetUserId},
      );
      return true;
    } catch (e) {
      debugPrint("Remove Group Member Error: $e");
      return false;
    }
  }

  // ==========================================
  // 6. NOTIFICATIONS
  // ==========================================
  Future<List<dynamic>> fetchMyNotifications() async {
    try {
      final res = await _api.get('/api/notifications/my-notifications');
      final data = res['data'];
      if (data is Map && data['data'] is List) return data['data'];
      if (data is List) return data;
      return [];
    } catch (e) {
      debugPrint("Notification Fetch Error: $e");
      return [];
    }
  }

  Future<int> fetchUnreadNotificationCount() async {
    try {
      final res = await _api.get('/api/notifications/unread-count');
      final data = res['data'];
      if (data is Map && data['count'] != null) {
        return int.tryParse(data['count'].toString()) ?? 0;
      }
      return 0;
    } catch (e) {
      return 0;
    }
  }

  Future<bool> deleteNotification(String id) async {
    try {
      await _api.delete('/api/notifications/$id');
      return true;
    } catch (e) {
      debugPrint("Error deleting notification: $e");
      return false;
    }
  }

  // ==========================================
  // 7. SMART MATCHES
  // ==========================================
  Future<List<dynamic>> fetchSmartMatches() async {
    const String cacheKey = 'cached_smart_matches';
    try {
      final res = await _api.get('/api/directory/smart-matches');
      final data = res['data'];

      if (data is Map && data['data'] is List) {
        await _cacheData(cacheKey, data['data']);
        return data['data'];
      }
      return [];
    } catch (e) {
      final cached = await _getCachedData(cacheKey);
      if (cached is List) return cached;
      return [];
    }
  }

  // ==========================================
  // 🎂 CELEBRATIONS
  // ==========================================
  Future<dynamic> fetchCelebrants() async {
    try {
      final res = await _api.get('/api/directory/celebrations');
      final data = res['data'];
      return data is Map ? (data['data'] ?? []) : [];
    } catch (e) {
      return [];
    }
  }

  Future<bool> removeGroupIcon(String groupId) async {
    try {
      await _api.delete('/api/groups/$groupId/icon');
      return true;
    } catch (e) {
      return false;
    }
  }

  Future<bool> deleteGroupNotice(String groupId, String noticeId) async {
    try {
      await _api.delete('/api/groups/$groupId/notices/$noticeId');
      return true;
    } catch (e) {
      return false;
    }
  }

  Future<bool> editGroupNotice(
      String groupId, String noticeId, String title, String content) async {
    try {
      await _api.put(
        '/api/groups/$groupId/notices/$noticeId',
        {'title': title, 'content': content},
      );
      return true;
    } catch (e) {
      return false;
    }
  }

  Future<bool> deleteGroupDocument(String groupId, String docId) async {
    try {
      await _api.delete('/api/groups/$groupId/documents/$docId');
      return true;
    } catch (e) {
      debugPrint("Delete Document Error: $e");
      return false;
    }
  }
}