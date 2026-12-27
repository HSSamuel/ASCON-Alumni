import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

import '../services/data_service.dart';
import '../services/auth_service.dart';
import '../services/socket_service.dart';

class DashboardState {
  final bool isLoading;
  final String? errorMessage;
  final List<dynamic> events;
  final List<dynamic> programmes;
  final List<dynamic> topAlumni;
  final List<dynamic> birthdays;
  final String profileImage;
  final String programme;
  final String year;
  final String firstName;
  final String fullName;
  final double profileCompletionPercent;
  final bool isProfileComplete;

  const DashboardState({
    this.isLoading = true,
    this.errorMessage,
    this.events = const [],
    this.programmes = const [],
    this.topAlumni = const [],
    this.birthdays = const [],
    this.profileImage = "",
    this.programme = "Member",
    this.year = "....",
    this.firstName = "Alumni",
    this.fullName = "Alumni",
    this.profileCompletionPercent = 0.0,
    this.isProfileComplete = false,
  });

  DashboardState copyWith({
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
    List<dynamic>? events,
    List<dynamic>? programmes,
    List<dynamic>? topAlumni,
    List<dynamic>? birthdays,
    String? profileImage,
    String? programme,
    String? year,
    String? firstName,
    String? fullName,
    double? profileCompletionPercent,
    bool? isProfileComplete,
  }) {
    return DashboardState(
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      events: events ?? this.events,
      programmes: programmes ?? this.programmes,
      topAlumni: topAlumni ?? this.topAlumni,
      birthdays: birthdays ?? this.birthdays,
      profileImage: profileImage ?? this.profileImage,
      programme: programme ?? this.programme,
      year: year ?? this.year,
      firstName: firstName ?? this.firstName,
      fullName: fullName ?? this.fullName,
      profileCompletionPercent: profileCompletionPercent ?? this.profileCompletionPercent,
      isProfileComplete: isProfileComplete ?? this.isProfileComplete,
    );
  }
}

class DashboardNotifier extends StateNotifier<DashboardState> {
  final DataService _dataService = DataService();
  final AuthService _authService = AuthService();
  final SocketService _socket = SocketService(); // ✅ Inject Socket Service
  
  StreamSubscription? _statusSubscription; // ✅ Add subscription to prevent memory leaks
  Future<void>? _loadInFlight;
  bool _pendingRefresh = false;
  Box? get _cacheBox =>
      Hive.isBoxOpen('ascon_cache') ? Hive.box('ascon_cache') : null;

  DashboardNotifier() : super(const DashboardState()) {
    loadData();
    _setupPresenceListener(); // ✅ Initialize the real-time listener
  }

  @override
  void dispose() {
    _statusSubscription?.cancel(); // ✅ Clean up the listener when the ViewModel is destroyed
    super.dispose();
  }

  // ✅ ACTIVE PRESENCE SYNC: Automatically refreshes the UI online dots whenever backend broadcasts.
  void _setupPresenceListener() {
    _statusSubscription = _socket.userStatusStream.listen((data) {
      if (!mounted || data['userId'] == null) return;

      final String userId = data['userId'].toString();
      final bool isOnline = data['isOnline'] == true;
      final dynamic lastSeen = data['lastSeen'];

      bool changed = false;
      final updatedTopAlumni = state.topAlumni.map((item) {
        final Map<String, dynamic> map =
            item is Map ? Map<String, dynamic>.from(item) : {};
        final String uid = (map['userId'] ?? map['_id'] ?? '').toString();

        if (uid == userId &&
            (map['isOnline'] != isOnline ||
                (lastSeen != null && map['lastSeen'] != lastSeen))) {
          changed = true;
          map['isOnline'] = isOnline;
          if (lastSeen != null) map['lastSeen'] = lastSeen;
        }
        return map;
      }).toList();

      if (changed) {
        state = state.copyWith(topAlumni: updatedTopAlumni);
      }
    });
  }

  Future<void> loadData({bool isRefresh = false}) async {
    if (_loadInFlight != null) {
      if (isRefresh) _pendingRefresh = true;
      await _loadInFlight;
      if (_pendingRefresh && mounted) {
        _pendingRefresh = false;
        return loadData(isRefresh: true);
      }
      return;
    }
    _loadInFlight = _performLoadData(isRefresh: isRefresh)
        .whenComplete(() => _loadInFlight = null);
    return _loadInFlight!;
  }

