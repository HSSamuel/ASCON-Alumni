import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ascon_mobile/config/theme.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vibration/vibration.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../../config.dart';
import '../../viewmodels/updates_view_model.dart';
import '../../screens/alumni_detail_screen.dart';
import '../robust_avatar.dart';
import 'post_image_gallery.dart';
import 'sheets/comments_sheet.dart';
import 'sheets/likes_sheet.dart';

class PostCard extends ConsumerWidget {
  final Map<String, dynamic> post;
  final bool isAdmin;
  final String? myId;
  final bool showBottomDivider;

  const PostCard({
    super.key,
    required this.post,
    required this.isAdmin,
    this.myId,
    this.showBottomDivider = true,
  });

  void _viewProfile(BuildContext context, Map<String, dynamic> user) {
    final userId = user['userId'] ?? user['_id'] ?? user['id'];
    if (userId == null || userId.toString().trim().isEmpty) return;
    
    final alumniData = {
      ...user,
      'userId': userId,
      '_id': userId,
      'fullName': user['fullName'] ?? "User",
    };
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
          builder: (_) => AlumniDetailScreen(alumniData: alumniData)),
    );
  }

  Future<void> _showEditDialog(BuildContext context, WidgetRef ref,
      String postId, String currentText) async {
    final editCtrl = TextEditingController(text: currentText);
    try {
      final newText = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text("Edit Update"),
          content: TextField(
            controller: editCtrl,
            maxLines: 5,
            minLines: 1,
            maxLength: 1000,
            decoration: const InputDecoration(border: OutlineInputBorder()),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text("Cancel")),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, editCtrl.text.trim()),
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).primaryColor,
                foregroundColor: Colors.white,
              ),
              child: const Text("Save"),
            ),
          ],
        ),
      );

      if (newText != null && newText.isNotEmpty && newText != currentText) {
        final ok =
            await ref.read(updatesProvider.notifier).editPost(postId, newText);
        if (!ok && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Failed to edit update. Please try again."),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } finally {
      editCtrl.dispose();
    }
  }

  Future<void> _confirmDeletePost(
      BuildContext context, WidgetRef ref, String postId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Delete Update?"),
        content: const Text(
            "Are you sure you want to delete this update? This cannot be undone."),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text("Cancel")),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Delete", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirm == true) {
      final ok = await ref.read(updatesProvider.notifier).deletePost(postId);
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Failed to delete update. Please try again."),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Widget _buildLinkCard(String url, bool isDark) {
    IconData icon = Icons.link;
    String title = "External Link";
    final String host = (Uri.tryParse(url)?.host ?? "").toLowerCase();
    final String domain = host.isNotEmpty ? host : "website";

    if (host == 'drive.google.com' || host.endsWith('.drive.google.com')) {
      icon = Icons.add_to_drive;
      title = "Google Drive Document";
    } else if (host == 'youtube.com' ||
        host.endsWith('.youtube.com') ||
        host == 'youtu.be') {
      icon = Icons.play_circle_fill;
      title = "YouTube Video";
    }

    return InkWell(
      onTap: () async {
        try {
          final uri = Uri.tryParse(url);
          if (uri != null &&
              (uri.scheme == 'http' || uri.scheme == 'https') &&
              await canLaunchUrl(uri)) {
            await launchUrl(uri, mode: LaunchMode.externalApplication);
          }
        } catch (_) {}
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? Colors.grey[850] : Colors.blue.withValues(alpha: 0.05),
          border: Border.all(color: isDark ? Colors.grey[700]! : Colors.blue.withValues(alpha: 0.2)),
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: isDark ? Colors.grey[800] : Colors.white, borderRadius: BorderRadius.circular(8)),
              child: Icon(icon, color: Colors.blue, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppFonts.text(fontWeight: FontWeight.bold, fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  Text(domain, style: AppFonts.text(color: Colors.grey, fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            const Icon(Icons.open_in_new, color: Colors.grey, size: 16),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(updatesProvider.notifier);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = Theme.of(context).cardColor;
    final textColor = Theme.of(context).textTheme.bodyLarge?.color;
    final subTextColor = isDark ? Colors.grey[400] : Colors.grey[600];

    final String postId = (post['_id'] ?? '').toString();
    final Map<String, dynamic> author = post['author'] is Map
        ? Map<String, dynamic>.from(post['author'] as Map)
        : <String, dynamic>{};
    final String timeAgo = timeago.format(
        DateTime.tryParse(post['createdAt']?.toString() ?? "") ??
            DateTime.now());
    final bool isMyPost =
        (myId != null && (post['authorId'] ?? '').toString() == myId);
    final bool canDelete = isAdmin || isMyPost;

    List<String> images = [];
    if (post['mediaUrls'] is List && (post['mediaUrls'] as List).isNotEmpty) {
      images = (post['mediaUrls'] as List)
          .whereType<String>()
          .where((u) => u.startsWith('http'))
          .toList();
    } else if (post['mediaUrl'] != null &&
        post['mediaUrl'].toString().startsWith('http')) {
      images = [post['mediaUrl'].toString()];
    }

    final int likesCount = post['likesCount'] is num
        ? (post['likesCount'] as num).toInt()
        : (post['likes']?.length ?? 0);
    final int commentsCount = post['commentsCount'] is num
        ? (post['commentsCount'] as num).toInt()
        : (post['comments']?.length ?? 0);

    return Container(
      color: cardColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                GestureDetector(
                  onTap: () => _viewProfile(context, author),
                  child: RobustAvatar(
                    imageUrl: author['profilePicture']?.toString(),
                    name: author['fullName']?.toString(),
                    radius: 16,
                    isDark: isDark,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: GestureDetector(
                              onTap: () => _viewProfile(context, author),
                              child: Text(author['fullName'] ?? 'Alumni Member', 
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: textColor), 
                              overflow: TextOverflow.ellipsis),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text("• $timeAgo", style: TextStyle(fontSize: 12, color: Colors.grey[500])),
                        ],
                      ),
                      if (author['jobTitle'] != null &&
                          author['jobTitle'].toString().trim().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2.0),
                          child: Text(author['jobTitle'].toString(),
                              style: TextStyle(
                                  color: subTextColor,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                        ),
                    ],
                  ),
                ),
                if ((canDelete || isMyPost) && postId.isNotEmpty)
                  SizedBox(
                    width: 24,
                    height: 24,
                    child: PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      icon: Icon(Icons.more_horiz, color: subTextColor, size: 18),
                      onSelected: (val) {
                        if (val == 'edit') {
                          _showEditDialog(context, ref, postId,
                              post['text']?.toString() ?? "");
                        }
                        if (val == 'delete') {
                          _confirmDeletePost(context, ref, postId);
                        }
                      },
                      itemBuilder: (c) => [
                        if (isMyPost) const PopupMenuItem(value: 'edit', child: Row(children: [Icon(Icons.edit, size: 16), SizedBox(width: 8), Text("Edit", style: TextStyle(fontSize: 13))])),
                        if (canDelete) const PopupMenuItem(value: 'delete', child: Row(children: [Icon(Icons.delete, color: Colors.red, size: 16), SizedBox(width: 8), Text("Delete", style: TextStyle(color: Colors.red, fontSize: 13))]))
                      ],
                    ),
                  )
              ],
            ),
          ),

          if (post['text'] != null && post['text'].toString().isNotEmpty) ...[
            Builder(
              builder: (context) {
                final String fullText = post['text'].toString();
                // Extract only standalone URLs (never URLs inside Markdown `[label](https://...)` links)
                final bareUrlMatch =
                    RegExp(r'(?<!\()https?:\/\/[^\s\)]+', caseSensitive: false)
                        .firstMatch(fullText);
                final String? rawUrlMatch = bareUrlMatch?.group(0);
                final String? extractedUrl =
                    rawUrlMatch?.replaceAll(RegExp(r'[).,;:!?]+$'), '');
                final String cleanText = rawUrlMatch != null
                    ? fullText.replaceFirst(rawUrlMatch, '').trim()
                    : fullText;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (cleanText.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                        child: ExpandableMarkdownText(
                          text: cleanText,
                          maxLines: 3,
                          textColor: textColor,
                        ),
                      ),
                    if (extractedUrl != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        child: _buildLinkCard(extractedUrl, isDark),
                      ),
                  ],
                );
              }
            ),
          ],

          if (images.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), 
              child: ClipRRect(borderRadius: BorderRadius.circular(8), child: PostImageGallery(images: images, isDark: isDark)),
            ),

          // ✅ CLEANED UP: Just use the variables we declared above!
          if (likesCount > 0 || commentsCount > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  if (likesCount > 0)
                    GestureDetector(
                      onTap: postId.isEmpty
                          ? null
                          : () => LikesSheet.show(context, postId),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(3.5),
                            decoration: const BoxDecoration(
                                color: Color(0xFFF43F5E),
                                shape: BoxShape.circle),
                            child: const Icon(Icons.favorite_rounded,
                                size: 9, color: Colors.white),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            "$likesCount ${likesCount == 1 ? 'Like' : 'Likes'}",
                            style: TextStyle(
                                fontSize: 11,
                                color: subTextColor,
                                fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),

                  const Spacer(),

                  if (commentsCount > 0)
                    GestureDetector(
                      onTap: postId.isEmpty
                          ? null
                          : () => CommentsSheet.show(
                                context,
                                postId,
                                postAuthorId: post['authorId']?.toString(),
                              ),
                      child: Text(
                        "$commentsCount ${commentsCount == 1 ? 'comment' : 'comments'}",
                        style: TextStyle(
                            fontSize: 11,
                            color: subTextColor,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                ],
              ),
            ),

          const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Divider(height: 1, thickness: 0.5)),

          Padding(
            padding: const EdgeInsets.symmetric(vertical: 0),
            child: Row(
              children: [
                Expanded(
                  child: TextButton.icon(
                    icon: Icon(
                      post['isLikedByMe'] == true
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      size: 17,
                      color: post['isLikedByMe'] == true
                          ? const Color(0xFFF43F5E)
                          : subTextColor,
                    ),
                    label: Text(
                      post['isLikedByMe'] == true ? "Liked" : "Like",
                      style: AppFonts.text(
                        color: post['isLikedByMe'] == true
                            ? const Color(0xFFF43F5E)
                            : subTextColor,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onPressed: postId.isEmpty
                        ? null
                        : () {
                            if (!kIsWeb) {
                              Vibration.hasVibrator().then((v) {
                                if (v == true) Vibration.vibrate(duration: 10);
                              }).catchError((_) {});
                            }
                            notifier.toggleLike(postId);
                          },
                  ),
                ),
                Expanded(
                  child: TextButton.icon(
                    icon: Icon(Icons.mode_comment_outlined,
                        size: 16, color: subTextColor),
                    label: Text("Comment",
                        style: AppFonts.text(
                            color: subTextColor,
                            fontSize: 13,
                            fontWeight: FontWeight.w600)),
                    onPressed: postId.isEmpty
                        ? null
                        : () => CommentsSheet.show(
                              context,
                              postId,
                              postAuthorId: post['authorId']?.toString(),
                            ),
                  ),
                ),
                Expanded(
                  child: TextButton.icon(
                    icon: Icon(Icons.share_outlined,
                        size: 16, color: subTextColor),
                    label: Text("Share",
                        style: AppFonts.text(
                            color: subTextColor,
                            fontSize: 13,
                            fontWeight: FontWeight.w600)),
                    onPressed: () async {
                      try {
                        final authorName =
                            author['fullName']?.toString().trim() ??
                                'ASCON Alumni';
                        final String link = postId.isNotEmpty
                            ? AppConfig.shareUrl('post', postId)
                            : AppConfig.webAppUrl;
                        await SharePlus.instance.share(
                          ShareParams(
                            text: "$authorName on ASCON Alumni\n$link",
                            subject: "$authorName — ASCON Alumni",
                          ),
                        );
                      } catch (_) {}
                    },
                  ),
                ),
              ],
            ),
          ),
          if (showBottomDivider)
            Container(
              height: 5,
              color: isDark ? Colors.black : Colors.grey[200],
            ),
        ],
      ),
    );
  }
}

