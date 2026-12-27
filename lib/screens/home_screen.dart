// Full file content: lib/screens/home_screen.dart
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart'; 
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; 
import 'package:flutter/rendering.dart'; 
import 'package:ascon_mobile/config/theme.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart';
import '../router.dart';
import 'alumni_detail_screen.dart';
import 'chat_screen.dart';
import 'edit_profile_screen.dart';
import 'event_detail_screen.dart';
import 'programme_detail_screen.dart';
import 'admin/add_content_screen.dart';
import 'welcome_dialog.dart';

import '../widgets/chapter_card.dart';
import '../widgets/home/home_engagement_widgets.dart';
import '../widgets/shimmer_utils.dart';
import '../widgets/updates/post_card.dart';
import '../widgets/updates/sheets/create_post_sheet.dart';

import '../viewmodels/badge_view_model.dart';
import '../viewmodels/chat_view_model.dart';
import '../viewmodels/dashboard_view_model.dart';
import '../viewmodels/directory_view_model.dart';
import '../viewmodels/events_view_model.dart';
import '../viewmodels/profile_view_model.dart';
import '../viewmodels/updates_view_model.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';

class HomeScreen extends ConsumerStatefulWidget {
  final StatefulNavigationShell navigationShell;
  
  const HomeScreen({super.key, required this.navigationShell});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> with WidgetsBindingObserver {
  DateTime? _lastPressedAt;
  bool _isBottomNavVisible = true;
  
  final List<int> _tabHistory = [0];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    WidgetsBinding.instance.addPostFrameCallback((_) => _checkFirstTimeWelcome());

    // Sync token quietly only if permission is already granted (do not nag users who chose "Maybe Later")
    Future.delayed(const Duration(seconds: 3), () async {
      if (!mounted) return;
      if (!kIsWeb && await Permission.notification.isGranted) {
        await NotificationService().syncToken();
      }
    });
  }