  Future<void> _performLoadData({bool isRefresh = false}) async {
    const String cacheKey = 'dashboard_data_cache';
    final prefs = await SharedPreferences.getInstance();
    
    if (!mounted) return;

    Map<String, dynamic>? userMap;
    try {
      userMap = await _authService.getCachedUser();
    } catch (_) {}
    if (!mounted) return;

    final String cachedUserFullName =
        (userMap?['fullName'] ?? '').toString().trim();
    String cachedName = (prefs.getString('user_name') ?? '').trim();
    if (cachedName.isEmpty || cachedName == 'Alumni') {
      cachedName =
          cachedUserFullName.isNotEmpty ? cachedUserFullName : state.fullName;
    }

    final String rawLocalProg =
        (userMap?['programmeTitle'] ?? '').toString().trim();
    final String customLocalProg =
        (userMap?['customProgramme'] ?? '').toString().trim();
    String localProgramme =
        (rawLocalProg == 'Other' && customLocalProg.isNotEmpty)
            ? customLocalProg
            : rawLocalProg;
    if (localProgramme.isEmpty) localProgramme = "Member";

    if (!isRefresh) {
      final String? cachedDataStr = _cacheBox?.get(cacheKey);
      if (cachedDataStr != null) {
        try {
          final Map<String, dynamic> cachedData = jsonDecode(cachedDataStr);
          final List<dynamic> safeTopAlumni =
              ((cachedData['topAlumni'] as List?) ?? []).map((u) {
            if (u is Map) {
              return {...Map<String, dynamic>.from(u), 'isOnline': false};
            }
            return u;
          }).toList();
          state = state.copyWith(
            isLoading: false,
            clearError: true,
            fullName: cachedName,
            firstName: cachedName.split(" ")[0],
            events: cachedData['events'] ?? [],
            programmes: cachedData['programmes'] ?? [],
            topAlumni: safeTopAlumni,
            profileImage: cachedData['profileImage'] ?? "",
            programme: cachedData['programme'] ?? localProgramme,
            year: cachedData['year'] ?? "....",
            profileCompletionPercent:
                (cachedData['profileCompletionPercent'] ?? 0.0).toDouble(),
            isProfileComplete: cachedData['isProfileComplete'] ?? false,
          );
        } catch (e) {
          debugPrint("Dashboard Cache read error: $e");
        }
      } else {
        state = state.copyWith(
          isLoading: true,
          clearError: true,
          fullName: cachedName,
          programme: localProgramme,
        );
      }
    } else {
      state = state.copyWith(fullName: cachedName, clearError: true);
    }

    final connectivityResult = await (Connectivity().checkConnectivity());
    if (!mounted) return;
    
    if (connectivityResult.contains(ConnectivityResult.none)) {
      if (state.isLoading) state = state.copyWith(isLoading: false);
      return; 
    }

    try {
      final String? myId = await _authService.currentUserId;
      if (!mounted) return;

      Future<T?> safeFetch<T>(Future<T> future) async {
        try {
          return await future;
        } catch (_) {
          return null;
        }
      }

      final results = await Future.wait<dynamic>([
        safeFetch(_dataService.fetchEvents()),
        safeFetch(_authService.getProgrammes(throwOnError: true)),
        safeFetch(_dataService.fetchProfile()),
        safeFetch(_dataService.fetchDirectory(query: "", throwOnError: true)),
      ]).timeout(const Duration(seconds: 25));

      if (!mounted) return;

      if (results.every((r) => r == null)) {
        state = state.copyWith(
          isLoading: false,
          errorMessage:
              "Unable to reach server. Showing cached data if available.",
        );
        return;
      }

      var fetchedEvents = results[0] is Iterable
          ? List.from(results[0] as Iterable)
          : List.from(state.events);
      fetchedEvents.sort((a, b) {
        final dateA = DateTime.tryParse(
                (a is Map ? a['date'] : '')?.toString() ?? '') ??
            DateTime(2000);
        final dateB = DateTime.tryParse(
                (b is Map ? b['date'] : '')?.toString() ?? '') ??
            DateTime(2000);
        return dateB.compareTo(dateA);
      });

      var fetchedProgrammes = results[1] is Iterable
          ? List.from(results[1] as Iterable)
          : List.from(state.programmes);
      fetchedProgrammes.sort((a, b) {
        final idA = (a is Map) ? (a['_id'] ?? a['id'] ?? '').toString() : '';
        final idB = (b is Map) ? (b['_id'] ?? b['id'] ?? '').toString() : '';
        return idB.compareTo(idA);
      });

      String profileImage = state.profileImage;
      String programme = state.programme;
      String year = state.year;
      String fullName = cachedName;
      String firstName = fullName.split(" ").isNotEmpty ? fullName.split(" ")[0] : "Alumni";
      double profileCompletionPercent = state.profileCompletionPercent;
      bool isProfileComplete = state.isProfileComplete;

      final profile = results[2] is Map ? results[2] as Map<dynamic, dynamic> : null;
      
      if (profile != null) {
        profileImage =
            profile['profilePicture']?.toString() ?? state.profileImage;
        final String rawProg =
            profile['programmeTitle']?.toString().trim() ?? "";
        final String customProg =
            profile['customProgramme']?.toString().trim() ?? "";
        final String resolvedProgramme =
            (rawProg == "Other" && customProg.isNotEmpty)
                ? customProg
                : rawProg;
        programme =
            resolvedProgramme.isNotEmpty ? resolvedProgramme : state.programme;
        year = profile['yearOfAttendance']?.toString() ?? state.year;

        if (profile['fullName'] != null &&
            profile['fullName'].toString().trim().isNotEmpty) {
          fullName = profile['fullName'].toString();
          firstName = fullName.split(" ")[0];
          await prefs.setString('user_name', fullName);
        }

        var rawPercent = profile['profileCompletionPercent'];
        if (rawPercent != null) {
          if (rawPercent is num) {
            profileCompletionPercent = rawPercent.toDouble();
          } else if (rawPercent is String) profileCompletionPercent = double.tryParse(rawPercent) ?? 0.0;
        }
        
        var rawIsComplete = profile['isProfileComplete'];
        if (rawIsComplete is bool) {
          isProfileComplete = rawIsComplete;
        } else if (rawIsComplete is String) isProfileComplete = rawIsComplete.toLowerCase() == 'true';
      }

      var fetchedAlumni = results[3] is Iterable
          ? List.from(results[3] as Iterable)
          : List.from(state.topAlumni);
      if (myId != null) {
        fetchedAlumni.removeWhere((user) {
          if (user is! Map) return false;
          return (user['_id'] ?? user['userId']).toString() == myId;
        });
      }
      
      final onlinePeers =
          fetchedAlumni.where((u) => u is Map && u['isOnline'] == true).toList();
      final offlinePeers =
          fetchedAlumni.where((u) => u is! Map || u['isOnline'] != true).toList();
      if (state.topAlumni.isEmpty || isRefresh) {
        onlinePeers.shuffle();
        offlinePeers.shuffle();
      }
      final topAlumni = [...onlinePeers, ...offlinePeers].take(20).toList(); 

      await _cacheBox?.put(cacheKey, jsonEncode({
        'events': fetchedEvents,
        'programmes': fetchedProgrammes,
        'topAlumni': topAlumni,
        'profileImage': profileImage,
        'programme': programme,
        'year': year,
        'profileCompletionPercent': profileCompletionPercent,
        'isProfileComplete': isProfileComplete,
      }));
      
      if (!mounted) return;

      state = state.copyWith(
        isLoading: false,
        clearError: true,
        events: fetchedEvents,
        programmes: fetchedProgrammes,
        topAlumni: topAlumni,
        profileImage: profileImage,
        programme: programme,
        year: year,
        firstName: firstName,
        fullName: fullName,
        profileCompletionPercent: profileCompletionPercent,
        isProfileComplete: isProfileComplete,
      );

    } catch (e) {
      debugPrint("⚠️ Error loading dashboard data: $e");
      if (!mounted) return;
      String readableError = "Unable to sync data. Please pull down to refresh.";
      if (e is TimeoutException) readableError = "Network timeout.";
      
      if (state.events.isEmpty) {
        state = state.copyWith(isLoading: false, errorMessage: readableError);
      } else {
        state = state.copyWith(isLoading: false);
      }
    }
  }
}

final dashboardProvider =
    StateNotifierProvider<DashboardNotifier, DashboardState>((ref) {
  return DashboardNotifier();
});