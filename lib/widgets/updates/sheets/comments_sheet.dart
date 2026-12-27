import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ascon_mobile/config/theme.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:flutter_linkify/flutter_linkify.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vibration/vibration.dart';

import '../../../viewmodels/updates_view_model.dart';
import '../../../viewmodels/profile_view_model.dart';
import '../../../screens/alumni_detail_screen.dart';
import '../../app_selection_area.dart';
import '../../robust_avatar.dart';

class CommentsSheet extends ConsumerStatefulWidget {
  final String postId;
  final String? postAuthorId;

  const CommentsSheet({super.key, required this.postId, this.postAuthorId});

  static void show(BuildContext context, String postId,
      {String? postAuthorId}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true, // ✅ Forces the sheet to render over the bottom navigation bar
      useSafeArea: true,      // ✅ Ensures the sheet stays within safe screen boundaries
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) =>
          CommentsSheet(postId: postId, postAuthorId: postAuthorId),
    );
  }

  @override
  ConsumerState<CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends ConsumerState<CommentsSheet> {
  final TextEditingController _commentController = TextEditingController();
  List<dynamic> _localComments = [];
  bool _hasFetched = false;
  bool _isSending = false;
  String? _fetchError;
  String? _inlineError;

  @override
  void initState() {
    super.initState();
    _fetchComments();
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _fetchComments() async {
    if (mounted) {
      setState(() {
        _fetchError = null;
        if (!_hasFetched) _localComments = [];
      });
    }
    try {
      final data =
          await ref.read(updatesProvider.notifier).fetchComments(widget.postId);
      if (mounted) {
        setState(() {
          _localComments = data;
          _hasFetched = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _hasFetched = true;
          _fetchError = "Could not load comments.";
        });
      }
    }
  }

  Future<void> _editComment(String commentId, String currentText) async {
    final ctrl = TextEditingController(text: currentText);
    try {
      final updated = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text("Edit Comment"),
          content: TextField(
            controller: ctrl,
            maxLength: 500,
            maxLines: 4,
            minLines: 1,
            decoration: const InputDecoration(border: OutlineInputBorder()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text("Cancel"),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD4AF37),
                foregroundColor: Colors.white,
              ),
              child: const Text("Save"),
            ),
          ],
        ),
      );
      if (!mounted ||
          updated == null ||
          updated.isEmpty ||
          updated == currentText) {
        return;
      }

      final ok = await ref
          .read(updatesProvider.notifier)
          .editComment(widget.postId, commentId, updated);
      if (!mounted) return;
      if (ok) {
        setState(() {
          _inlineError = null;
          _localComments = _localComments.map((item) {
            if (item is Map && item['_id']?.toString() == commentId) {
              return {
                ...Map<String, dynamic>.from(item),
                'text': updated,
                'isEdited': true,
              };
            }
            return item;
          }).toList();
        });
      } else {
        setState(() => _inlineError = "Failed to edit comment.");
      }
    } finally {
      ctrl.dispose();
    }
  }

  Future<void> _deleteComment(String commentId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Delete Comment?"),
        content: const Text("Remove this comment permanently?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Delete", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (!mounted || confirm != true) return;

    final ok = await ref
        .read(updatesProvider.notifier)
        .deleteComment(widget.postId, commentId);
    if (!mounted) return;
    if (ok) {
      setState(() {
        _inlineError = null;
        _localComments
            .removeWhere((c) => c is Map && c['_id']?.toString() == commentId);
      });
    } else {
      setState(() => _inlineError = "Failed to delete comment.");
    }
  }

  void _viewProfile(Map<String, dynamic> user) {
    final userId = user['_id'] ?? user['userId'] ?? user['id'];
    if (userId == null) return;
    
    final alumniData = {
      ...user,
      'userId': userId,
      '_id': userId,
      'fullName': user['fullName'] ?? "User",
    };
    Navigator.push(context, MaterialPageRoute(builder: (_) => AlumniDetailScreen(alumniData: alumniData)));
  }

  Future<void> _postComment() async {
    if (_isSending) return;
    final text = _commentController.text.trim();
    if (text.isEmpty) return;

    final currentUser = ref.read(profileProvider).userProfile;
    final myId = currentUser?['userId'] ?? currentUser?['_id'];
    final optimisticComment = {
      '_tempId': DateTime.now().microsecondsSinceEpoch.toString(),
      'text': text,
      'createdAt': DateTime.now().toIso8601String(),
      'author': {
        if (myId != null) '_id': myId,
        if (myId != null) 'userId': myId,
        'fullName': currentUser?['fullName'] ?? 'Me',
        'profilePicture': currentUser?['profilePicture'],
        'isOnline': true,
      }
    };

    setState(() {
      _isSending = true;
      _inlineError = null;
      _localComments.insert(0, optimisticComment);
    });
    _commentController.clear();

    if (!kIsWeb) {
      Vibration.hasVibrator().then((hasVib) {
        if (hasVib) Vibration.vibrate(duration: 15);
      }).catchError((_) {});
    }

    final created = await ref
        .read(updatesProvider.notifier)
        .postComment(widget.postId, text);

    if (!mounted) return;
    if (created == null) {
      setState(() {
        _localComments
            .removeWhere((c) => c['_tempId'] == optimisticComment['_tempId']);
        if (_commentController.text.isEmpty) {
          _commentController.text = text;
        }
        _isSending = false;
        _inlineError = "Failed to post comment. Please try again.";
      });
    } else {
      setState(() {
        final idx = _localComments
            .indexWhere((c) => c['_tempId'] == optimisticComment['_tempId']);
        if (idx != -1) {
          _localComments[idx] = {
            ...optimisticComment,
            ...created,
            'author': created['author'] is Map
                ? created['author']
                : optimisticComment['author'],
          };
        }
        _isSending = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : Colors.black87;
    final bubbleColor = isDark ? Colors.grey[800] : Colors.grey[100];
    final updatesState = ref.watch(updatesProvider);
    final String? myId = updatesState.currentUserId;
    final bool isAdmin = updatesState.isAdmin;

    final mq = MediaQuery.of(context);
    final double targetHeight = mq.size.height * 0.72;
    final double availableHeight =
        (mq.size.height - mq.viewInsets.bottom - mq.padding.top - 16)
            .clamp(0.0, mq.size.height);
    final double minHeight = availableHeight < 160.0 ? availableHeight : 160.0;
    final double sheetHeight = targetHeight.clamp(minHeight, availableHeight);

    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: SizedBox(
        height: sheetHeight,
        child: Column(
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Text("Comments",
                style: AppFonts.text(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: textColor)),
            const Divider(),
            if (_inlineError != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _inlineError!,
                  style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                  textAlign: TextAlign.center,
                ),
              ),
            Expanded(
              child: !_hasFetched
                  ? const Center(child: CircularProgressIndicator())
                  : _fetchError != null && _localComments.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_fetchError!,
                                  style: AppFonts.text(color: Colors.grey)),
                              const SizedBox(height: 8),
                              TextButton(
                                onPressed: _fetchComments,
                                child: const Text("Retry"),
                              ),
                            ],
                          ),
                        )
                      : _localComments.isEmpty
                          ? Center(
                              child: Text("No comments yet. Be the first!",
                                  style: AppFonts.text(color: Colors.grey)))
                          : ListView.builder(
                              itemCount: _localComments.length,
                              padding: const EdgeInsets.all(16),
                              itemBuilder: (context, index) {
                                final c = _localComments[index] is Map
                                    ? Map<String, dynamic>.from(
                                        _localComments[index] as Map)
                                    : <String, dynamic>{};
                                final author = c['author'] is Map
                                    ? Map<String, dynamic>.from(
                                        c['author'] as Map)
                                    : <String, dynamic>{};
                                final authorImg =
                                    author['profilePicture']?.toString();
                                final String commentId =
                                    (c['_id'] ?? '').toString();
                                final String authorId = (c['authorId'] ??
                                        author['userId'] ??
                                        author['_id'] ??
                                        '')
                                    .toString();
                                final bool isMyComment = myId != null &&
                                    myId.isNotEmpty &&
                                    authorId == myId;
                                final bool isPostOwner = myId != null &&
                                    myId.isNotEmpty &&
                                    widget.postAuthorId != null &&
                                    widget.postAuthorId == myId;
                                final bool canManage = commentId.isNotEmpty &&
                                    (isMyComment || isPostOwner || isAdmin);
                                final parsedTime = DateTime.tryParse(
                                        c['createdAt']?.toString() ?? '')
                                    ?.toLocal();
                                final time = timeago
                                    .format(parsedTime ?? DateTime.now());

                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 16.0),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      GestureDetector(
                                        onTap: () => _viewProfile(author),
                                        child: RobustAvatar(
                                          imageUrl: authorImg,
                                          radius: 16,
                                          isDark: isDark,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                              color: bubbleColor,
                                              borderRadius:
                                                  BorderRadius.circular(12)),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment
                                                        .spaceBetween,
                                                children: [
                                                  Flexible(
                                                    child: GestureDetector(
                                                      onTap: () =>
                                                          _viewProfile(author),
                                                      child: Text(
                                                        author['fullName']
                                                                ?.toString() ??
                                                            "User",
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: AppFonts.text(
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          fontSize: 13,
                                                          color: textColor,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Text(
                                                        c['isEdited'] == true
                                                            ? "$time • edited"
                                                            : time,
                                                        style: AppFonts.text(
                                                          fontSize: 10,
                                                          color: Colors.grey,
                                                        ),
                                                      ),
                                                      if (canManage)
                                                        SizedBox(
                                                          width: 24,
                                                          height: 20,
                                                          child:
                                                              PopupMenuButton<
                                                                  String>(
                                                            padding:
                                                                EdgeInsets.zero,
                                                            icon: const Icon(
                                                              Icons.more_vert,
                                                              size: 16,
                                                              color:
                                                                  Colors.grey,
                                                            ),
                                                            onSelected: (val) {
                                                              if (val ==
                                                                  'edit') {
                                                                _editComment(
                                                                  commentId,
                                                                  c['text']
                                                                          ?.toString() ??
                                                                      '',
                                                                );
                                                              } else if (val ==
                                                                  'delete') {
                                                                _deleteComment(
                                                                    commentId);
                                                              }
                                                            },
                                                            itemBuilder: (_) =>
                                                                [
                                                              if (isMyComment)
                                                                const PopupMenuItem(
                                                                  value: 'edit',
                                                                  child: Text(
                                                                      "Edit"),
                                                                ),
                                                              const PopupMenuItem(
                                                                value: 'delete',
                                                                child: Text(
                                                                  "Delete",
                                                                  style: TextStyle(
                                                                      color: Colors
                                                                          .red),
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              AppSelectionArea(
                                                child: Linkify(
                                                  onOpen: (link) async {
                                                    try {
                                                      final uri = Uri.tryParse(
                                                          link.url);
                                                      if (uri != null &&
                                                          (uri.scheme ==
                                                                  'http' ||
                                                              uri.scheme ==
                                                                  'https') &&
                                                          await canLaunchUrl(
                                                              uri)) {
                                                        await launchUrl(
                                                          uri,
                                                          mode: LaunchMode
                                                              .externalApplication,
                                                        );
                                                      }
                                                    } catch (_) {}
                                                  },
                                                  text: c['text']?.toString() ??
                                                      "",
                                                  style: AppFonts.bodyCopy(
                                                    color: textColor,
                                                  ),
                                                  linkStyle: TextStyle(
                                                    color: isDark
                                                        ? const Color(0xFF34D399)
                                                        : const Color(0xFF047857),
                                                    fontWeight: FontWeight.w600,
                                                    decoration:
                                                        TextDecoration.underline,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
            ),
            SafeArea(
              top: false,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  border: Border(
                    top: BorderSide(color: Colors.grey.withValues(alpha: 0.2)),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _commentController,
                        enabled: !_isSending,
                        maxLength: 500,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) {
                          if (!_isSending) _postComment();
                        },
                        style: TextStyle(color: textColor),
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          counterText: "",
                          hintText: "Add a comment...",
                          hintStyle: AppFonts.text(
                              fontSize: 14, color: Colors.grey),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 10),
                          filled: true,
                          fillColor: bubbleColor,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(20),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    CircleAvatar(
                      backgroundColor:
                          _isSending ? Colors.grey : const Color(0xFFD4AF37),
                      radius: 22,
                      child: IconButton(
                        icon: _isSending
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                    color: Colors.white, strokeWidth: 2))
                            : const Icon(Icons.send_rounded,
                                size: 20, color: Colors.white),
                        onPressed: _isSending ? null : _postComment,
                      ),
                    )
                  ],
                ),
              ),
            )
          ],
        ),
      ),
    );
  }
}