  Future<void> _checkFirstTimeWelcome() async {
    final userMap = await AuthService().getCachedUser();
    if (userMap == null) return;

    final bool hasSeenWelcome = userMap['hasSeenWelcome'] ?? false;

    if (!hasSeenWelcome && mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (dialogCtx) => WelcomeDialog(
          userName: userMap['fullName'] ?? "Alumni",
          onGetStarted: () async {
            try {
              await AuthService().markWelcomeSeen();
            } catch (e) {
              debugPrint("Welcome status update error: $e");
            }
            if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
          },
        ),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Global resume sync (badges, chats, presence) is orchestrated centrally in main.dart
  }

  void _goBranch(int index, {bool isBackNavigation = false}) {
    if (!_isBottomNavVisible) {
      setState(() => _isBottomNavVisible = true);
    }
    if (index == widget.navigationShell.currentIndex) {
      if (index == 0) {
        ref.read(dashboardProvider.notifier).loadData(isRefresh: true);
      }
    } else {
      if (!isBackNavigation) {
        _tabHistory.remove(index);
        _tabHistory.add(index);
        if (_tabHistory.length > 5) {
          _tabHistory.removeAt(0);
        }
      }
    }
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  Future<void> _handleBackPress() async {
    if (MediaQuery.of(context).viewInsets.bottom > 0) {
      SystemChannels.textInput.invokeMethod('TextInput.hide');
      return;
    }

    final int currentIndex = widget.navigationShell.currentIndex;
    GlobalKey<NavigatorState>? currentNavigatorKey;
    switch (currentIndex) {
      case 0: currentNavigatorKey = homeNavKey; break;
      case 1: currentNavigatorKey = chatNavKey; break; 
      case 2: currentNavigatorKey = updatesNavKey; break;
      case 3: currentNavigatorKey = directoryNavKey; break;
      case 4: currentNavigatorKey = profileNavKey; break;
    }

    if (currentNavigatorKey != null && 
        currentNavigatorKey.currentState != null && 
        currentNavigatorKey.currentState!.canPop()) {
      currentNavigatorKey.currentState!.pop();
      return; 
    }

    if (_tabHistory.length > 1) {
      _tabHistory.removeLast(); 
      final int previousIndex = _tabHistory.last; 
      _goBranch(previousIndex, isBackNavigation: true); 
      return; 
    }

    if (currentIndex != 0) {
      _goBranch(0, isBackNavigation: true);
      return;
    }

    final now = DateTime.now();
    if (_lastPressedAt == null || now.difference(_lastPressedAt!) > const Duration(seconds: 2)) {
      _lastPressedAt = now;
      ScaffoldMessenger.of(context).clearSnackBars(); 
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Press back again to exit"),
          duration: Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return; 
    }
    SystemNavigator.pop();
  }

  void _onScroll(UserScrollNotification notification) {
    if (notification.metrics.axis == Axis.vertical) {
      if (notification.direction == ScrollDirection.forward) {
        if (!_isBottomNavVisible) setState(() => _isBottomNavVisible = true);
      } else if (notification.direction == ScrollDirection.reverse) {
        if (_isBottomNavVisible) setState(() => _isBottomNavVisible = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).primaryColor;
    final navBarColor = Theme.of(context).cardColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final navAccentColor = isDark ? Colors.green[300]! : primaryColor;
    final bool isKeyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    final uiIndex = widget.navigationShell.currentIndex;
    final showAppBar = uiIndex == 0;
    
    final badgeState = ref.watch(badgeProvider);
    final dashboardState = ref.watch(dashboardProvider);

    return PopScope(
      canPop: false, 
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _handleBackPress();
      },
      child: Scaffold(
        extendBody: true, 
       appBar: showAppBar
          ? AppBar(
              titleSpacing: 14,
              title: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.asset(
                      'assets/logo.png',
                      width: 26,
                      height: 26,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Icon(
                        Icons.school_rounded,
                        color: isDark ? Colors.green[300] : primaryColor,
                        size: 22,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: "ASCON ",
                              style: AppFonts.text(
                                fontWeight: FontWeight.w900,
                                fontSize: 17,
                                color: isDark ? Colors.white : primaryColor,
                                letterSpacing: -0.3,
                              ),
                            ),
                            TextSpan(
                              text: "Alumni",
                              style: AppFonts.text(
                                fontWeight: FontWeight.w600,
                                fontSize: 17,
                                color: isDark
                                    ? const Color(0xFF6EE7B7)
                                    : const Color(0xFF475569),
                                letterSpacing: -0.3,
                              ),
                            ),
                          ],
                        ),
                        maxLines: 1,
                      ),
                    ),
                  ),
                ],
              ),
              backgroundColor: Theme.of(context).cardColor,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              automaticallyImplyLeading: false,
              actions: [
                _buildTonalAppBarAction(
                  tooltip: 'Notifications',
                  isDark: isDark,
                  onPressed: () => context.push('/notifications'),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Icon(
                        Icons.notifications_none_rounded,
                        color: isDark ? Colors.white : const Color(0xFF1E293B),
                        size: 20,
                      ),
                      if (badgeState.unreadNotificationsCount > 0)
                        Positioned(
                          right: -5,
                          top: -5,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 4, vertical: 1),
                            constraints: const BoxConstraints(
                                minWidth: 15, minHeight: 15),
                            decoration: const BoxDecoration(
                              color: Color(0xFFF43F5E),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                badgeState.unreadNotificationsCount > 9
                                    ? '9+'
                                    : '${badgeState.unreadNotificationsCount}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                _buildTonalAppBarAction(
                  tooltip: 'Events',
                  isDark: isDark,
                  onPressed: () => context.push('/events'),
                  child: Icon(
                    Icons.calendar_month_outlined,
                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                    size: 19,
                  ),
                ),
                const SizedBox(width: 6),
                _buildTonalAppBarAction(
                  tooltip: 'About ASCON',
                  isDark: isDark,
                  onPressed: () => context.push('/about'),
                  child: Icon(
                    Icons.info_outline_rounded,
                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                    size: 19,
                  ),
                ),
                const SizedBox(width: 6),
                Padding(
                  padding: const EdgeInsets.only(right: 14.0),
                  child: _buildTonalAppBarAction(
                    tooltip: 'Switch Theme',
                    isDark: isDark,
                    onPressed: () async {
                      final isCurrentlyDark = themeNotifier.value ==
                              ThemeMode.dark ||
                          (themeNotifier.value == ThemeMode.system &&
                              MediaQuery.of(context).platformBrightness ==
                                  Brightness.dark);
                      final nextMode =
                          isCurrentlyDark ? ThemeMode.light : ThemeMode.dark;
                      themeNotifier.value = nextMode;
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setString(
                        'app_theme_mode',
                        nextMode == ThemeMode.dark ? 'dark' : 'light',
                      );
                    },
                    child: ValueListenableBuilder<ThemeMode>(
                      valueListenable: themeNotifier,
                      builder: (context, currentMode, _) {
                        final bool isCurrentlyDark = currentMode ==
                                ThemeMode.dark ||
                            (currentMode == ThemeMode.system &&
                                MediaQuery.of(context).platformBrightness ==
                                    Brightness.dark);
                        return Icon(
                          isCurrentlyDark
                              ? Icons.light_mode_rounded
                              : Icons.dark_mode_outlined,
                          color:
                              isDark ? Colors.white : const Color(0xFF1E293B),
                          size: 19,
                        );
                      },
                    ),
                  ),
                ),
              ],
            )
          : null, 

        body: NotificationListener<UserScrollNotification>(
          onNotification: (notification) {
            _onScroll(notification);
            return false; 
          },
          child: widget.navigationShell,
        ),

        bottomNavigationBar: isKeyboardOpen
            ? null
            : AnimatedSlide(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                offset: _isBottomNavVisible ? Offset.zero : const Offset(0, 1.5),
                child: Container(
                  decoration: BoxDecoration(
                    color: navBarColor,
                    border: Border(
                      top: BorderSide(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0F172A)
                            .withValues(alpha: isDark ? 0.30 : 0.06),
                        blurRadius: 16,
                        offset: const Offset(0, -4),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    top: false,
                    child: SizedBox(
                      height: 50,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 560),
                          child: Row(
                            children: <Widget>[
                              _buildNavItem(
                                label: "Home",
                                icon: Icons.home_outlined,
                                activeIcon: Icons.home_rounded,
                                index: 0,
                                color: navAccentColor,
                                currentIndex: uiIndex,
                                isDark: isDark,
                              ),
                              _buildNavItem(
                                label: "Chat",
                                icon: Icons.chat_bubble_outline_rounded,
                                activeIcon: Icons.chat_bubble_rounded,
                                index: 1,
                                color: navAccentColor,
                                currentIndex: uiIndex,
                                isDark: isDark,
                                showBadge: badgeState.hasUnreadMessages ||
                                    badgeState.missedCallsCount > 0,
                                badgeCount: badgeState.unreadMessageCount +
                                    badgeState.missedCallsCount,
                              ),
                              _buildNavItem(
                                label: uiIndex == 2 ? "Post" : "Updates",
                                icon: Icons.dynamic_feed_outlined,
                                activeIcon: Icons.add_rounded,
                                index: 2,
                                color: navAccentColor,
                                currentIndex: uiIndex,
                                isDark: isDark,
                              ),
                              _buildNavItem(
                                label: "Directory",
                                icon: Icons.groups_outlined,
                                activeIcon: Icons.groups_rounded,
                                index: 3,
                                color: navAccentColor,
                                currentIndex: uiIndex,
                                isDark: isDark,
                              ),
                              _buildNavItem(
                                label: "Profile",
                                icon: Icons.person_outline_rounded,
                                activeIcon: Icons.person_rounded,
                                index: 4,
                                color: navAccentColor,
                                currentIndex: uiIndex,
                                isDark: isDark,
                                imageUrl: dashboardState.profileImage,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildTonalAppBarAction({
    required String tooltip,
    required bool isDark,
    required VoidCallback onPressed,
    required Widget child,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: isDark
            ? Colors.white.withValues(alpha: 0.08)
            : const Color(0xFFF1F5F9),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 34,
            height: 34,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }

  Widget _buildNavProfileIcon(
    String? imageUrl,
    bool isSelected,
    Color activeColor,
    Color inactiveColor,
    IconData icon,
    IconData activeIcon,
  ) {
    final fallbackIcon = Icon(
      isSelected ? activeIcon : icon,
      color: isSelected ? activeColor : inactiveColor,
      size: 20,
    );

    if (imageUrl == null || imageUrl.trim().isEmpty) {
      return fallbackIcon;
    }

    final cleanUrl = imageUrl.toLowerCase().trim();
    if (cleanUrl.contains('profile/picture') ||
        cleanUrl.contains('default-user')) {
      return fallbackIcon;
    }

    Widget imageWidget;
    if (kIsWeb && imageUrl.startsWith('http')) {
      imageWidget = Image.network(
        imageUrl,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallbackIcon,
      );
    } else if (imageUrl.startsWith('http')) {
      imageWidget = CachedNetworkImage(
        imageUrl: imageUrl,
        fit: BoxFit.cover,
        placeholder: (_, __) => Container(color: Colors.grey[200]),
        errorWidget: (_, __, ___) => fallbackIcon,
      );
    } else {
      try {
        String cleanBase64 = imageUrl;
        if (cleanBase64.contains(',')) {
          cleanBase64 = cleanBase64.split(',').last;
        }
        imageWidget = Image.memory(
          base64Decode(cleanBase64),
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallbackIcon,
        );
      } catch (_) {
        return fallbackIcon;
      }
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: 22,
      height: 22,
      padding: EdgeInsets.all(isSelected ? 1.4 : 0.6),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: isSelected
              ? activeColor
              : inactiveColor.withValues(alpha: 0.35),
          width: isSelected ? 1.8 : 1.0,
        ),
      ),
      child: ClipOval(child: imageWidget),
    );
  }

  Widget _buildNavItem({
    required String label,
    required IconData icon,
    required IconData activeIcon,
    required int index,
    required Color color,
    required int currentIndex,
    required bool isDark,
    bool showBadge = false,
    int badgeCount = 0,
    String? imageUrl,
  }) {
    final bool isSelected = currentIndex == index;
    final bool isUpdates = index == 2;
    final Color inactiveColor =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final Color pillBg = isDark
        ? const Color(0xFF10B981).withValues(alpha: 0.18)
        : const Color(0xFF1B5E3A).withValues(alpha: 0.10);

    Widget iconSlot;

    if (isUpdates) {
      // Morphing Updates -> Post center pill aligned cleanly inside the bar
      iconSlot = AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        width: 44,
        height: 26,
        decoration: BoxDecoration(
          gradient: isSelected
              ? const LinearGradient(
                  colors: [Color(0xFF1B5E3A), Color(0xFF10B981)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          color: isSelected ? null : pillBg,
          borderRadius: BorderRadius.circular(13),
          border: isSelected
              ? null
              : Border.all(
                  color: const Color(0xFF10B981)
                      .withValues(alpha: isDark ? 0.32 : 0.24),
                ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: const Color(0xFF10B981).withValues(alpha: 0.30),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Center(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            transitionBuilder: (child, anim) => ScaleTransition(
              scale: anim,
              child: FadeTransition(opacity: anim, child: child),
            ),
            child: Icon(
              isSelected ? activeIcon : icon,
              key: ValueKey<bool>(isSelected),
              color: isSelected ? Colors.white : color,
              size: isSelected ? 20 : 18,
            ),
          ),
        ),
      );
    } else {
      iconSlot = AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        width: 44,
        height: 26,
        decoration: BoxDecoration(
          color: isSelected ? pillBg : Colors.transparent,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Center(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (imageUrl != null)
                _buildNavProfileIcon(
                  imageUrl,
                  isSelected,
                  color,
                  inactiveColor,
                  icon,
                  activeIcon,
                )
              else
                Icon(
                  isSelected ? activeIcon : icon,
                  color: isSelected ? color : inactiveColor,
                  size: 20,
                ),
              if (showBadge)
                Positioned(
                  right: -6,
                  top: -4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF43F5E),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: Theme.of(context).cardColor,
                        width: 1.4,
                      ),
                    ),
                    constraints:
                        const BoxConstraints(minWidth: 14, minHeight: 14),
                    child: badgeCount > 0
                        ? Center(
                            child: Text(
                              badgeCount > 99 ? '99+' : '$badgeCount',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 8.5,
                                fontWeight: FontWeight.w800,
                                height: 1.1,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          )
                        : null,
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return Expanded(
      child: InkWell(
        onTap: () {
          if (!kIsWeb) HapticFeedback.selectionClick();
          if (index == 1) {
            ref.read(chatProvider.notifier).loadConversations();
          }
          if (index == 2 && currentIndex == 2) {
            CreatePostSheet.show(context);
            return;
          }
          _goBranch(index);
        },
        splashColor: color.withValues(alpha: 0.10),
        highlightColor: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            iconSlot,
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.text(
                fontSize: 10,
                height: 1.05,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected ? color : inactiveColor,
                letterSpacing: -0.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DashboardView extends ConsumerStatefulWidget {
  final String? userName;
  const DashboardView({super.key, this.userName});

  @override
  ConsumerState<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends ConsumerState<DashboardView>
    with WidgetsBindingObserver {
  bool _isAdmin = false;
  String? _currentUserId;
  bool _notificationsEnabled = true;
  bool _pulsePhotosOnly = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadUser();
    _checkNotificationStatus();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkNotificationStatus();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _checkNotificationStatus() async {
    if (kIsWeb) return;
    final status = await Permission.notification.status;
    if (mounted) {
      setState(() => _notificationsEnabled = status.isGranted);
    }
  }

  Future<void> _handlePermissionRecovery() async {
    final status = await Permission.notification.status;
    if (status.isPermanentlyDenied) {
      await openAppSettings();
    } else {
      await Permission.notification.request();
    }
    _checkNotificationStatus();
  }

  Future<void> _loadUser() async {
    final canEdit = await AuthService().canEdit;
    final userId = await AuthService().currentUserId;
    if (mounted) {
      setState(() {
        _isAdmin = canEdit;
        _currentUserId = userId;
      });
    }
  }

  Future<void> _refreshAll() async {
    await Future.wait([
      ref.read(dashboardProvider.notifier).loadData(isRefresh: true),
      ref.read(updatesProvider.notifier).loadData(silent: true),
      ref.read(directoryProvider.notifier).loadSmartMatches(),
      ref.read(badgeProvider.notifier).refreshBadges(),
    ]);
  }

  Future<void> _deleteProgramme(String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text("Delete Programme?"),
        content: const Text("Are you sure? This cannot be undone."),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text("Cancel")),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child:
                  const Text("Delete", style: TextStyle(color: Colors.red))),
        ],
      ),
    );

    if (confirm == true) {
      final success =
          await ref.read(eventsProvider.notifier).deleteProgramme(id);
      if (!mounted) return;
      if (success) {
        ref.read(dashboardProvider.notifier).loadData(isRefresh: true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Programme deleted")),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Failed to delete programme."),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _deleteEvent(String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text("Delete Event?"),
        content: const Text("Are you sure? This cannot be undone."),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text("Cancel")),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child:
                  const Text("Delete", style: TextStyle(color: Colors.red))),
        ],
      ),
    );

    if (confirm == true) {
      final success = await ref.read(eventsProvider.notifier).deleteEvent(id);
      if (!mounted) return;
      if (success) {
        ref.read(dashboardProvider.notifier).loadData(isRefresh: true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Event deleted")),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Failed to delete event."),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _openAlumniProfile(Map<String, dynamic> person) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => AlumniDetailScreen(alumniData: person),
      ),
    );
  }

  void _openDirectChat(Map<String, dynamic> person) {
    final String targetId =
        (person['userId'] ?? person['_id'] ?? '').toString();
    if (targetId.isEmpty) return;
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          receiverId: targetId,
          receiverName: person['fullName']?.toString() ?? 'Alumnus',
          receiverProfilePic: person['profilePicture']?.toString(),
          isOnline: person['isOnline'] == true,
          lastSeen: person['lastSeen']?.toString(),
        ),
      ),
    );
  }

  Widget _buildNotificationBanner() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.14),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.45)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.notifications_off_rounded,
              color: Colors.orange, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Notifications Disabled",
                  style: AppFonts.text(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.orange[200] : Colors.orange[900],
                  ),
                ),
                Text(
                  "Enable alerts so you never miss calls or messages.",
                  style: AppFonts.text(
                    fontSize: 11.5,
                    color: isDark ? Colors.orange[100] : Colors.orange[800],
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: _handlePermissionRecovery,
            style: TextButton.styleFrom(
              backgroundColor: Colors.orange,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              minimumSize: Size.zero,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text("Enable",
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildCommunityPulseHeader(
      BuildContext context, int totalPosts, bool isDark) {
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final accentColor = isDark ? Colors.green[300]! : const Color(0xFF1B5E3A);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    "Community Pulse",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.text(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: textColor,
                    ),
                  ),
                ),
                if (totalPosts > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981)
                          .withValues(alpha: isDark ? 0.18 : 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 5.5,
                          height: 5.5,
                          decoration: const BoxDecoration(
                            color: Color(0xFF10B981),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          "LIVE",
                          style: AppFonts.text(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: isDark
                                ? const Color(0xFF34D399)
                                : const Color(0xFF047857),
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          _buildPulseChip(
            label: "All",
            selected: !_pulsePhotosOnly,
            accentColor: accentColor,
            isDark: isDark,
            onTap: () => setState(() => _pulsePhotosOnly = false),
          ),
          const SizedBox(width: 6),
          _buildPulseChip(
            label: "Photos",
            selected: _pulsePhotosOnly,
            accentColor: accentColor,
            isDark: isDark,
            onTap: () => setState(() => _pulsePhotosOnly = true),
          ),
        ],
      ),
    );
  }

  Widget _buildPulseChip({
    required String label,
    required bool selected,
    required Color accentColor,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? accentColor
              : (isDark ? Colors.grey[850] : Colors.grey[200]),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: AppFonts.text(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: selected
                ? (isDark ? Colors.black : Colors.white)
                : (isDark ? Colors.grey[300] : Colors.grey[700]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;
    final primaryColor = Theme.of(context).primaryColor;
    final accentColor = isDark ? Colors.green[300]! : primaryColor;

    final dashboardState = ref.watch(dashboardProvider);
    final updatesState = ref.watch(updatesProvider);
    final directoryState = ref.watch(directoryProvider);
    final bool canEditContent = _isAdmin || ref.watch(eventsProvider).isAdmin;

    final filteredAlumni = dashboardState.topAlumni.where((alumni) {
      if (alumni is! Map) return false;
      final String id = (alumni['userId'] ?? alumni['_id'] ?? '').toString();
      return id.isNotEmpty && id != _currentUserId;
    }).toList();

    final int onlineCount = filteredAlumni
        .where((a) => a is Map && a['isOnline'] == true)
        .length;

    final pulsePosts = updatesState.posts
        .whereType()
        .map((p) => Map<String, dynamic>.from(p))
        .where((p) {
      if (!_pulsePhotosOnly) return true;
      return p['mediaType'] != null && p['mediaType'] != 'none';
    }).take(8).toList();

    if (dashboardState.isLoading &&
        filteredAlumni.isEmpty &&
        updatesState.posts.isEmpty) {
      return Scaffold(
        backgroundColor: scaffoldBg,
        body: const SafeArea(child: DashboardSkeleton()),
      );
    }

    final Widget composerCard = HomeWelcomeComposerCard(
      fullName: dashboardState.fullName,
      profileImage: dashboardState.profileImage,
      programme: dashboardState.programme,
      year: dashboardState.year,
      onlineCount: onlineCount,
      completionPercent: dashboardState.profileCompletionPercent,
      isProfileComplete: dashboardState.isProfileComplete,
      onCreatePost: () => CreatePostSheet.show(context),
      onOpenEvents: () => context.push('/events'),
      onOpenProfile: () => context.go('/profile'),
      onCompleteProfile: () async {
        final existing = ref.read(profileProvider).userProfile;
        final profile = (existing != null && existing.isNotEmpty)
            ? existing
            : (await AuthService().getCachedUser() ?? <String, dynamic>{});
        if (!context.mounted) return;
        Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute(
            builder: (_) => EditProfileScreen(userData: profile),
          ),
        );
      },
    );

    final Widget activeNetworkStrip = HomeActiveNetworkStrip(
      alumni: filteredAlumni,
      onTapAlumnus: _openAlumniProfile,
      onSeeAll: () => context.go('/directory'),
    );

    Widget buildSmartMatches({bool isSidebar = false}) =>
        HomeSmartMatchesCarousel(
          matches: directoryState.smartMatches,
          currentUserId: _currentUserId,
          onTapProfile: _openAlumniProfile,
          onTapMessage: _openDirectChat,
          onSeeDirectory: () => context.go('/directory'),
          isSidebar: isSidebar,
        );

    Widget buildEvents({bool isSidebar = false}) => HomeEventsCarousel(
          events: dashboardState.events,
          canEditContent: canEditContent,
          onAddEvent: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute(
              builder: (_) => const AddContentScreen(type: 'Event'),
            ),
          ),
          onSeeAllEvents: () => context.push('/events'),
          onTapEvent: (safeData) =>
              Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute(
              builder: (_) => EventDetailScreen(eventData: safeData),
            ),
          ),
          onDeleteEvent: _deleteEvent,
          isSidebar: isSidebar,
        );

    Widget buildProgrammes({bool isSidebar = false}) => HomeProgrammesCarousel(
          programmes: dashboardState.programmes,
          canEditContent: canEditContent,
          onAddProgramme: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute(
              builder: (_) => const AddContentScreen(type: 'Programme'),
            ),
          ),
          onTapProgramme: (data) =>
              Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute(
              builder: (_) => ProgrammeDetailScreen(programme: data),
            ),
          ),
          onDeleteProgramme: _deleteProgramme,
          isSidebar: isSidebar,
        );

    Widget buildFramedPost(Map<String, dynamic> post) => Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.grey.withValues(alpha: 0.16),
            ),
            boxShadow: [
              if (!isDark)
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: PostCard(
              post: post,
              isAdmin: updatesState.isAdmin,
              myId: updatesState.currentUserId,
              showBottomDivider: false,
            ),
          ),
        );

    final Widget emptyPulseCard = Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.grey.withValues(alpha: 0.16),
        ),
      ),
      child: Column(
        children: [
          Icon(Icons.forum_outlined, size: 36, color: accentColor),
          const SizedBox(height: 10),
          Text(
            _pulsePhotosOnly
                ? "No photo updates yet"
                : "Start the conversation",
            style: AppFonts.text(
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            "Share news, career milestones, or memories with fellow ASCON alumni.",
            textAlign: TextAlign.center,
            style: AppFonts.text(fontSize: 12.5, color: Colors.grey),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: () => CreatePostSheet.show(context),
            icon: const Icon(Icons.edit_rounded, size: 16),
            label: const Text("Create First Update"),
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
        ],
      ),
    );

    final Widget exploreFeedButton = Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: () => context.go('/updates'),
          icon: Icon(Icons.explore_rounded, size: 18, color: accentColor),
          label: Text(
            "Explore Full Community Feed",
            style: AppFonts.text(
              fontWeight: FontWeight.w800,
              color: accentColor,
            ),
          ),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 12),
            side: BorderSide(color: accentColor.withValues(alpha: 0.45)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ),
    );

