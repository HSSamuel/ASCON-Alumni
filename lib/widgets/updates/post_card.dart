import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ascon_mobile/config/theme.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vibration/vibration.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../../config.dart';
import '../../viewmodels/updates_view_model.dart';
import '../../screens/alumni_detail_screen.dart';
import '../app_selection_area.dart';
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

  void _handleHashtagTap(BuildContext context, WidgetRef ref, String hashtag) {
    final cleanTag = hashtag.startsWith('#') ? hashtag : '#$hashtag';
    if (!kIsWeb) HapticFeedback.selectionClick();
    ref.read(updatesProvider.notifier).searchPosts(cleanTag);
    final currentPath = GoRouterState.of(context).uri.path;
    if (currentPath != '/updates') {
      context.go('/updates');
    }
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
                if (((post['text'] ?? '').toString().trim().isNotEmpty) ||
                    ((canDelete || isMyPost) && postId.isNotEmpty))
                  SizedBox(
                    width: 36,
                    height: 36,
                    child: PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      icon: Icon(Icons.more_horiz, color: subTextColor, size: 20),
                      onSelected: (val) async {
                        if (val == 'copy') {
                          final raw = (post['text'] ?? '').toString().trim();
                          if (raw.isEmpty) return;
                          await Clipboard.setData(ClipboardData(text: raw));
                          if (!kIsWeb) HapticFeedback.lightImpact();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context)
                              ..hideCurrentSnackBar()
                              ..showSnackBar(
                                const SnackBar(
                                  content: Text("Copied to clipboard"),
                                  behavior: SnackBarBehavior.floating,
                                  duration: Duration(seconds: 2),
                                ),
                              );
                          }
                        }
                        if (val == 'edit') {
                          _showEditDialog(context, ref, postId,
                              post['text']?.toString() ?? "");
                        }
                        if (val == 'delete') {
                          _confirmDeletePost(context, ref, postId);
                        }
                      },
                      itemBuilder: (c) => [
                        if ((post['text'] ?? '').toString().trim().isNotEmpty)
                          const PopupMenuItem(
                            value: 'copy',
                            child: Row(
                              children: [
                                Icon(Icons.copy_rounded, size: 16),
                                SizedBox(width: 8),
                                Text("Copy Text", style: TextStyle(fontSize: 13)),
                              ],
                            ),
                          ),
                        if (isMyPost && postId.isNotEmpty)
                          const PopupMenuItem(
                            value: 'edit',
                            child: Row(
                              children: [
                                Icon(Icons.edit, size: 16),
                                SizedBox(width: 8),
                                Text("Edit", style: TextStyle(fontSize: 13)),
                              ],
                            ),
                          ),
                        if (canDelete && postId.isNotEmpty)
                          const PopupMenuItem(
                            value: 'delete',
                            child: Row(
                              children: [
                                Icon(Icons.delete, color: Colors.red, size: 16),
                                SizedBox(width: 8),
                                Text("Delete",
                                    style: TextStyle(
                                        color: Colors.red, fontSize: 13)),
                              ],
                            ),
                          ),
                      ],
                    ),
                  )
              ],
            ),
          ),

          if (post['text'] != null && post['text'].toString().trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
              child: ExpandableMarkdownText(
                text: post['text'].toString(),
                maxLines: 3,
                textColor: textColor,
                onHashtagTap: (tag) => _handleHashtagTap(context, ref, tag),
              ),
            ),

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
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 10),
                      minimumSize: const Size(0, 40),
                    ),
                    icon: Icon(
                      post['isLikedByMe'] == true
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      size: 17,
                      color: post['isLikedByMe'] == true
                          ? const Color(0xFFF43F5E)
                          : subTextColor,
                    ),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        post['isLikedByMe'] == true ? "Liked" : "Like",
                        maxLines: 1,
                        softWrap: false,
                        style: AppFonts.text(
                          color: post['isLikedByMe'] == true
                              ? const Color(0xFFF43F5E)
                              : subTextColor,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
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
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 10),
                      minimumSize: const Size(0, 40),
                    ),
                    icon: Icon(Icons.mode_comment_outlined,
                        size: 16, color: subTextColor),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        "Comment",
                        maxLines: 1,
                        softWrap: false,
                        style: AppFonts.text(
                          color: subTextColor,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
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
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 10),
                      minimumSize: const Size(0, 40),
                    ),
                    icon: Icon(Icons.share_outlined,
                        size: 16, color: subTextColor),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        "Share",
                        maxLines: 1,
                        softWrap: false,
                        style: AppFonts.text(
                          color: subTextColor,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    onPressed: () async {
                      try {
                        final authorName =
                            author['fullName']?.toString().trim() ??
                                'ASCON Alumni';
                        final String shareCode =
                            (post['shareCode'] ?? '').toString().trim();
                        final String publicId =
                            shareCode.isNotEmpty ? shareCode : postId;
                        final String link = publicId.isNotEmpty
                            ? AppConfig.shareUrl('post', publicId)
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

/// Upgraded Expandable Text Widget supporting Markdown formatting & real interactive Hashtags
class ExpandableMarkdownText extends StatefulWidget {
  final String text;
  final int maxLines;
  final Color? textColor;
  final ValueChanged<String>? onHashtagTap;

  const ExpandableMarkdownText({
    super.key,
    required this.text,
    this.maxLines = 3,
    this.textColor,
    this.onHashtagTap,
  });

  @override
  State<ExpandableMarkdownText> createState() => _ExpandableMarkdownTextState();
}

class _ExpandableMarkdownTextState extends State<ExpandableMarkdownText> {
  static final RegExp _hashtagOnlyLineRegex =
      RegExp(r'^(?:#[A-Za-z][A-Za-z0-9_]{1,49}\s*)+$');
  static final RegExp _hashtagExtractRegex =
      RegExp(r'#[A-Za-z][A-Za-z0-9_]{1,49}');
  static final RegExp _inlineHashtagRegex =
      RegExp(r'(?:^|(?<=\s))(#[A-Za-z][A-Za-z0-9_]{1,49})');
  static final RegExp _bareUrlRegex =
      RegExp(r'(?<!\()https?:\/\/[^\s\)]+', caseSensitive: false);

  bool _isExpanded = false;

  /// Separates lines consisting exclusively of #Hashtags so they render as real interactive pills.
  (String body, List<String> tags) _splitBodyAndHashtags(String raw) {
    final List<String> bodyLines = [];
    final List<String> extractedTags = [];
    final Set<String> seenLower = {};

    for (final line in raw.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isNotEmpty && _hashtagOnlyLineRegex.hasMatch(trimmed)) {
        for (final m in _hashtagExtractRegex.allMatches(trimmed)) {
          final tag = m.group(0)!;
          if (seenLower.add(tag.toLowerCase())) {
            extractedTags.add(tag);
          }
        }
      } else {
        bodyLines.add(line);
      }
    }

    // Trim leading/trailing blank lines left behind after extracting hashtag lines
    while (bodyLines.isNotEmpty && bodyLines.last.trim().isEmpty) {
      bodyLines.removeLast();
    }
    while (bodyLines.isNotEmpty && bodyLines.first.trim().isEmpty) {
      bodyLines.removeAt(0);
    }

    return (bodyLines.join('\n'), extractedTags);
  }

  /// Prepares Markdown so bare URLs and mid-sentence #Hashtags are both clickable.
  String _decorateMarkdown(String body) {
    // 1. Linkify standalone URLs not already inside Markdown `[label](url)`
    String out = body.replaceAllMapped(_bareUrlRegex, (m) {
      final raw = m.group(0)!;
      final clean = raw.replaceAll(RegExp(r'[).,;:!?]+$'), '');
      final trailing = raw.substring(clean.length);
      return '[$clean]($clean)$trailing';
    });

    // 2. Linkify inline #Hashtags as bold custom-scheme links
    out = out.replaceAllMapped(_inlineHashtagRegex, (m) {
      final tag = m.group(1)!;
      final cleanName = tag.substring(1);
      return '**[$tag](hashtag://$cleanName)**';
    });

    return out;
  }

  Widget _buildHashtagPills(List<String> tags, bool isDark) {
    final Color accent =
        isDark ? const Color(0xFF34D399) : const Color(0xFF047857);
    final Color hashTint =
        isDark ? const Color(0xFFE6C367) : const Color(0xFF10B981);

    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 2),
      child: Wrap(
        spacing: 7,
        runSpacing: 7,
        children: tags.map((tag) {
          final String label = tag.startsWith('#') ? tag.substring(1) : tag;
          return Material(
            color: const Color(0xFF10B981)
                .withValues(alpha: isDark ? 0.14 : 0.09),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: const Color(0xFF10B981)
                    .withValues(alpha: isDark ? 0.30 : 0.22),
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: widget.onHashtagTap != null
                  ? () => widget.onHashtagTap!(tag)
                  : null,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '#',
                        style: AppFonts.text(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: hashTint,
                        ),
                      ),
                      TextSpan(
                        text: label,
                        style: AppFonts.text(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.text.trim().isEmpty) return const SizedBox.shrink();

    final (bodyText, extractedTags) = _splitBodyAndHashtags(widget.text);
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color linkColor =
        isDark ? const Color(0xFF34D399) : const Color(0xFF047857);
    final Color headingColor = isDark ? Colors.white : const Color(0xFF0F172A);

    if (bodyText.isEmpty && extractedTags.isNotEmpty) {
      return _buildHashtagPills(extractedTags, isDark);
    }

    return LayoutBuilder(
      builder: (context, size) {
        final plainText = bodyText
            .replaceAll(RegExp(r'\[([^\]]+)\]\([^\)]+\)'), r'$1')
            .replaceAll(RegExp(r'(\*\*|\*|~~|__)'), '')
            .replaceAll(RegExp(r'^\s*#+\s+', multiLine: true), '')
            .replaceAll(RegExp(r'^\s*[-*]\s+', multiLine: true), '');

        final bodyStyle = AppFonts.bodyCopy(color: widget.textColor);
        final span = TextSpan(text: plainText, style: bodyStyle);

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

        final String decoratedMd = _decorateMarkdown(bodyText);

        Widget buildMarkdown() => AppSelectionArea(
              child: MarkdownBody(
                selectable: false,
                data: decoratedMd,
                imageBuilder: (_, __, ___) => const SizedBox.shrink(),
                styleSheet: MarkdownStyleSheet(
                  p: bodyStyle,
                  pPadding: const EdgeInsets.only(bottom: 6),
                  strong: bodyStyle.copyWith(
                    fontWeight: FontWeight.w700,
                    color: headingColor,
                  ),
                  em: bodyStyle.copyWith(fontStyle: FontStyle.italic),
                  del: bodyStyle.copyWith(
                    decoration: TextDecoration.lineThrough,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                  h1: AppFonts.display(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: headingColor,
                  ),
                  h2: AppFonts.display(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: headingColor,
                  ),
                  h3: AppFonts.display(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: headingColor,
                  ),
                  listBullet: bodyStyle.copyWith(
                    color: linkColor,
                    fontWeight: FontWeight.w700,
                  ),
                  blockquote: bodyStyle.copyWith(fontStyle: FontStyle.italic),
                  blockquotePadding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  blockquoteDecoration: BoxDecoration(
                    color: linkColor.withValues(alpha: isDark ? 0.12 : 0.06),
                    borderRadius: const BorderRadius.horizontal(
                      right: Radius.circular(8),
                    ),
                    border: Border(
                      left: BorderSide(color: linkColor, width: 3),
                    ),
                  ),
                  code: bodyStyle.copyWith(
                    fontFamily: 'monospace',
                    fontSize: 13,
                    backgroundColor: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : const Color(0xFFF1F5F9),
                    color: linkColor,
                  ),
                  a: bodyStyle.copyWith(
                    color: linkColor,
                    decoration: TextDecoration.underline,
                    decorationColor: linkColor.withValues(alpha: 0.55),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTapLink: (text, href, title) async {
                  if (href != null && href.startsWith('hashtag://')) {
                    final tag = '#${href.substring('hashtag://'.length)}';
                    widget.onHashtagTap?.call(tag);
                    return;
                  }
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
              ),
            );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (didExceed && !_isExpanded)
              AppSelectionArea(
                child: Text(
                  plainText,
                  maxLines: widget.maxLines,
                  overflow: TextOverflow.ellipsis,
                  style: bodyStyle,
                ),
              )
            else
              buildMarkdown(),
            if (extractedTags.isNotEmpty && (!didExceed || _isExpanded))
              _buildHashtagPills(extractedTags, isDark),
            if (didExceed) ...[
              const SizedBox(height: 4),
              GestureDetector(
                onTap: () {
                  setState(() {
                    _isExpanded = !_isExpanded;
                  });
                },
                child: Text(
                  _isExpanded ? "Show less" : "Read more",
                  style: bodyStyle.copyWith(
                    color: linkColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}