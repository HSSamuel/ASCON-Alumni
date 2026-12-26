import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:image_picker/image_picker.dart';
import 'package:hive/hive.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/data_service.dart';

class EventsState {
  final List<dynamic> events;
  final bool isLoading;
  final bool isPosting;
  final bool isAdmin;
  final String? errorMessage;

  const EventsState({
    this.events = const [],
    this.isLoading = true,
    this.isPosting = false,
    this.isAdmin = false,
    this.errorMessage,
  });

  EventsState copyWith({
    List<dynamic>? events,
    bool? isLoading,
    bool? isPosting,
    bool? isAdmin,
    String? errorMessage,
    bool clearError = false,
  }) {
    return EventsState(
      events: events ?? this.events,
      isLoading: isLoading ?? this.isLoading,
      isPosting: isPosting ?? this.isPosting,
      isAdmin: isAdmin ?? this.isAdmin,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class EventsNotifier extends StateNotifier<EventsState> {
  final DataService _dataService = DataService();
  final ApiClient _api = ApiClient();
  final AuthService _authService = AuthService();

  // ✅ Safely reference the local Hive cache when available
  Box? get _cacheBox =>
      Hive.isBoxOpen('ascon_cache') ? Hive.box('ascon_cache') : null;

  EventsNotifier() : super(const EventsState()) {
    init();
  }

  void init() {
    checkAdmin();
    loadEvents();
  }

  void clearState() {
    if (mounted) {
      state = const EventsState();
    }
  }

  Future<void> checkAdmin() async {
    // Backend create/delete endpoints require verifyEditor (isAdmin && canEdit)
    final bool canEditStatus = await _authService.canEdit;
    if (mounted) state = state.copyWith(isAdmin: canEditStatus);
  }

  // =========================================================================
  // ✅ OFFLINE-FIRST EVENTS LOADING
  // =========================================================================
  Future<void> loadEvents({bool silent = false}) async {
    const String eventsCacheKey = 'events_list_cache';

    // 1. MILLISECOND 0: Check Local Cache First (Instant Load)
    if (!silent) {
      final String? cachedEvents = _cacheBox?.get(eventsCacheKey);
      if (cachedEvents != null) {
        try {
          final List<dynamic> fetchedEvents = jsonDecode(cachedEvents);
          
          fetchedEvents.sort((a, b) {
            final da = DateTime.tryParse(a['date'] ?? '') ?? DateTime(2000);
            final db = DateTime.tryParse(b['date'] ?? '') ?? DateTime(2000);
            return db.compareTo(da);
          });

          if (mounted) {
            state = state.copyWith(
              isLoading: false,
              events: fetchedEvents,
              clearError: true,
            );
            debugPrint("⚡ Loaded ${fetchedEvents.length} events instantly from cache.");
          }
        } catch (e) {
          debugPrint("Events Cache read error: $e");
        }
      } else if (state.events.isEmpty) {
        state = state.copyWith(isLoading: true, clearError: true);
      }
    }
    
    // 2. CHECK CONNECTIVITY (Fail Fast)
    final connectivityResult = await (Connectivity().checkConnectivity());
    bool isOffline = connectivityResult.contains(ConnectivityResult.none);
    
    if (isOffline) {
      debugPrint("🚫 Offline. Relying entirely on events cache.");
      if (mounted && state.isLoading) state = state.copyWith(isLoading: false);
      return; 
    }

    // 3. BACKGROUND NETWORK FETCH
    try {
      final fetchedEvents = await _dataService.fetchEvents();
      fetchedEvents.sort((a, b) {
        final da = DateTime.tryParse(a['date'] ?? '') ?? DateTime(2000);
        final db = DateTime.tryParse(b['date'] ?? '') ?? DateTime(2000);
        return db.compareTo(da);
      });

      // 4. OVERWRITE CACHE WITH FRESH DATA
      await _cacheBox?.put(eventsCacheKey, jsonEncode(fetchedEvents));

      // 5. SILENTLY UPDATE UI
      if (mounted) {
        state = state.copyWith(
          isLoading: false,
          events: fetchedEvents,
          clearError: true,
        );
      }
    } catch (e) {
      if (mounted && state.events.isEmpty) {
        state = state.copyWith(isLoading: false, errorMessage: "Could not load events.");
      } else if (mounted) {
        state = state.copyWith(isLoading: false);
      }
    }
  }

  Future<bool> deleteEvent(String eventId) async {
    final previousEvents = state.events;
    final updatedEvents =
        state.events.where((e) => (e['_id'] ?? e['id']) != eventId).toList();
    state = state.copyWith(events: updatedEvents);

    try {
      await _api.delete('/api/events/$eventId');
      await _cacheBox?.put('events_list_cache', jsonEncode(updatedEvents));
      return true;
    } catch (e) {
      if (mounted) {
        state = state.copyWith(
            events: previousEvents, errorMessage: "Failed to delete event.");
      }
      return false;
    }
  }

  Future<bool> deleteProgramme(String programmeId) async {
    try {
      await _api.delete('/api/admin/programmes/$programmeId');
      return true;
    } catch (e) {
      return false;
    }
  }

  Future<String?> createEvent({
    required String title,
    String description = '',
    String location = '',
    String time = '',
    String type = 'News',
    DateTime? date,
    List<XFile>? images,
  }) async {
    return _uploadContent(
      endpoint: '/api/events',
      fields: {
        'title': title,
        'description': description,
        'location': location,
        'time': time,
        'type': type,
        if (date != null) 'date': date.toIso8601String(),
      },
      images: images,
    );
  }

  Future<String?> createProgramme({
    required String title,
    String description = '',
    String location = '',
    String duration = '',
    String fee = '',
    List<XFile>? images,
  }) async {
    return _uploadContent(
      endpoint: '/api/admin/programmes',
      fields: {
        'title': title,
        'description': description,
        'location': location,
        'duration': duration,
        'fee': fee,
      },
      images: images,
    );
  }

  Future<String?> _uploadContent({
    required String endpoint,
    required Map<String, String> fields,
    List<XFile>? images,
  }) async {
    if (state.isPosting) return "Upload already in progress.";
    state = state.copyWith(isPosting: true);
    try {
      MediaType imageMediaType(String filename) {
        final lower = filename.toLowerCase();
        if (lower.endsWith('.png')) return MediaType('image', 'png');
        if (lower.endsWith('.webp')) return MediaType('image', 'webp');
        return MediaType('image', 'jpeg');
      }

      await _api.multipart(
        'POST',
        endpoint,
        fields: fields,
        buildFiles: () async {
          final files = <http.MultipartFile>[];
          if (images != null && images.isNotEmpty) {
            for (final img in images) {
              final contentType = imageMediaType(img.name);
              if (kIsWeb) {
                final bytes = await img.readAsBytes();
                files.add(http.MultipartFile.fromBytes(
                  'images',
                  bytes,
                  filename: img.name,
                  contentType: contentType,
                ));
              } else {
                files.add(await http.MultipartFile.fromPath(
                  'images',
                  img.path,
                  filename: img.name,
                  contentType: contentType,
                ));
              }
            }
          }
          return files;
        },
      );

      if (mounted) state = state.copyWith(isPosting: false);
      if (endpoint == '/api/events') {
        await loadEvents(silent: true);
      }
      return null;
    } on ApiException catch (e) {
      if (mounted) state = state.copyWith(isPosting: false);
      return e.message;
    } catch (_) {
      if (mounted) state = state.copyWith(isPosting: false);
      return "Could not upload content. Please check your connection.";
    }
  }
}

final eventsProvider =
    StateNotifierProvider<EventsNotifier, EventsState>((ref) {
  return EventsNotifier();
});