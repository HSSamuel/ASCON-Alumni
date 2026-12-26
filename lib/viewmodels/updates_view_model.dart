import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

import '../services/api_client.dart';
import '../services/data_service.dart';
import '../services/auth_service.dart';

typedef CommentMap = Map<String, dynamic>;

class UpdatesState {
  final List<dynamic> posts;
  final List<dynamic> filteredPosts;
  final List<dynamic> highlights;
  final bool isLoading;
  final bool isPosting;
  final bool isAdmin;
  final String? currentUserId;
  final String? errorMessage;
  final bool showMediaOnly;
  final String searchQuery;

  const UpdatesState({
    this.posts = const [],
    this.filteredPosts = const [],
    this.highlights = const [],
    this.isLoading = true,
    this.isPosting = false,
    this.isAdmin = false,
    this.currentUserId,
    this.errorMessage,
    this.showMediaOnly = false,
    this.searchQuery = "",
  });

  UpdatesState copyWith({
    List<dynamic>? posts,
    List<dynamic>? filteredPosts,
    List<dynamic>? highlights,
    bool? isLoading,
    bool? isPosting,
    bool? isAdmin,
    String? currentUserId,
    String? errorMessage,
    bool clearError = false,
    bool? showMediaOnly,
    String? searchQuery,
  }) {
    return UpdatesState(
      posts: posts ?? this.posts,
      filteredPosts: filteredPosts ?? this.filteredPosts,
      highlights: highlights ?? this.highlights,
      isLoading: isLoading ?? this.isLoading,
      isPosting: isPosting ?? this.isPosting,
      isAdmin: isAdmin ?? this.isAdmin,
      currentUserId: currentUserId ?? this.currentUserId,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      showMediaOnly: showMediaOnly ?? this.showMediaOnly,
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }
}

class UpdatesNotifier extends StateNotifier<UpdatesState> {
  final DataService _dataService = DataService();
  final AuthService _authService = AuthService();
  final ApiClient _api = ApiClient();
  
  Box? get _cacheBox =>
      Hive.isBoxOpen('ascon_cache') ? Hive.box('ascon_cache') : null;
  final Set<String> _likingPostIds = {};

  UpdatesNotifier() : super(const UpdatesState()) {
    init();
  }

  // ✅ FIX 1: Fire-and-forget initialization. No more blocking the UI!
  void init() {
    _checkPermissions();
    loadData();
  }

  Future<void> _checkPermissions() async {
    final canEditStatus = await _authService.canEdit;
    final userId = await _authService.currentUserId;
    if (mounted) {
      state = state.copyWith(isAdmin: canEditStatus, currentUserId: userId);
    }
  }

  Future<void> refreshPermissions() => _checkPermissions();

