import 'package:shared_preferences/shared_preferences.dart';
import 'api_client.dart';

class CallHistoryService {
  static final CallHistoryService _instance = CallHistoryService._internal();
  factory CallHistoryService() => _instance;
  CallHistoryService._internal();

  static const String _lastViewedKey = 'last_viewed_call_logs_at';
  final ApiClient _api = ApiClient();

  /// Fetch synchronized call logs from the Server
  Future<List<dynamic>> getLogs() async {
    try {
      final res = await _api.get('/api/calls');

      if (res['success'] == true) {
        final body = res['data'];
        if (body is Map && body['data'] is List) {
          return body['data'];
        }
        if (body is List) {
          return body;
        }
      }
      return [];
    } catch (e) {
      throw Exception("Failed to fetch call logs: $e");
    }
  }

  /// Delete a specific call log by ID
  Future<void> deleteLog(String id) async {
    try {
      await _api.delete('/api/calls/$id');
    } catch (e) {
      throw Exception("Error deleting log: $e");
    }
  }

  /// Record the current time as the last time the user viewed the Call Logs tab
  Future<void> markMissedCallsAsViewed() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastViewedKey, DateTime.now().millisecondsSinceEpoch);
  }

  /// Count incoming missed calls received after the last time the user viewed Call Logs
  Future<int> getUnreadMissedCallsCount() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final int? storedLastViewedMs = prefs.getInt(_lastViewedKey);

      // On fresh install or post-logout, establish baseline at now so historical logs don't flood the badge
      if (storedLastViewedMs == null) {
        await prefs.setInt(
            _lastViewedKey, DateTime.now().millisecondsSinceEpoch);
        return 0;
      }

      final logs = await getLogs();
      int count = 0;
      for (var log in logs) {
        if (log is! Map) continue;
        // Only count incoming missed calls (type == 'missed'), never the caller's unanswered 'dialed' calls
        if (log['type'] != 'missed') continue;

        final createdAt = DateTime.tryParse(log['createdAt']?.toString() ?? '');
        if (createdAt != null &&
            createdAt.millisecondsSinceEpoch > storedLastViewedMs) {
          count++;
        }
      }
      return count;
    } catch (e) {
      return 0;
    }
  }
}