/// Upgraded Expandable Text Widget supporting Markdown formatting
class ExpandableMarkdownText extends StatefulWidget {
  final String text;
  final int maxLines;
  final Color? textColor;

  const ExpandableMarkdownText({
    super.key,
    required this.text,
    this.maxLines = 3,
    this.textColor,
  });

  @override
  State<ExpandableMarkdownText> createState() => _ExpandableMarkdownTextState();
}

class _ExpandableMarkdownTextState extends State<ExpandableMarkdownText> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    if (widget.text.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, size) {
        // Strip out Markdown formatting to accurately calculate the plain text line height
        final plainText = widget.text
            .replaceAll(RegExp(r'\[([^\]]+)\]\([^\)]+\)'), r'$1') // Converts links to pure text
            .replaceAll(RegExp(r'(\*\*|\*|~~|__)'), '') // Removes bold, italic, strikethrough
            .replaceAll(RegExp(r'^\s*#+\s+', multiLine: true), '') // Removes header hashtags
            .replaceAll(RegExp(r'^\s*[-*]\s+', multiLine: true), ''); // Removes bullet points only at line starts

        final span = TextSpan(
          text: plainText, 
          style: const TextStyle(fontSize: 13.5, height: 1.4)
        );
        
        final tp = TextPainter(
          text: span,
          maxLines: widget.maxLines,
          textDirection: TextDirection.ltr,
          textScaler: MediaQuery.textScalerOf(context),
        );