  Future<void> loadData({bool silent = false}) async {
    const String updatesCacheKey = 'updates_feed_cache';
    const String highlightsCacheKey = 'updates_highlights_cache';

    // 1. MILLISECOND 0: Check Local Cache First (Instant Load)
    if (!silent) {
      final String? cachedUpdates = _cacheBox?.get(updatesCacheKey);
      final String? cachedHighlights = _cacheBox?.get(highlightsCacheKey);
      
      if (cachedUpdates != null) {
        try {
          final List<dynamic> feed = jsonDecode(cachedUpdates);
          final List<dynamic> highlights = cachedHighlights != null ? jsonDecode(cachedHighlights) : [];
          
          if (mounted) {
            state = state.copyWith(
              isLoading: false,
              posts: feed,
              filteredPosts: _applyFilters(
                feed,
                query: state.searchQuery,
                mediaOnly: state.showMediaOnly,
              ),
              highlights: highlights,
              clearError: true,
            );
          }
        } catch (e) {
          debugPrint("Updates Cache read error: $e");
        }
      }
    }

    final connectivityResult = await Connectivity().checkConnectivity();
    if (connectivityResult.contains(ConnectivityResult.none)) {
      if (mounted && state.isLoading) {
        state = state.copyWith(isLoading: false);
      }
      return;
    }

    // 2. BACKGROUND NETWORK FETCH (Isolate programmes failure from feed)
    try {
      final results = await Future.wait([
        _dataService.fetchUpdates().timeout(const Duration(seconds: 30)),
        _authService
            .getProgrammes()
            .timeout(const Duration(seconds: 30))
            .catchError((_) => state.highlights),
      ]);

      if (!mounted) return;

      final feed = List<dynamic>.from(results[0]);
      final programmes = List<dynamic>.from(results[1]);

      await _cacheBox?.put(updatesCacheKey, jsonEncode(feed));
      await _cacheBox?.put(highlightsCacheKey, jsonEncode(programmes));

      if (mounted) {
        state = state.copyWith(
          isLoading: false,
          posts: feed,
          filteredPosts: _applyFilters(
            feed,
            query: state.searchQuery,
            mediaOnly: state.showMediaOnly,
          ),
          highlights: programmes,
          clearError: true,
        );
      }
    } catch (e) {
      debugPrint("Updates fetch error: $e");
      if (mounted && state.posts.isEmpty) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: "Failed to connect. Please check your network.",
        );
      } else if (mounted) {
        state = state.copyWith(isLoading: false);
      }
    }
  }

  List<dynamic> _applyFilters(
    List<dynamic> source, {
    required String query,
    required bool mediaOnly,
  }) {
    final trimmedQuery = query.trim().toLowerCase();
    return source.where((post) {
      if (post is! Map) return false;
      if (mediaOnly && (post['mediaType'] == null || post['mediaType'] == 'none')) {
        return false;
      }
      if (trimmedQuery.isNotEmpty) {
        final text = (post['text'] ?? "").toString().toLowerCase();
        final author =
            (post['author']?['fullName'] ?? "").toString().toLowerCase();
        if (!text.contains(trimmedQuery) && !author.contains(trimmedQuery)) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  void searchPosts(String query) {
    state = state.copyWith(
      searchQuery: query,
      filteredPosts: _applyFilters(
        state.posts,
        query: query,
        mediaOnly: state.showMediaOnly,
      ),
    );
  }

  void toggleMediaFilter() {
    final newValue = !state.showMediaOnly;
    state = state.copyWith(
      showMediaOnly: newValue,
      filteredPosts: _applyFilters(
        state.posts,
        query: state.searchQuery,
        mediaOnly: newValue,
      ),
    );
  }

  Future<bool> editPost(String postId, String newText) async {
    try {
      final res = await _api.put('/api/updates/$postId', {'text': newText});
      if (res['success'] == true && mounted) {
        final updatedPosts = state.posts.map((p) {
          if (p is Map && p['_id'] == postId) {
            return {...Map<String, dynamic>.from(p), 'text': newText};
          }
          return p;
        }).toList();
        state = state.copyWith(
          posts: updatedPosts,
          filteredPosts: _applyFilters(
            updatedPosts,
            query: state.searchQuery,
            mediaOnly: state.showMediaOnly,
          ),
        );
        await _cacheBox?.put('updates_feed_cache', jsonEncode(updatedPosts));
        return true;
      }
      return false;
    } catch (e) {
      if (mounted) {
        state = state.copyWith(errorMessage: "Failed to edit post.");
      }
      return false;
    }
  }

  Future<List<dynamic>> fetchComments(String postId) async {
    final res = await _api.get('/api/updates/$postId');
    if (res['success'] == true) {
      dynamic postData = res['data'];
      if (postData is Map && postData.containsKey('data')) {
        postData = postData['data'];
      }
      if (postData is Map && postData['comments'] is List) {
        // Reverse to newest-first so it matches CommentsSheet's optimistic insert at index 0
        return List.from(postData['comments']).reversed.toList();
      }
      return [];
    }
    throw Exception(res['message']?.toString() ?? "Failed to load comments");
  }

  Future<List<dynamic>> fetchLikers(String postId) async {
    final res = await _api.get('/api/updates/$postId/likes');
    if (res['success'] == true) {
      if (res['data'] is List) return List.from(res['data']);
      if (res['data'] is Map && res['data']['data'] is List) {
        return List.from(res['data']['data']);
      }
      return [];
    }
    throw Exception(res['message']?.toString() ?? "Failed to load likes");
  }

  Future<CommentMap?> postComment(String postId, String text) async {
    try {
      final res =
          await _api.post('/api/updates/$postId/comment', {'text': text});
      if (res['success'] == true && mounted) {
        Map<String, dynamic> createdComment = {'text': text};
        if (res['data'] is Map) {
          final dataMap = Map<String, dynamic>.from(res['data'] as Map);
          if (dataMap['comment'] is Map) {
            createdComment =
                Map<String, dynamic>.from(dataMap['comment'] as Map);
          } else if (dataMap['_id'] != null) {
            createdComment = dataMap;
          }
        }

        final updatedPosts = state.posts.map((p) {
          if (p is Map && p['_id']?.toString() == postId) {
            final copy = Map<String, dynamic>.from(p);
            final comments = List<dynamic>.from(copy['comments'] ?? []);
            comments.add(createdComment);
            copy['comments'] = comments;
            copy['commentsCount'] = comments.length;
            return copy;
          }
          return p;
        }).toList();
        state = state.copyWith(
          posts: updatedPosts,
          filteredPosts: _applyFilters(
            updatedPosts,
            query: state.searchQuery,
            mediaOnly: state.showMediaOnly,
          ),
        );
        await _cacheBox?.put('updates_feed_cache', jsonEncode(updatedPosts));
        return createdComment;
      }
    } catch (e) {
      debugPrint("Post Comment Error: $e");
    }
    return null;
  }

  Future<bool> editComment(
      String postId, String commentId, String newText) async {
    try {
      final res = await _api.put(
        '/api/updates/$postId/comments/$commentId',
        {'text': newText},
      );
      if (res['success'] == true && mounted) {
        final updatedPosts = state.posts.map((p) {
          if (p is Map && p['_id']?.toString() == postId) {
            final copy = Map<String, dynamic>.from(p);
            final comments = List<dynamic>.from(copy['comments'] ?? []).map((c) {
              if (c is Map && c['_id']?.toString() == commentId) {
                return {
                  ...Map<String, dynamic>.from(c),
                  'text': newText,
                  'isEdited': true,
                };
              }
              return c;
            }).toList();
            copy['comments'] = comments;
            return copy;
          }
          return p;
        }).toList();
        state = state.copyWith(
          posts: updatedPosts,
          filteredPosts: _applyFilters(
            updatedPosts,
            query: state.searchQuery,
            mediaOnly: state.showMediaOnly,
          ),
        );
        await _cacheBox?.put('updates_feed_cache', jsonEncode(updatedPosts));
        return true;
      }
    } catch (e) {
      debugPrint("Edit Comment Error: $e");
    }
    return false;
  }

  Future<bool> deleteComment(String postId, String commentId) async {
    try {
      final res =
          await _api.delete('/api/updates/$postId/comments/$commentId');
      if (res['success'] == true && mounted) {
        final updatedPosts = state.posts.map((p) {
          if (p is Map && p['_id']?.toString() == postId) {
            final copy = Map<String, dynamic>.from(p);
            final comments = List<dynamic>.from(copy['comments'] ?? [])
              ..removeWhere(
                  (c) => c is Map && c['_id']?.toString() == commentId);
            copy['comments'] = comments;
            copy['commentsCount'] = comments.length;
            return copy;
          }
          return p;
        }).toList();
        state = state.copyWith(
          posts: updatedPosts,
          filteredPosts: _applyFilters(
            updatedPosts,
            query: state.searchQuery,
            mediaOnly: state.showMediaOnly,
          ),
        );
        await _cacheBox?.put('updates_feed_cache', jsonEncode(updatedPosts));
        return true;
      }
    } catch (e) {
      debugPrint("Delete Comment Error: $e");
    }
    return false;
  }

  Future<void> toggleLike(String postId) async {
    if (_likingPostIds.contains(postId)) return;
    final masterIndex = state.posts.indexWhere((p) => p['_id'] == postId);
    if (masterIndex == -1) return;

    _likingPostIds.add(postId);
    final myId = state.currentUserId ?? await _authService.currentUserId ?? '';
    if (!mounted) {
      _likingPostIds.remove(postId);
      return;
    }

    void applyToggle(bool targetLiked) {
      final idx = state.posts.indexWhere((p) => p['_id'] == postId);
      if (idx == -1) return;
      final updatedMaster = List<dynamic>.from(state.posts);
      final post = Map<String, dynamic>.from(updatedMaster[idx]);
      post['isLikedByMe'] = targetLiked;
      final List<dynamic> likes = List<dynamic>.from(post['likes'] ?? []);
      if (targetLiked) {
        if (myId.isNotEmpty && !likes.any((id) => id.toString() == myId)) {
          likes.add(myId);
        }
      } else {
        likes.removeWhere((id) => id.toString() == myId);
      }
      post['likes'] = likes;
      post['likesCount'] = likes.length;
      updatedMaster[idx] = post;
      state = state.copyWith(
        posts: updatedMaster,
        filteredPosts: _applyFilters(
          updatedMaster,
          query: state.searchQuery,
          mediaOnly: state.showMediaOnly,
        ),
      );
    }

    final bool wasLiked = state.posts[masterIndex]['isLikedByMe'] == true;
    applyToggle(!wasLiked);

    try {
      final res = await _api.put('/api/updates/$postId/like', {});
      if (mounted && res['data'] is Map) {
        final serverLiked = res['data']['isLikedByMe'];
        if (serverLiked is bool && serverLiked != !wasLiked) {
          applyToggle(serverLiked);
        }
      }
      await _cacheBox?.put('updates_feed_cache', jsonEncode(state.posts));
    } catch (e) {
      if (mounted) applyToggle(wasLiked);
    } finally {
      _likingPostIds.remove(postId);
    }
  }

  MediaType _imageMediaType(String filename) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.png')) return MediaType('image', 'png');
    if (lower.endsWith('.webp')) return MediaType('image', 'webp');
    return MediaType('image', 'jpeg');
  }

  Future<String?> createPost(String text, List<XFile>? images) async {
    if (state.isPosting) return "Upload already in progress.";

    state = state.copyWith(isPosting: true);
    try {
      await _api.multipart(
        'POST',
        '/api/updates',
        fields: {'text': text},
        buildFiles: () async {
          final files = <http.MultipartFile>[];
          if (images != null && images.isNotEmpty) {
            for (final img in images) {
              final contentType = _imageMediaType(img.name);
              if (kIsWeb) {
                final bytes = await img.readAsBytes();
                files.add(http.MultipartFile.fromBytes(
                  'media',
                  bytes,
                  filename: img.name,
                  contentType: contentType,
                ));
              } else {
                files.add(await http.MultipartFile.fromPath(
                  'media',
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
      loadData(silent: true);
      return null;
    } on ApiException catch (e) {
      if (mounted) state = state.copyWith(isPosting: false);
      return e.message;
    } catch (_) {
      if (mounted) state = state.copyWith(isPosting: false);
      return "Connection error.";
    }
  }

  Future<bool> deletePost(String postId) async {
    try {
      await _api.delete('/api/updates/$postId');
      if (!mounted) return true;

      final updatedPosts =
          state.posts.where((p) => p['_id'] != postId).toList();
      state = state.copyWith(
        posts: updatedPosts,
        filteredPosts: _applyFilters(
          updatedPosts,
          query: state.searchQuery,
          mediaOnly: state.showMediaOnly,
        ),
      );
      await _cacheBox?.put('updates_feed_cache', jsonEncode(updatedPosts));
      return true;
    } catch (e) {
      return false;
    }
  }
}

final updatesProvider =
    StateNotifierProvider<UpdatesNotifier, UpdatesState>((ref) {
  return UpdatesNotifier();
});