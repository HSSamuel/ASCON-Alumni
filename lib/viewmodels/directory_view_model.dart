import 'dart:async';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

import '../services/api_client.dart';
import '../services/data_service.dart';
import '../services/socket_service.dart';

class DirectoryState {
  final List<dynamic> allAlumni;
  final List<dynamic> searchResults;
  final Map<String, List<dynamic>> groupedAlumni;
  final List<dynamic> smartMatches;

  final bool isLoadingDirectory;
  final bool isLoadingMore;
  final bool isLoadingMatches;
  final int currentPage;
  final bool hasMore;
  final String activeFilter;
  final String? errorMessage;

  const DirectoryState({
    this.allAlumni = const [],
    this.searchResults = const [],
    this.groupedAlumni = const {},
    this.smartMatches = const [],
    this.isLoadingDirectory = false,
    this.isLoadingMore = false,
    this.isLoadingMatches = false,
    this.currentPage = 1,
    this.hasMore = false,
    this.activeFilter = "All",
    this.errorMessage,
  });

  DirectoryState copyWith({
    List<dynamic>? allAlumni,
    List<dynamic>? searchResults,
    Map<String, List<dynamic>>? groupedAlumni,
    List<dynamic>? smartMatches,
    bool? isLoadingDirectory,
    bool? isLoadingMore,
    bool? isLoadingMatches,
    int? currentPage,
    bool? hasMore,
    String? activeFilter,
    String? errorMessage,
    bool clearError = false,
  }) {
    return DirectoryState(
      allAlumni: allAlumni ?? this.allAlumni,
      searchResults: searchResults ?? this.searchResults,
      groupedAlumni: groupedAlumni ?? this.groupedAlumni,
      smartMatches: smartMatches ?? this.smartMatches,
      isLoadingDirectory: isLoadingDirectory ?? this.isLoadingDirectory,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      isLoadingMatches: isLoadingMatches ?? this.isLoadingMatches,
      currentPage: currentPage ?? this.currentPage,
      hasMore: hasMore ?? this.hasMore,
      activeFilter: activeFilter ?? this.activeFilter,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class DirectoryNotifier extends StateNotifier<DirectoryState> {
  static const int _pageSize = 50;
  final ApiClient _api = ApiClient();
  final DataService _dataService = DataService();
  final SocketService _socket = SocketService();
  StreamSubscription? _statusSubscription;
  Timer? _searchDebounce;
  String _currentQuery = "";
  int _searchSeq = 0;
  int _loadSeq = 0;
  int _allAlumniPage = 1;
  bool _allAlumniHasMore = false;
  Box? get _cacheBox =>
      Hive.isBoxOpen('ascon_cache') ? Hive.box('ascon_cache') : null;

  DirectoryNotifier() : super(const DirectoryState()) {
    init();
  }

  void init() {
    loadDirectory();
    loadSmartMatches();
    _setupPresenceListener();
  }

  void clearState() {
    _searchDebounce?.cancel();
    _currentQuery = "";
    _searchSeq++;
    _loadSeq++;
    if (mounted) {
      state = const DirectoryState();
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _statusSubscription?.cancel();
    super.dispose();
  }

  void _setupPresenceListener() {
    _statusSubscription = _socket.userStatusStream.listen((data) {
      if (!mounted || data['userId'] == null) return;
      final String userId = data['userId'].toString();
      final bool isOnline = data['isOnline'] == true;
      final dynamic lastSeen = data['lastSeen'];

      bool changed = false;
      Map<String, dynamic> updateItem(dynamic item) {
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
      }

      final updatedAll = state.allAlumni.map(updateItem).toList();
      final updatedSearch = state.searchResults.map(updateItem).toList();
      final updatedMatches = state.smartMatches.map(updateItem).toList();

      if (changed) {
        state = state.copyWith(
          allAlumni: updatedAll,
          searchResults: updatedSearch,
          smartMatches: updatedMatches,
          groupedAlumni: _groupUsersByYear(updatedSearch),
        );
      }
    });
  }

  void setFilter(String filter) {
    if (state.activeFilter == filter) return;
    _searchDebounce?.cancel();
    _searchSeq++;
    _allAlumniPage = 1;
    _allAlumniHasMore = false;
    state = state.copyWith(
      activeFilter: filter,
      currentPage: 1,
      hasMore: false,
      isLoadingMore: false,
      clearError: true,
    );
    loadDirectory(query: _currentQuery);
  }

  Future<void> refresh() async {
    await Future.wait([
      loadDirectory(query: _currentQuery),
      loadSmartMatches(),
    ]);
  }

  Future<void> loadDirectory({String? query}) async {
    final String effectiveQuery = (query ?? _currentQuery).trim();
    final String activeFilter = state.activeFilter;
    final int reqSeq = ++_loadSeq;

    final String cacheKey = 'dir_cache_$activeFilter';
    final String timeKey = 'dir_cache_time_$activeFilter';

    if (effectiveQuery.isEmpty) {
      final String? cachedDataString = _cacheBox?.get(cacheKey);
      final int? cacheTimestamp = _cacheBox?.get(timeKey);

      bool isCacheValid = false;

      if (cachedDataString != null && cacheTimestamp != null) {
        final now = DateTime.now().millisecondsSinceEpoch;
        if (now - cacheTimestamp < 604800000) {
          isCacheValid = true;
          try {
            final List<dynamic> decoded = jsonDecode(cachedDataString);
            // Never show days-old cached green online dots before live sync completes
            final List<dynamic> cachedList = decoded.map((u) {
              if (u is Map) {
                return {...Map<String, dynamic>.from(u), 'isOnline': false};
              }
              return u;
            }).toList();
            if (mounted && reqSeq == _loadSeq) {
              state = state.copyWith(
                allAlumni: cachedList,
                searchResults: cachedList,
                groupedAlumni: _groupUsersByYear(cachedList),
                isLoadingDirectory: false,
              );
            }
          } catch (e) {
            isCacheValid = false;
          }
        } else {
          _cacheBox?.delete(cacheKey);
          _cacheBox?.delete(timeKey);
        }
      }

      if (!isCacheValid && state.allAlumni.isEmpty) {
        state = state.copyWith(isLoadingDirectory: true);
      }
    }

    final connectivityResult = await (Connectivity().checkConnectivity());
    final bool isOffline = connectivityResult.contains(ConnectivityResult.none);

    if (isOffline) {
      if (mounted && state.isLoadingDirectory) {
        state = state.copyWith(isLoadingDirectory: false);
      }
      return;
    }

    try {
      String endpoint =
          '/api/directory?page=1&limit=$_pageSize&search=${Uri.encodeQueryComponent(effectiveQuery)}';
      if (activeFilter == "Classmates") endpoint += '&classmates=true';

      final response = await _api.get(endpoint);
      if (!mounted || reqSeq != _loadSeq || state.activeFilter != activeFilter) {
        return;
      }

      if (response['success'] == true) {
        final dynamic rawData = response['data'];
        List<dynamic> list = [];
        bool hasMore = false;

        if (rawData is List) {
          list = rawData;
          hasMore = list.length >= _pageSize;
        } else if (rawData is Map && rawData['data'] is List) {
          list = rawData['data'];
          hasMore = rawData['hasMore'] == true ||
              (rawData['hasMore'] == null && list.length >= _pageSize);
        }

        if (effectiveQuery.isEmpty) {
          await _cacheBox?.put(cacheKey, jsonEncode(list));
          await _cacheBox?.put(timeKey, DateTime.now().millisecondsSinceEpoch);
        }

        if (mounted && reqSeq == _loadSeq) {
          if (effectiveQuery.isEmpty) {
            _allAlumniPage = 1;
            _allAlumniHasMore = hasMore;
          }
          state = state.copyWith(
            allAlumni: effectiveQuery.isEmpty ? list : state.allAlumni,
            searchResults: list,
            groupedAlumni: _groupUsersByYear(list),
            currentPage: 1,
            hasMore: hasMore,
            isLoadingDirectory: false,
            isLoadingMore: false,
            clearError: true,
          );
        }
      }
    } catch (e) {
      if (mounted && reqSeq == _loadSeq) {
        state = state.copyWith(
          isLoadingDirectory: false,
          errorMessage: state.allAlumni.isEmpty
              ? "Could not load directory. Pull down to retry."
              : null,
        );
      }
    }
  }

  Future<void> loadMore() async {
    if (!mounted ||
        state.isLoadingMore ||
        state.isLoadingDirectory ||
        !state.hasMore ||
        _currentQuery.length == 1) {
      return;
    }

    final int nextPage = state.currentPage + 1;
    final String activeFilter = state.activeFilter;
    final String querySnapshot = _currentQuery;
    final int expectedLoadSeq = _loadSeq;
    final int expectedSearchSeq = _searchSeq;
    state = state.copyWith(isLoadingMore: true);

    try {
      String endpoint = '/api/directory?page=$nextPage&limit=$_pageSize';
      if (querySnapshot.isNotEmpty) {
        endpoint += '&search=${Uri.encodeQueryComponent(querySnapshot)}';
      }
      if (activeFilter == "Classmates") endpoint += '&classmates=true';

      final response = await _api.get(endpoint);
      if (!mounted) return;
      if (expectedLoadSeq != _loadSeq ||
          expectedSearchSeq != _searchSeq ||
          state.activeFilter != activeFilter ||
          _currentQuery != querySnapshot) {
        if (state.isLoadingMore) {
          state = state.copyWith(isLoadingMore: false);
        }
        return;
      }

      if (response['success'] == true) {
        final dynamic rawData = response['data'];
        List<dynamic> incoming = [];
        bool hasMore = false;

        if (rawData is List) {
          incoming = rawData;
          hasMore = incoming.length >= _pageSize;
        } else if (rawData is Map && rawData['data'] is List) {
          incoming = rawData['data'];
          hasMore = rawData['hasMore'] == true ||
              (rawData['hasMore'] == null && incoming.length >= _pageSize);
        }

        final baseList =
            querySnapshot.isEmpty ? state.allAlumni : state.searchResults;
        final existingIds = baseList
            .whereType()
            .map((u) => (u['userId'] ?? u['_id'] ?? '').toString())
            .where((id) => id.isNotEmpty)
            .toSet();

        final uniqueIncoming = incoming.where((u) {
          if (u is! Map) return false;
          final id = (u['userId'] ?? u['_id'] ?? '').toString();
          return id.isNotEmpty && existingIds.add(id);
        }).toList();

        final combined = [...baseList, ...uniqueIncoming];
        if (querySnapshot.isEmpty) {
          _allAlumniPage = nextPage;
          _allAlumniHasMore = hasMore;
        }

        state = state.copyWith(
          allAlumni: querySnapshot.isEmpty ? combined : state.allAlumni,
          searchResults: combined,
          groupedAlumni: _groupUsersByYear(combined),
          currentPage: nextPage,
          hasMore: hasMore,
          isLoadingMore: false,
        );
      } else {
        state = state.copyWith(isLoadingMore: false);
      }
    } catch (_) {
      if (mounted) state = state.copyWith(isLoadingMore: false);
    }
  }

  void onSearchChanged(String query) {
    _searchDebounce?.cancel();
    final trimmed = query.trim();
    _currentQuery = trimmed;
    final int reqSeq = ++_searchSeq;

    if (trimmed.isEmpty) {
      state = state.copyWith(
        searchResults: state.allAlumni,
        groupedAlumni: _groupUsersByYear(state.allAlumni),
        currentPage: _allAlumniPage,
        hasMore: _allAlumniHasMore,
        isLoadingMore: false,
      );
      return;
    }

    // Immediate local filter for instant feedback
    final lowerQuery = trimmed.toLowerCase();
    final filtered = state.allAlumni.where((user) {
      if (user is! Map) return false;
      final name = (user['fullName'] ?? '').toString().toLowerCase();
      final org = (user['organization'] ?? '').toString().toLowerCase();
      final year = (user['yearOfAttendance'] ?? '').toString().toLowerCase();
      final job = (user['jobTitle'] ?? '').toString().toLowerCase();
      final prog = (user['programmeTitle'] ?? '').toString().toLowerCase();
      final alumniId = (user['alumniId'] ?? '').toString().toLowerCase();
      return name.contains(lowerQuery) ||
          org.contains(lowerQuery) ||
          year.contains(lowerQuery) ||
          job.contains(lowerQuery) ||
          prog.contains(lowerQuery) ||
          alumniId.contains(lowerQuery);
    }).toList();

    state = state.copyWith(
      searchResults: filtered,
      groupedAlumni: _groupUsersByYear(filtered),
    );

    // Debounced backend search guarded by sequence counter against out-of-order responses
    if (trimmed.length >= 2) {
      _searchDebounce = Timer(const Duration(milliseconds: 400), () async {
        try {
          String endpoint =
              '/api/directory?page=1&limit=$_pageSize&search=${Uri.encodeQueryComponent(trimmed)}';
          if (state.activeFilter == "Classmates") endpoint += '&classmates=true';
          final response = await _api.get(endpoint);
          if (!mounted || reqSeq != _searchSeq || _currentQuery != trimmed) {
            return;
          }
          if (response['success'] == true) {
            final rawData = response['data'];
            List<dynamic> remote = [];
            bool hasMore = false;
            if (rawData is List) {
              remote = rawData;
              hasMore = remote.length >= _pageSize;
            } else if (rawData is Map && rawData['data'] is List) {
              remote = rawData['data'];
              hasMore = rawData['hasMore'] == true ||
                  (rawData['hasMore'] == null && remote.length >= _pageSize);
            }
            state = state.copyWith(
              searchResults: remote,
              groupedAlumni: _groupUsersByYear(remote),
              currentPage: 1,
              hasMore: hasMore,
            );
          }
        } catch (_) {}
      });
    }
  }

  Future<void> loadSmartMatches() async {
    if (state.smartMatches.isEmpty) {
      state = state.copyWith(isLoadingMatches: true);
    }
    try {
      final matches = await _dataService.fetchSmartMatches();
      if (mounted) state = state.copyWith(smartMatches: matches, isLoadingMatches: false);
    } catch (_) {
      if (mounted) state = state.copyWith(isLoadingMatches: false);
    }
  }

  Map<String, List<dynamic>> _groupUsersByYear(List<dynamic> users) {
    Map<String, List<dynamic>> groups = {};
    for (var user in users) {
      String year = user['yearOfAttendance']?.toString() ?? 'General';
      if (year.trim().isEmpty || year == 'null') year = 'General';
      if (!groups.containsKey(year)) groups[year] = [];
      groups[year]!.add(user);
    }
    
    var sortedKeys = groups.keys.toList()
      ..sort((a, b) {
        final aIsFallback = a == 'General' || a == 'Others';
        final bIsFallback = b == 'General' || b == 'Others';
        if (aIsFallback && !bIsFallback) return 1;
        if (!aIsFallback && bIsFallback) return -1;
        return b.compareTo(a);
      });
    return {for (var key in sortedKeys) key: groups[key]!};
  }
}

final directoryProvider =
    StateNotifierProvider<DirectoryNotifier, DirectoryState>((ref) {
  return DirectoryNotifier();
});