// ascon_mobile/lib/utils/error_handler.dart
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class ErrorHandler {
  static bool get _isMobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static void init() {
    // 1. Handle Flutter Framework Errors (Widget build failures)
    FlutterError.onError = (FlutterErrorDetails details) {
      if (kDebugMode) {
        FlutterError.presentError(details);
      }
      if (_isMobile && Firebase.apps.isNotEmpty) {
        FirebaseCrashlytics.instance.recordFlutterFatalError(details);
      } else {
        debugPrint("🔴 Flutter Framework Error: ${details.exception}");
      }
    };

    // 2. Handle Asynchronous Errors (Futures, Streams)
    PlatformDispatcher.instance.onError = (error, stack) {
      if (_isMobile && Firebase.apps.isNotEmpty) {
        FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      } else {
        debugPrint("🔴 Async Error: $error\n$stack");
      }
      return true;
    };

    // 3. Custom Error Widget for Build Failures (Dark-mode & overflow safe)
    ErrorWidget.builder = (FlutterErrorDetails details) {
      final isDark =
          PlatformDispatcher.instance.platformBrightness == Brightness.dark;
      return Material(
        color: isDark ? const Color(0xFF0F1412) : Colors.white,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, color: Colors.red, size: 48),
                const SizedBox(height: 16),
                Text(
                  "Oops! Something went wrong.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  kDebugMode
                      ? details.exception.toString()
                      : "We encountered an unexpected error.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isDark ? Colors.white70 : Colors.black54,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    };
  }
}