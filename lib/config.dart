import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter/foundation.dart';

class AppConfig {
  // =========================================================
  // 🌍 BASE URL (Dynamic)
  // =========================================================
  static String get baseUrl {
    String? url = dotenv.env['API_URL'];

    if (url == null || url.isEmpty) {
      throw Exception("⛔ FATAL ERROR: API_URL not found in .env file.");
    }

    url = url.trim().replaceAll(RegExp(r'/+$'), '');

    if (!kIsWeb &&
        kDebugMode &&
        defaultTargetPlatform == TargetPlatform.android) {
      if (url.contains('localhost')) {
        url = url.replaceAll('localhost', '10.0.2.2');
        debugPrint("🤖 Android Emulator Detected: Switched API URL to $url");
      }
    }

    return url;
  }

  // =========================================================
  // 🔑 SECRETS
  // =========================================================
  static String get googleWebClientId {
    return dotenv.env['GOOGLE_WEB_CLIENT_ID'] ?? '';
  }
  
  static String? get googleClientId {
    return kIsWeb ? googleWebClientId : null; 
  }

  // =========================================================
  // ⚙️ APP CONFIGURATION CONSTANTS
  // =========================================================
  
  // Network & Sockets
  static const Duration apiTimeout = Duration(seconds: 30);
  static const int socketTimeoutMs = 20000;      // ✅ Centralized
  static const int socketReconnectionDelayMs = 1000; // ✅ Centralized
  static String get unreadCountEndpoint => '$baseUrl/api/notifications/unread-count';

  // Public Web Portal URL for rich Open Graph share links
  static String get webAppUrl {
    final String raw = dotenv.isInitialized
        ? (dotenv.env['WEB_APP_URL'] ?? 'https://asconalumni.org')
        : 'https://asconalumni.org';
    return raw.trim().replaceAll(RegExp(r'/+$'), '');
  }

  static String shareUrl(String type, String id) => '$webAppUrl/share/$type/$id';

  // Notifications
  static const String notificationChannelId = 'ascon_high_importance'; 
  static const String notificationChannelName = 'ASCON Notifications';
  static const String notificationChannelDesc = 'This channel is used for important ASCON updates.';
  
  static const String callChannelId = 'ascon_call_channel';
  static const String callChannelName = 'Incoming Calls';
  static const String callChannelDesc = 'Ringtone for incoming calls';
}