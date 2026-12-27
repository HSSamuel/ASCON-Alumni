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

typedef EventJsonMap = Map<String, dynamic>;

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
  final Set<String> _rsvpingEventIds = {};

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

  Future<EventJsonMap?> toggleRsvp(
    String eventId, {
    EventJsonMap? currentUserProfile,
  }) async {
    if (eventId.isEmpty || _rsvpingEventIds.contains(eventId)) return null;
    _rsvpingEventIds.add(eventId);

    final int idx = state.events.indexWhere(
      (e) => e is Map && (e['_id'] ?? e['id'])?.toString() == eventId,
    );

    final List<dynamic> previousEvents = List<dynamic>.from(state.events);
    final String myId = (currentUserProfile?['userId'] ??
            currentUserProfile?['_id'] ??
            await _authService.currentUserId ??
            '')
        .toString()
        .trim();

    // Optimistic update if event is currently in state
    if (idx != -1 && mounted) {
      final event = Map<String, dynamic>.from(state.events[idx] as Map);
      final bool wasAttending = event['isAttending'] == true;
      final bool nextAttending = !wasAttending;
      final int prevCount = event['attendeesCount'] is num
          ? (event['attendeesCount'] as num).toInt()
          : 0;
      final int nextCount = nextAttending
          ? prevCount + 1
          : (prevCount > 0 ? prevCount - 1 : 0);

      final List<EventJsonMap> preview = (event['attendeePreview'] is List
              ? (event['attendeePreview'] as List)
                  .whereType()
                  .map((m) => EventJsonMap.from(m))
                  .toList()
              : <EventJsonMap>[])
          .where((m) =>
              myId.isEmpty ||
              (m['userId'] ?? m['_id'])?.toString() != myId)
          .toList();

      if (nextAttending && myId.isNotEmpty) {
        preview.insert(0, {
          '_id': myId,
          'userId': myId,
          'fullName':
              currentUserProfile?['fullName']?.toString() ?? 'You',
          'profilePicture':
              currentUserProfile?['profilePicture']?.toString() ?? '',
        });
      }

      event['isAttending'] = nextAttending;
      event['attendeesCount'] = nextCount;
      event['attendeePreview'] = preview.take(3).toList();

      final updatedList = List<dynamic>.from(state.events);
      updatedList[idx] = event;
      state = state.copyWith(events: updatedList);
    }

    try {
      final res = await _api.put('/api/events/$eventId/rsvp', {});
      final dynamic rawData = res['data'];
      if (rawData is Map) {
        final serverMap = Map<String, dynamic>.from(rawData);
        final bool serverAttending = serverMap['isAttending'] == true;
        final int serverCount = serverMap['attendeesCount'] is num
            ? (serverMap['attendeesCount'] as num).toInt()
            : 0;
        final List<dynamic> serverPreview =
            serverMap['attendeePreview'] is List
                ? List<dynamic>.from(serverMap['attendeePreview'] as List)
                : const [];

        if (mounted) {
          final currentIdx = state.events.indexWhere(
            (e) => e is Map && (e['_id'] ?? e['id'])?.toString() == eventId,
          );
          if (currentIdx != -1) {
            final updatedList = List<dynamic>.from(state.events);
            final currentEvent =
                Map<String, dynamic>.from(updatedList[currentIdx] as Map);
            currentEvent['isAttending'] = serverAttending;
            currentEvent['attendeesCount'] = serverCount;
            currentEvent['attendeePreview'] = serverPreview;
            updatedList[currentIdx] = currentEvent;
            state = state.copyWith(events: updatedList);
            await _cacheBox?.put('events_list_cache', jsonEncode(updatedList));
          }
        }

        return {
          'isAttending': serverAttending,
          'attendeesCount': serverCount,
          'attendeePreview': serverPreview,
        };
      }
      return null;
    } catch (e) {
      debugPrint("Event RSVP error: $e");
      if (mounted && idx != -1) {
        state = state.copyWith(events: previousEvents);
      }
      return null;
    } finally {
      _rsvpingEventIds.remove(eventId);
    }
  }

  Future<List<dynamic>> fetchEventAttendees(String eventId) async {
    final res = await _api.get('/api/events/$eventId/attendees');
    if (res['success'] == true) {
      final body = res['data'];
      if (body is Map && body['data'] is List) {
        return List<dynamic>.from(body['data'] as List);
      }
      if (body is List) return List<dynamic>.from(body);
    }
    throw Exception("Failed to load attendees");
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