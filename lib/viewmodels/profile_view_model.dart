import 'dart:async';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../config/storage_config.dart';
import '../services/data_service.dart';
import '../services/auth_service.dart';
import '../services/socket_service.dart';
import 'events_view_model.dart';
import 'updates_view_model.dart';

class ProfileState {
  final Map<String, dynamic>? userProfile;
  final bool isLoading;
  final bool isOnline;
  final String? lastSeen;
  final double completionPercent;

  const ProfileState({
    this.userProfile,
    this.isLoading = false,
    this.isOnline = false,
    this.lastSeen,
    this.completionPercent = 0.0,
  });

  ProfileState copyWith({
    Map<String, dynamic>? userProfile,
    bool? isLoading,
    bool? isOnline,
    String? lastSeen,
    bool clearLastSeen = false,
    double? completionPercent,
  }) {
    return ProfileState(
      userProfile: userProfile ?? this.userProfile,
      isLoading: isLoading ?? this.isLoading,
      isOnline: isOnline ?? this.isOnline,
      lastSeen: clearLastSeen ? null : (lastSeen ?? this.lastSeen),
      completionPercent: completionPercent ?? this.completionPercent,
    );
  }
}

class ProfileNotifier extends StateNotifier<ProfileState> {
  final Ref _ref;
  final DataService _dataService = DataService();
  final AuthService _authService = AuthService();
  Box? get _cacheBox =>
      Hive.isBoxOpen('ascon_cache') ? Hive.box('ascon_cache') : null;

  StreamSubscription? _statusSubscription;
  StreamSubscription? _socketReadySub;

  ProfileNotifier(this._ref) : super(const ProfileState()) {
    _socketReadySub = SocketService().onSocketReady.listen((_) {
      if (!mounted) return;
      final connected = SocketService().socket?.connected == true;
      if (!connected) return;
      final uid =
          (state.userProfile?['userId'] ?? state.userProfile?['_id'])
              ?.toString();
      final myId = SocketService().currentUserId;
      if (uid != null && myId != null && uid == myId) {
        state = state.copyWith(
          isOnline: true,
          clearLastSeen: true,
        );
      }
    });
    loadProfile();
  }

  @override
  void dispose() {
    _statusSubscription?.cancel();
    _socketReadySub?.cancel();
    super.dispose();
  }

  Future<void> loadProfile({bool isRefresh = false, bool showSkeleton = false}) async {
    const String cacheKey = 'user_profile_cache';

    if (showSkeleton && mounted) {
      state = state.copyWith(isLoading: true);
    }

    if (!isRefresh && !showSkeleton) {
      final String? cachedProfileStr = _cacheBox?.get(cacheKey);
      if (cachedProfileStr != null) {
        try {
          final Map<String, dynamic> cachedProfile = jsonDecode(cachedProfileStr);
          if (mounted) {
            final bool isSocketConnected =
                SocketService().socket?.connected == true;
            state = state.copyWith(
              userProfile: cachedProfile,
              isLoading: false,
              isOnline: isSocketConnected,
              lastSeen: isSocketConnected
                  ? null
                  : cachedProfile['lastSeen']?.toString(),
              clearLastSeen: isSocketConnected,
              completionPercent: _calculateCompletion(cachedProfile),
            );
          }
          final cachedUid =
              (cachedProfile['userId'] ?? cachedProfile['_id'])?.toString();
          if (cachedUid != null && cachedUid.isNotEmpty) {
            _listenToSocket(cachedUid);
          }
        } catch (e) {
          debugPrint("Profile Cache read error: $e");
        }
      } else {
        if (mounted) state = state.copyWith(isLoading: true);
      }
    }

    try {
      final profile = await _dataService.fetchProfile();
      
      // ✅ FIX: Instantly exit if the user closed the screen while loading
      if (!mounted) return; 
      
      if (profile != null) {
        bool isOnline = profile['isOnline'] == true;
        String? lastSeen = profile['lastSeen']?.toString();
        final percent = _calculateCompletion(profile);

        await _cacheBox?.put(cacheKey, jsonEncode(profile));

        // Keep cached_user in sync so admin/editor role updates apply without re-login
        try {
          final existingCached = await _authService.getCachedUser() ?? {};
          final mergedCached = {
            ...existingCached,
            'id': profile['userId'] ?? profile['_id'] ?? existingCached['id'],
            'fullName': profile['fullName'] ?? existingCached['fullName'],
            'email': profile['email'] ?? existingCached['email'],
            'isAdmin': profile['isAdmin'] ?? existingCached['isAdmin'] ?? false,
            'canEdit': profile['canEdit'] ?? existingCached['canEdit'] ?? false,
            'profilePicture':
                profile['profilePicture'] ?? existingCached['profilePicture'],
            'alumniId': profile['alumniId'] ?? existingCached['alumniId'],
            'yearOfAttendance': profile['yearOfAttendance'] ??
                existingCached['yearOfAttendance'],
            'programmeTitle':
                profile['programmeTitle'] ?? existingCached['programmeTitle'],
            'customProgramme':
                profile['customProgramme'] ?? existingCached['customProgramme'],
            'hasSeenWelcome': profile['hasSeenWelcome'] ??
                existingCached['hasSeenWelcome'] ??
                false,
          };
          final bool roleChanged =
              mergedCached['isAdmin'] != existingCached['isAdmin'] ||
                  mergedCached['canEdit'] != existingCached['canEdit'];
          await StorageConfig.storage
              .write(key: 'cached_user', value: jsonEncode(mergedCached));
          if (roleChanged && mounted) {
            _ref.read(eventsProvider.notifier).checkAdmin();
            _ref.read(updatesProvider.notifier).refreshPermissions();
          }
        } catch (e) {
          debugPrint("⚠️ Failed to sync cached_user: $e");
        }

        if (!mounted) return;

        // 🛡️ THE "SELF-PRESENCE" PARADOX FIX 🛡️
        // ✅ FIX 1: Check userId before _id so it properly matches Auth ID
        final String? targetUserId =
            (profile['userId'] ?? profile['_id'])?.toString();
        final String? myId = SocketService().currentUserId;

        if (myId != null && targetUserId == myId) {
          // If it's MY profile, ignore the database. My physical connection is the source of truth.
          final isPhysicallyConnected = SocketService().socket?.connected == true;
          isOnline = isPhysicallyConnected;
          // ✅ FIX 2: Generate valid ISO date string instead of 'Just now' to prevent parsing crash
          lastSeen = isPhysicallyConnected ? null : DateTime.now().toIso8601String();
        } else {
          // The standard Stale Data Guard for checking OTHER users
          if (state.isOnline && !isOnline) {
            isOnline = true;
            lastSeen = null;
          }
        }

        state = state.copyWith(
          userProfile: profile,
          isLoading: false,
          isOnline: isOnline,
          lastSeen: lastSeen,
          clearLastSeen: lastSeen == null,
          completionPercent: percent,
        );
        
        final resolvedUid =
            (profile['userId'] ?? profile['_id'])?.toString();
        if (resolvedUid != null && resolvedUid.isNotEmpty) {
          _listenToSocket(resolvedUid);
        }
      } else {
        state = state.copyWith(isLoading: false);
      }
    } catch (e) {
      debugPrint("Network fetch failed, relying on cache: $e");
      if (mounted) state = state.copyWith(isLoading: false);
    }
  }