        final bool didExceed;
        try {
          tp.layout(maxWidth: size.maxWidth);
          didExceed = tp.didExceedMaxLines;
        } finally {
          tp.dispose();
        }

        if (didExceed) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _isExpanded
                  ? MarkdownBody(
                      selectable: true,
                      data: widget.text,
                      imageBuilder: (_, __, ___) => const SizedBox.shrink(),
                      styleSheet: MarkdownStyleSheet(
                        p: TextStyle(fontSize: 13.5, color: widget.textColor, height: 1.4, letterSpacing: 0),
                        listBullet: TextStyle(color: widget.textColor, fontSize: 13.5, height: 1.4),
                        a: const TextStyle(color: Colors.blue, decoration: TextDecoration.underline, fontWeight: FontWeight.w500, fontSize: 13.5),
                      ),
                      onTapLink: (text, href, title) async {
                        try {
                          final uri = href != null ? Uri.tryParse(href) : null;
                          if (uri != null &&
                              const {'http', 'https', 'mailto', 'tel'}
                                  .contains(uri.scheme) &&
                              await canLaunchUrl(uri)) {
                            await launchUrl(uri,
                                mode: LaunchMode.externalApplication);
                          }
                        } catch (_) {}
                      },
                    )
                  : Text(
                      plainText,
                      maxLines: widget.maxLines,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 13.5,
                          color: widget.textColor,
                          height: 1.4,
                          letterSpacing: 0),
                    ),
              const SizedBox(height: 4),
              GestureDetector(
                onTap: () {
                  setState(() {
                    _isExpanded = !_isExpanded;
                  });
                },
                child: Text(
                  _isExpanded ? "Show less" : "more",
                  style: TextStyle(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? Colors.green[300]
                        : Theme.of(context).primaryColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          );
        } else {
          // The text naturally fits in 3 lines, just show standard markdown
          return MarkdownBody(
            selectable: true,
            data: widget.text,
            imageBuilder: (_, __, ___) => const SizedBox.shrink(),
            styleSheet: MarkdownStyleSheet(
              p: TextStyle(fontSize: 13.5, color: widget.textColor, height: 1.4, letterSpacing: 0),
              listBullet: TextStyle(color: widget.textColor, fontSize: 13.5, height: 1.4),
              a: const TextStyle(color: Colors.blue, decoration: TextDecoration.underline, fontWeight: FontWeight.w500, fontSize: 13.5),
            ),
            onTapLink: (text, href, title) async {
              try {
                final uri = href != null ? Uri.tryParse(href) : null;
                if (uri != null &&
                    const {'http', 'https', 'mailto', 'tel'}
                        .contains(uri.scheme) &&
                    await canLaunchUrl(uri)) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              } catch (_) {}
            },
          );
        }
      },
    );
  }
}