    final Widget? errorBanner = dashboardState.errorMessage != null
        ? Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(16, 6, 16, 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.redAccent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              dashboardState.errorMessage!,
              style: const TextStyle(
                color: Colors.redAccent,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
          )
        : null;

    return Scaffold(
      backgroundColor: scaffoldBg,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final bool isWideScreen = constraints.maxWidth >= 900;

            if (isWideScreen) {
              final double contentWidth =
                  constraints.maxWidth.clamp(900.0, 1160.0);
              final double sidebarWidth =
                  (contentWidth * 0.34).clamp(320.0, 400.0);

              return Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1160),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // LEFT / MAIN SCROLLING FEED
                      Expanded(
                        child: RefreshIndicator(
                          onRefresh: _refreshAll,
                          color: primaryColor,
                          child: SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(8, 8, 4, 100),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (errorBanner != null) errorBanner,
                                if (!_notificationsEnabled && !kIsWeb)
                                  _buildNotificationBanner(),
                                composerCard,
                                activeNetworkStrip,
                                _buildCommunityPulseHeader(
                                  context,
                                  updatesState.posts.length,
                                  isDark,
                                ),
                                if (updatesState.isLoading &&
                                    pulsePosts.isEmpty)
                                  const Padding(
                                    padding:
                                        EdgeInsets.symmetric(vertical: 28),
                                    child: Center(
                                        child: CircularProgressIndicator()),
                                  )
                                else if (pulsePosts.isEmpty)
                                  emptyPulseCard
                                else
                                  ...pulsePosts.map(buildFramedPost),
                                if (updatesState.posts.isNotEmpty)
                                  exploreFeedButton,
                              ],
                            ),
                          ),
                        ),
                      ),

                      // RIGHT STICKY DISCOVERY & COMMUNITY RAIL
                      SizedBox(
                        width: sidebarWidth,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(0, 8, 8, 100),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 2),
                              const ChapterCard(),
                              buildSmartMatches(isSidebar: true),
                              buildEvents(isSidebar: true),
                              buildProgrammes(isSidebar: true),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            // MOBILE (< 900px): Feed-first retention flow with interleaved discovery
            final topPulsePosts = pulsePosts.take(2).toList();
            final remainingPulsePosts = pulsePosts.skip(2).toList();

            return RefreshIndicator(
              onRefresh: _refreshAll,
              color: primaryColor,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (errorBanner != null) errorBanner,
                        if (!_notificationsEnabled && !kIsWeb)
                          _buildNotificationBanner(),
                        composerCard,
                        activeNetworkStrip,
                        const ChapterCard(),
                        _buildCommunityPulseHeader(
                          context,
                          updatesState.posts.length,
                          isDark,
                        ),
                      ],
                    ),
                  ),
                  if (updatesState.isLoading && pulsePosts.isEmpty)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    )
                  else if (pulsePosts.isEmpty)
                    SliverToBoxAdapter(child: emptyPulseCard)
                  else
                    SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) =>
                            buildFramedPost(topPulsePosts[index]),
                        childCount: topPulsePosts.length,
                      ),
                    ),
                  SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        buildSmartMatches(isSidebar: false),
                        buildEvents(isSidebar: false),
                        buildProgrammes(isSidebar: false),
                        if (remainingPulsePosts.isNotEmpty)
                          const SizedBox(height: 14),
                      ],
                    ),
                  ),
                  if (remainingPulsePosts.isNotEmpty)
                    SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) =>
                            buildFramedPost(remainingPulsePosts[index]),
                        childCount: remainingPulsePosts.length,
                      ),
                    ),
                  if (updatesState.posts.isNotEmpty)
                    SliverToBoxAdapter(child: exploreFeedButton),
                  const SliverPadding(padding: EdgeInsets.only(bottom: 100)),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}