  void _handleDirectPresenceUpdate(dynamic data) {
    if (!mounted || data == null) return;
    
    // ✅ FIX 1: Check userId before _id
    final targetUserId = state.userProfile?['userId'] ?? state.userProfile?['_id'];
    
    if (targetUserId != null && data['userId'] == targetUserId) {
      bool incomingOnline = data['isOnline'] == true;
      String? incomingLastSeen = incomingOnline ? null : data['lastSeen']?.toString();

      // 🛡️ THE "SELF-PRESENCE" PARADOX FIX (Socket Broadcasts) 🛡️
      final myId = SocketService().currentUserId;
      if (targetUserId == myId) {
        final isPhysicallyConnected = SocketService().socket?.connected == true;
        incomingOnline = isPhysicallyConnected;
        // ✅ FIX 2: Generate valid ISO date string
        incomingLastSeen = isPhysicallyConnected ? null : DateTime.now().toIso8601String();
      }

      state = state.copyWith(
        isOnline: incomingOnline,
        lastSeen: incomingLastSeen,
        clearLastSeen: incomingLastSeen == null,
      );
    }
  }

  void refreshPresence() {
    // ✅ FIX 1: Check userId before _id
    final targetUserId =
        (state.userProfile?['userId'] ?? state.userProfile?['_id'])?.toString();
    if (targetUserId != null && targetUserId.isNotEmpty) {
      _requestPresence(targetUserId);
    }
  }

  void _requestPresence(String userId) {
    try {
      SocketService().checkUserStatus(userId);
    } catch (e) {
      debugPrint("Profile presence request error: $e");
    }
  }

  void _listenToSocket(String? userId) {
    if (userId == null || userId.isEmpty) return;
    _statusSubscription?.cancel();
    _statusSubscription =
        SocketService().userStatusStream.listen(_handleDirectPresenceUpdate);
  }

  double _calculateCompletion(Map<String, dynamic> data) {
    int total = 5;
    int filled = 0;

    if (data['profilePicture'] != null &&
        data['profilePicture'].toString().trim().isNotEmpty) {
      filled++;
    }
    if (data['jobTitle'] != null &&
        data['jobTitle'].toString().trim().isNotEmpty) {
      filled++;
    }
    if (data['organization'] != null &&
        data['organization'].toString().trim().isNotEmpty) {
      filled++;
    }
    if (data['bio'] != null &&
        data['bio'].toString().trim().isNotEmpty) {
      filled++;
    }
    if (data['yearOfAttendance'] != null &&
        data['yearOfAttendance'].toString().trim().isNotEmpty) {
      filled++;
    }

    return filled / total;
  }

  Future<void> logout() async {
    // AuthService.logout() handles remote logout, socket disconnect, cache clear, and navigation
    await _authService.logout();
  }
}

final profileProvider =
    StateNotifierProvider<ProfileNotifier, ProfileState>((ref) {
  return ProfileNotifier(ref);
});