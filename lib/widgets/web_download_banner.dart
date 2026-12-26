import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../router.dart';
import '../utils/pwa_bridge.dart';

class WebDownloadBanner extends StatefulWidget {
  final Widget child;
  const WebDownloadBanner({super.key, required this.child});

  @override
  State<WebDownloadBanner> createState() => _WebDownloadBannerState();
}

class _WebDownloadBannerState extends State<WebDownloadBanner> {
  static const String _dismissKey = 'web_banner_dismissed';
  bool _isVisible = false;
  String _currentPath = '/';

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      _currentPath = appRouter.routerDelegate.currentConfiguration.uri.path;
      appRouter.routerDelegate.addListener(_onRouteChanged);
      _loadVisibility();
    }
  }

  @override
  void dispose() {
    if (kIsWeb) {
      appRouter.routerDelegate.removeListener(_onRouteChanged);
    }
    super.dispose();
  }

  void _onRouteChanged() {
    final nextPath = appRouter.routerDelegate.currentConfiguration.uri.path;
    if (mounted && nextPath != _currentPath) {
      setState(() => _currentPath = nextPath);
    }
  }

  bool get _isHiddenOnCurrentRoute =>
      _currentPath.isEmpty ||
      _currentPath == '/' ||
      _currentPath == '/landing' ||
      _currentPath == '/login' ||
      _currentPath == '/update' ||
      _currentPath.startsWith('/call') ||
      _currentPath.startsWith('/reset-password');

  Future<void> _loadVisibility() async {
    if (isRunningAsInstalledPwa()) return;
    final prefs = await SharedPreferences.getInstance();
    final dismissed = prefs.getBool(_dismissKey) ?? false;
    if (mounted && !dismissed) {
      setState(() => _isVisible = true);
    }
  }

  Future<void> _dismissBanner() async {
    setState(() => _isVisible = false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_dismissKey, true);
  }

  void _triggerInstall() {
    final triggered = triggerNativePwaInstall();
    if (triggered) {
      _dismissBanner();
    } else {
      _showManualInstructions();
    }
  }

  void _showManualInstructions() {
    final navigatorContext = rootNavigatorKey.currentContext;
    if (navigatorContext == null) return;

    showDialog(
      context: navigatorContext, 
      builder: (c) => AlertDialog(
        title: const Text("Install Web App", style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text(
          defaultTargetPlatform == TargetPlatform.iOS 
            ? "To install the app on your iPhone/iPad:\n\n1. Tap the Share button ⬆️ at the bottom of Safari.\n2. Scroll down and tap 'Add to Home Screen'."
            : "To install the app:\n\nTap the browser menu (⋮) and select 'Install app' or click the install icon (🖥️⬇️) in your address bar."
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(
              "GOT IT",
              style: TextStyle(
                color: Theme.of(c).brightness == Brightness.dark
                    ? Colors.green[300]
                    : const Color(0xFF1B5E3A),
                fontWeight: FontWeight.bold,
              ),
            ),
          )
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_isVisible || _isHiddenOnCurrentRoute) return widget.child;

    return Column(
      children: [
        Material(
          color: const Color(0xFF1B5E3A), 
          elevation: 4,
          child: SafeArea(
            bottom: false,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 10.0),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.asset(
                      'assets/logo.png',
                      width: 40,
                      height: 40,
                      fit: BoxFit.cover,
                      errorBuilder: (c, e, s) =>
                          const Icon(Icons.web, color: Colors.white),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min, 
                      children: [
                        Text(
                          "ASCON Alumni",
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13), 
                        ),
                        Text(
                          "Install ASCON Alumni for quick access.",
                          style: TextStyle(color: Colors.white70, fontSize: 11), 
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: _triggerInstall,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          "INSTALL",
                          style: TextStyle(
                              color: Color(0xFF1B5E3A),
                              fontWeight: FontWeight.bold,
                              fontSize: 12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: _dismissBanner,
                      child: const Padding(
                        padding: EdgeInsets.all(8.0),
                        child:
                            Icon(Icons.close, color: Colors.white70, size: 20),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(child: widget.child),
      ],
    );
  }
}