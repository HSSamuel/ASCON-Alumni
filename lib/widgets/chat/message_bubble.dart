import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:ascon_mobile/config/theme.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/chat_objects.dart';
import '../../viewmodels/chat_view_model.dart';
import '../app_selection_area.dart';
import '../full_screen_image.dart'; 

class MessageBubble extends ConsumerWidget { 
  final ChatMessage msg;
  final String myUserId;
  final bool isMe;
  final bool isGroup;
  final bool isDark;
  final Color primaryColor;
  final bool isSelectionMode;
  final bool isSelected;
  final String? playingMessageId;
  final String? pausedMessageId;
  final Duration currentPosition;
  final Duration totalDuration;
  final String? downloadingFileId;
  final bool isAdmin;
  final bool isCurrentUserAdmin;
  final bool showSenderName;
  final double? uploadProgress;

  final Function(String) onSwipeReply;
  final Function(String) onToggleSelection;
  final Function(String, String) onReply;
  final Function(String) onEdit;
  final Function(String, bool) onDelete;
  final Function(String) onPlayAudio;
  final Function(String, String) onPauseAudio;
  final Function(Duration) onSeekAudio;
  final Function(String, String) onDownloadFile;
  final Function(String, String) onReact;
  final Function(String)? onRetry;
  final Function(String)? onDismissFailed;

  const MessageBubble({
    super.key,
    required this.msg,
    required this.myUserId,
    required this.isMe,
    this.isGroup = false,
    required this.isDark,
    required this.primaryColor,
    required this.isSelectionMode,
    required this.isSelected,
    required this.playingMessageId,
    this.pausedMessageId,
    required this.currentPosition,
    required this.totalDuration,
    required this.downloadingFileId,
    required this.isAdmin,
    this.isCurrentUserAdmin = false,
    required this.showSenderName,
    this.uploadProgress,
    required this.onSwipeReply,
    required this.onToggleSelection,
    required this.onReply,
    required this.onEdit,
    required this.onDelete,
    required this.onPlayAudio,
    required this.onPauseAudio,
    required this.onSeekAudio,
    required this.onDownloadFile,
    required this.onReact,
    this.onRetry,
    this.onDismissFailed,
  });

  void _showOptions(BuildContext context) {
    final bool isDeletedContent = msg.isDeleted;
    final bool isPersisted = msg.status != MessageStatus.sending &&
        msg.status != MessageStatus.error;
    final emojis = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
            if (!isDeletedContent && isPersisted)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: emojis
                      .map((e) => GestureDetector(
                            onTap: () {
                              Navigator.pop(ctx);
                              onReact(msg.id, e);
                            },
                            child: Text(e, style: const TextStyle(fontSize: 28)),
                          ))
                      .toList(),
                ),
              ),
            if (!isDeletedContent && isPersisted) const Divider(height: 1),

            if (!isDeletedContent) ...[
              if (isPersisted)
                ListTile(
                  leading: const Icon(Icons.reply),
                  title: const Text("Reply"),
                  onTap: () {
                    Navigator.pop(ctx);
                    onReply(msg.id, msg.text);
                  },
                ),
              if (isPersisted && isMe && msg.type == 'text')
                ListTile(
                  leading: const Icon(Icons.edit),
                  title: const Text("Edit"),
                  onTap: () {
                    Navigator.pop(ctx);
                    onEdit(msg.id);
                  },
                ),
              if (msg.text.isNotEmpty) ...[
                ListTile(
                  leading: const Icon(Icons.copy_rounded),
                  title: const Text("Copy Message"),
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: msg.text));
                    if (!kIsWeb) HapticFeedback.lightImpact();
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        const SnackBar(
                          content: Text("Copied to clipboard"),
                          behavior: SnackBarBehavior.floating,
                          duration: Duration(seconds: 2),
                        ),
                      );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.select_all_rounded),
                  title: const Text("Select & Highlight Text"),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showSelectTextSheet(context);
                  },
                ),
              ],
              if (isPersisted)
                ListTile(
                  leading: const Icon(Icons.check_box_outlined),
                  title: const Text("Select"),
                  onTap: () {
                    Navigator.pop(ctx);
                    onToggleSelection(msg.id);
                  },
                ),
            ],

            if (isPersisted) ...[
              const Divider(),
              if ((isMe || isCurrentUserAdmin) && !isDeletedContent)
                ListTile(
                  leading: const Icon(Icons.delete_forever_rounded,
                      color: Color(0xFFF43F5E)),
                  title: const Text("Delete for Everyone"),
                  onTap: () {
                    Navigator.pop(ctx);
                    onDelete(msg.id, true);
                  },
                ),
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded,
                    color: Color(0xFFF43F5E)),
                title:
                    Text(isDeletedContent ? "Clear Trace" : "Delete for Me"),
                onTap: () {
                  Navigator.pop(ctx);
                  onDelete(msg.id, false);
                },
              ),
            ],

            if (msg.status == MessageStatus.error) ...[
              const Divider(),
              if (onRetry != null)
                ListTile(
                  leading: Icon(Icons.refresh_rounded, color: primaryColor),
                  title: const Text("Retry Sending"),
                  onTap: () {
                    Navigator.pop(ctx);
                    onRetry!(msg.id);
                  },
                ),
              if (onDismissFailed != null)
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded,
                      color: Color(0xFFF43F5E)),
                  title: const Text("Remove Failed Message"),
                  onTap: () {
                    Navigator.pop(ctx);
                    onDismissFailed!(msg.id);
                  },
                ),
            ],
            ],
          ),
        ),
      ),
    );
  }

  void _showSelectTextSheet(BuildContext context) {
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    final Color cardColor = Theme.of(context).cardColor;
    final Color textColor = dark ? Colors.white : const Color(0xFF0F172A);
    final Color subColor = dark ? Colors.grey[400]! : const Color(0xFF64748B);
    final Color accentColor =
        dark ? const Color(0xFF34D399) : Theme.of(context).primaryColor;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.7,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: dark ? Colors.white24 : const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Select Text",
                          style: AppFonts.display(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: textColor,
                          ),
                        ),
                        Text(
                          "Long-press and drag handles to copy any part",
                          style: AppFonts.text(fontSize: 12, color: subColor),
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: msg.text));
                      if (!kIsWeb) HapticFeedback.lightImpact();
                      Navigator.pop(sheetCtx);
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          const SnackBar(
                            content: Text("Copied to clipboard"),
                            behavior: SnackBarBehavior.floating,
                            duration: Duration(seconds: 2),
                          ),
                        );
                    },
                    icon: Icon(Icons.copy_all_rounded,
                        size: 16, color: accentColor),
                    label: Text(
                      "Copy All",
                      style: AppFonts.text(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: accentColor,
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(height: 20),
              Flexible(
                child: SingleChildScrollView(
                  child: AppSelectionArea(
                    child: _ChatFormattedText(
                      text: msg.text,
                      isMe: false,
                      isDark: dark,
                      isDeleted: false,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final time = DateFormat('h:mm a').format(msg.createdAt.toLocal());
    final bool isDeletedMessage = msg.isDeleted;
    final Color receivedAccent = isDark ? Colors.green[300]! : primaryColor;

    IconData statusIcon;
    Color statusColor;

    switch (msg.status) {
      case MessageStatus.sending:
        statusIcon = Icons.access_time;
        statusColor = Colors.grey;
        break;
      case MessageStatus.sent:
        statusIcon = Icons.check;
        statusColor = Colors.grey;
        break;
      case MessageStatus.delivered:
        statusIcon = Icons.done_all;
        statusColor = Colors.grey;
        break;
      case MessageStatus.read:
        statusIcon = Icons.done_all_rounded;
        statusColor = const Color(0xFF10B981);
        break;
      case MessageStatus.error:
        statusIcon = Icons.error_outline_rounded;
        statusColor = const Color(0xFFF43F5E);
        break;
    }

    final bool canSwipeReply = !isDeletedMessage &&
        msg.status != MessageStatus.sending &&
        msg.status != MessageStatus.error;
    final double maxBubbleWidth =
        (MediaQuery.sizeOf(context).width * 0.76).clamp(240.0, 520.0);
    final bool isCompactMedia = msg.type == 'image' &&
        !isDeletedMessage &&
        msg.replyToId == null &&
        msg.text.isEmpty;

    return Dismissible(
      key: Key(msg.id),
      direction: canSwipeReply
          ? DismissDirection.startToEnd
          : DismissDirection.none,
      confirmDismiss: (d) async {
        if (canSwipeReply) onSwipeReply(msg.id);
        return false;
      },
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        color: Colors.transparent,
        child: Icon(Icons.reply_rounded, color: primaryColor),
      ),
      child: GestureDetector(
        onLongPress: () => isSelectionMode
            ? onToggleSelection(msg.id)
            : _showOptions(context),
        onTap: () {
          if (isSelectionMode) onToggleSelection(msg.id);
        },
        child: Container(
          color: isSelected
              ? primaryColor.withValues(alpha: 0.22)
              : Colors.transparent,
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Align(
            alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxBubbleWidth),
                  child: Column(
                    crossAxisAlignment: isMe
                        ? CrossAxisAlignment.end
                        : CrossAxisAlignment.start,
                    children: [
                      if (showSenderName && !isMe)
                        Padding(
                          padding: const EdgeInsets.only(left: 12, bottom: 4),
                          child: Text(
                            msg.senderName ?? "User",
                            style: AppFonts.text(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? const Color(0xFF34D399)
                                  : const Color(0xFF047857),
                            ),
                          ),
                        ),
                      Container(
                        padding: isCompactMedia
                            ? const EdgeInsets.all(6)
                            : const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 11),
                        decoration: BoxDecoration(
                          gradient: isMe
                              ? (isDeletedMessage
                                  ? LinearGradient(
                                      colors: [
                                        Colors.grey[400]!,
                                        Colors.grey[600]!,
                                      ],
                                    )
                                  : const LinearGradient(
                                      colors: [
                                        Color(0xFF1B5E3A),
                                        Color(0xFF14532D),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ))
                              : null,
                          color: isMe
                              ? null
                              : (isDeletedMessage
                                  ? (isDark
                                      ? Colors.grey[800]
                                      : Colors.grey[300])
                                  : Theme.of(context).cardColor),
                          border: isMe
                              ? null
                              : Border.all(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.08)
                                      : const Color(0xFFE2E8F0),
                                ),
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(18),
                            topRight: const Radius.circular(18),
                            bottomLeft: isMe
                                ? const Radius.circular(18)
                                : const Radius.circular(5),
                            bottomRight: isMe
                                ? const Radius.circular(5)
                                : const Radius.circular(18),
                          ),
                          boxShadow: [
                            if (!isDark)
                              BoxShadow(
                                color: const Color(0xFF0F172A)
                                    .withValues(alpha: 0.04),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (msg.replyToId != null && !isDeletedMessage)
                              Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: isMe
                                      ? Colors.white.withValues(alpha: 0.14)
                                      : (isDark
                                          ? Colors.white.withValues(alpha: 0.06)
                                          : const Color(0xFFF1F5F9)),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border(
                                    left: BorderSide(
                                      color: isMe
                                          ? const Color(0xFF6EE7B7)
                                          : receivedAccent,
                                      width: 3.5,
                                    ),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      msg.replyToSenderName ?? "Reply",
                                      style: AppFonts.text(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12,
                                        color: isMe
                                            ? Colors.white
                                            : (isDark
                                                ? Colors.white
                                                : primaryColor),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      msg.replyToText ?? "Message",
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppFonts.text(
                                        fontSize: 11.5,
                                        color: isMe
                                            ? Colors.white
                                                .withValues(alpha: 0.88)
                                            : (isDark
                                                ? Colors.white70
                                                : const Color(0xFF475569)),
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                            if (((msg.fileUrl != null && msg.fileUrl!.isNotEmpty) ||
                                    msg.localBytes != null) &&
                                !isDeletedMessage)
                              _buildMediaContent(context, ref),

                            if (msg.text.isNotEmpty)
                              Padding(
                                padding: (msg.type == 'image' ||
                                        msg.type == 'file' ||
                                        msg.type == 'audio')
                                    ? const EdgeInsets.only(top: 8)
                                    : EdgeInsets.zero,
                                child: _ChatFormattedText(
                                  text: msg.text,
                                  isMe: isMe,
                                  isDark: isDark,
                                  isDeleted: isDeletedMessage,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.only(
                          top: msg.reactions.isNotEmpty ? 16 : 4,
                          right: 4,
                          left: 4,
                          bottom: 8,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (msg.isEdited && !isDeletedMessage) ...[
                              Text(
                                "Edited • ",
                                style: TextStyle(
                                  fontSize: 10,
                                  fontStyle: FontStyle.italic,
                                  color: Colors.grey[500],
                                ),
                              ),
                            ],
                            Text(time,
                                style: TextStyle(
                                    fontSize: 10, color: Colors.grey[600])),
                            if (isMe &&
                                (!isGroup ||
                                    msg.status == MessageStatus.sending ||
                                    msg.status == MessageStatus.error)) ...[
                              const SizedBox(width: 4),
                              Icon(statusIcon, size: 16, color: statusColor),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                if (msg.reactions.isNotEmpty)
                  Positioned(
                    bottom: 24,
                    left: isMe ? null : 12,
                    right: isMe ? 12 : null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Theme.of(context).cardColor,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.14)
                              : const Color(0xFFE2E8F0),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          ...msg.reactions
                              .whereType()
                              .map((r) => r['emoji']?.toString() ?? '👍')
                              .toSet()
                              .take(3)
                              .map((emoji) => Text(emoji,
                                  style: const TextStyle(fontSize: 12))),
                          if (msg.reactions.length > 1)
                            Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: Text(
                                '${msg.reactions.length}',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.grey,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMediaContent(BuildContext context, WidgetRef ref) { 
    if (msg.type == 'image') {
      final bool isLocalMobileFile = !kIsWeb &&
          msg.fileUrl != null &&
          msg.fileUrl!.trim().isNotEmpty &&
          !msg.fileUrl!.startsWith('http');

      final bool isInvalidUrl = msg.fileUrl == null ||
          msg.fileUrl!.trim().isEmpty ||
          !msg.fileUrl!.startsWith('http') ||
          msg.fileUrl!.toLowerCase().contains('profile/picture') ||
          msg.fileUrl!.toLowerCase().contains('default-user');

      return GestureDetector(
        onTap: () {
          if (isSelectionMode) {
            onToggleSelection(msg.id);
            return;
          }
          if (msg.fileUrl != null && !isInvalidUrl) {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute(
                builder: (_) =>
                    FullScreenImage(imageUrl: msg.fileUrl!, heroTag: msg.id),
              ),
            );
          }
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: Container(
                constraints: const BoxConstraints(
                  minWidth: 160,
                  maxWidth: 300,
                  maxHeight: 320,
                ),
                color: isDark
                    ? const Color(0xFF141917)
                    : const Color(0xFFF1F5F9),
                child: msg.localBytes != null
                    ? Image.memory(msg.localBytes!, fit: BoxFit.contain)
                    : isLocalMobileFile
                        ? Image.file(
                            File(msg.fileUrl!),
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const SizedBox(
                              width: 200,
                              height: 150,
                              child: Icon(Icons.broken_image,
                                  color: Colors.grey, size: 36),
                            ),
                          )
                        : (isInvalidUrl || msg.fileUrl == null)
                            ? const SizedBox(
                                width: 200,
                                height: 150,
                                child: Icon(Icons.broken_image,
                                    color: Colors.grey, size: 36),
                              )
                            : kIsWeb
                                ? Image.network(
                                    msg.fileUrl!,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, __, ___) =>
                                        const SizedBox(
                                      width: 200,
                                      height: 150,
                                      child: Icon(Icons.broken_image,
                                          color: Colors.grey, size: 36),
                                    ),
                                  )
                                : CachedNetworkImage(
                                    imageUrl: msg.fileUrl!,
                                    memCacheWidth: 800,
                                    fit: BoxFit.contain,
                                    placeholder: (c, u) => const SizedBox(
                                      height: 180,
                                      width: 220,
                                      child: Center(
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      ),
                                    ),
                                    errorWidget: (c, u, e) => const SizedBox(
                                      width: 200,
                                      height: 150,
                                      child: Icon(Icons.broken_image,
                                          color: Colors.grey, size: 36),
                                    ),
                                  ),
              ),
            ),
            if (uploadProgress != null && uploadProgress! < 1.0)
              Padding(
                padding: const EdgeInsets.only(top: 8.0),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: uploadProgress,
                    backgroundColor: Colors.white.withValues(alpha: 0.3),
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      );
    } 
    else if (msg.type == 'audio') {
      final isPlaying = playingMessageId == msg.id;
      final isActiveAudio = isPlaying || pausedMessageId == msg.id;
      final duration = isActiveAudio ? totalDuration : Duration.zero;
      final position = isActiveAudio ? currentPosition : Duration.zero;
      final Color audioAccent =
          isMe ? Colors.white : (isDark ? Colors.green[300]! : primaryColor);

      String formatAudioDuration(Duration d) {
        final mins = d.inMinutes;
        final secs = (d.inSeconds % 60).toString().padLeft(2, '0');
        return '$mins:$secs';
      }

      return Container(
        width: 220,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            GestureDetector(
              onTap: () {
                if (isSelectionMode) {
                  onToggleSelection(msg.id);
                  return;
                }
                if (isPlaying) {
                  onPauseAudio(msg.id, msg.fileUrl ?? "");
                } else {
                  onPlayAudio(msg.fileUrl ?? "");
                }
              },
              child: Icon(
                isPlaying
                    ? Icons.pause_circle_filled
                    : Icons.play_circle_filled,
                size: 32,
                color: audioAccent,
              ),
            ),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      thumbShape:
                          const RoundSliderThumbShape(enabledThumbRadius: 6),
                      trackHeight: 4,
                      activeTrackColor: audioAccent,
                      inactiveTrackColor: Colors.grey,
                      thumbColor: audioAccent,
                    ),
                    child: Builder(
                      builder: (_) {
                        final double maxMs = (duration.inMilliseconds > 0)
                            ? duration.inMilliseconds.toDouble()
                            : 1000.0;
                        final double clampedMs = isActiveAudio
                            ? position.inMilliseconds
                                .toDouble()
                                .clamp(0.0, maxMs)
                            : 0.0;
                        return Slider(
                          value: clampedMs,
                          max: maxMs,
                          onChanged: isActiveAudio
                              ? (val) => onSeekAudio(
                                  Duration(milliseconds: val.toInt()))
                              : null,
                        );
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Text(
                      isActiveAudio && duration.inMilliseconds > 0
                          ? "${formatAudioDuration(position)} / ${formatAudioDuration(duration)}"
                          : (uploadProgress != null && uploadProgress! < 1.0)
                              ? "Uploading ${(uploadProgress! * 100).toStringAsFixed(0)}%..."
                              : "Voice note",
                      style: TextStyle(
                        fontSize: 10,
                        color: isMe ? Colors.white70 : Colors.grey[500],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    else if (msg.type == 'file') {
      final isDownloading = downloadingFileId == msg.id;
      final Color fileAccent =
          isMe ? Colors.white : (isDark ? Colors.green[300]! : primaryColor);

      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (isSelectionMode) onToggleSelection(msg.id);
        },
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Icon(Icons.insert_drive_file,
                      color: isMe
                          ? Colors.white70
                          : (isDark ? Colors.grey[400] : Colors.grey[700]),
                      size: 30),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          msg.fileName ?? "Attachment",
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: isMe
                                ? Colors.white
                                : (isDark ? Colors.white : Colors.black87),
                          ),
                        ),
                        Text(
                          "Document",
                          style: TextStyle(
                            fontSize: 10,
                            color: isMe ? Colors.white70 : Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (msg.fileUrl != null &&
                      (uploadProgress == null || uploadProgress == 1.0))
                    _FileDownloadIcon(
                      messageId: msg.id,
                      fileName: msg.fileName,
                      isDownloading: isDownloading,
                      iconColor: fileAccent,
                      onTap: () {
                        if (isSelectionMode) {
                          onToggleSelection(msg.id);
                          return;
                        }
                        onDownloadFile(msg.fileUrl!, msg.fileName ?? "file");
                      },
                    ),
                ],
              ),
              if (uploadProgress != null && uploadProgress! < 1.0)
                 Padding(
                   padding: const EdgeInsets.only(top: 8.0),
                   child: Row(
                     children: [
                       Expanded(
                         child: ClipRRect(
                           borderRadius: BorderRadius.circular(4),
                           child: LinearProgressIndicator(
                             value: uploadProgress,
                             backgroundColor:
                                 Colors.white.withValues(alpha: 0.3),
                             color: Colors.white,
                           ),
                         ),
                       ),
                       const SizedBox(width: 8),
                       Text("${(uploadProgress! * 100).toStringAsFixed(0)}%", style: TextStyle(color: isMe ? Colors.white : Colors.black87, fontSize: 10, fontWeight: FontWeight.bold)),
                     ],
                   ),
                 ),
            ],
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }
}

/// Checks local download existence once on mount and again only after a download completes,
/// avoiding filesystem I/O inside MessageBubble.build() on every scroll/rebuild frame.
class _FileDownloadIcon extends ConsumerStatefulWidget {
  final String messageId;
  final String? fileName;
  final bool isDownloading;
  final Color iconColor;
  final VoidCallback onTap;

  const _FileDownloadIcon({
    required this.messageId,
    required this.fileName,
    required this.isDownloading,
    required this.iconColor,
    required this.onTap,
  });

  @override
  ConsumerState<_FileDownloadIcon> createState() => _FileDownloadIconState();
}

class _FileDownloadIconState extends ConsumerState<_FileDownloadIcon> {
  bool _isDownloaded = false;

  @override
  void initState() {
    super.initState();
    _checkStatus();
  }

  @override
  void didUpdateWidget(covariant _FileDownloadIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    final bool downloadJustFinished =
        oldWidget.isDownloading && !widget.isDownloading;
    final bool fileChanged = oldWidget.messageId != widget.messageId ||
        oldWidget.fileName != widget.fileName;
    if (downloadJustFinished || fileChanged) {
      _checkStatus();
    }
  }

  Future<void> _checkStatus() async {
    final downloaded = await ref
        .read(chatProvider.notifier)
        .isFileDownloaded(widget.fileName, messageId: widget.messageId);
    if (mounted && _isDownloaded != downloaded) {
      setState(() => _isDownloaded = downloaded);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: widget.isDownloading
          ? SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: widget.iconColor,
              ),
            )
          : Icon(
              _isDownloaded
                  ? Icons.folder_open_rounded
                  : Icons.download_rounded,
              color: widget.iconColor,
            ),
    );
  }
}

class _ChatFormattedText extends StatefulWidget {
  final String text;
  final bool isMe;
  final bool isDark;
  final bool isDeleted;
  final double fontSize;

  const _ChatFormattedText({
    required this.text,
    required this.isMe,
    required this.isDark,
    required this.isDeleted,
    this.fontSize = 15,
  });

  @override
  State<_ChatFormattedText> createState() => _ChatFormattedTextState();
}

class _ChatFormattedTextState extends State<_ChatFormattedText> {
  final List<TapGestureRecognizer> _recognizers = [];

  void _clearRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _clearRecognizers();
    super.dispose();
  }

  Future<void> _launchLink(String raw) async {
    try {
      final uri = Uri.tryParse(raw);
      if (uri != null &&
          const {'http', 'https', 'mailto', 'tel'}.contains(uri.scheme) &&
          await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    _clearRecognizers();

    final Color textColor = widget.isMe
        ? (widget.isDeleted ? Colors.white70 : Colors.white)
        : (widget.isDark
            ? (widget.isDeleted ? Colors.grey : const Color(0xFFF3F4F6))
            : (widget.isDeleted ? Colors.grey[600]! : const Color(0xFF0F172A)));

    final baseStyle = AppFonts.body(
      fontSize: widget.fontSize,
      height: 1.44,
      fontStyle: widget.isDeleted ? FontStyle.italic : FontStyle.normal,
      color: textColor,
    );

    if (widget.isDeleted) {
      return Text(widget.text, style: baseStyle);
    }

    final Color linkColor = widget.isMe
        ? const Color(0xFFE6C367)
        : (widget.isDark ? const Color(0xFF34D399) : const Color(0xFF047857));
    final Color codeBg = widget.isMe
        ? Colors.black.withValues(alpha: 0.22)
        : (widget.isDark
            ? Colors.white.withValues(alpha: 0.08)
            : const Color(0xFFF1F5F9));

    final tokenRegex = RegExp(
      r'\*\*([^\*\n]+?)\*\*'
      r'|\*([^\*\n]+?)\*'
      r'|~~([^~\n]+?)~~'
      r'|`([^`\n]+?)`'
      r'|(https?:\/\/[^\s\)]+|mailto:[^\s\)]+|tel:\+?[0-9\-]+)',
      caseSensitive: false,
    );

    final List<InlineSpan> spans = [];
    int lastEnd = 0;

    for (final match in tokenRegex.allMatches(widget.text)) {
      if (match.start > lastEnd) {
        spans.add(TextSpan(text: widget.text.substring(lastEnd, match.start)));
      }
      if (match.group(1) != null) {
        spans.add(TextSpan(
          text: match.group(1),
          style: baseStyle.copyWith(fontWeight: FontWeight.w700),
        ));
      } else if (match.group(2) != null) {
        spans.add(TextSpan(
          text: match.group(2),
          style: baseStyle.copyWith(fontStyle: FontStyle.italic),
        ));
      } else if (match.group(3) != null) {
        spans.add(TextSpan(
          text: match.group(3),
          style: baseStyle.copyWith(decoration: TextDecoration.lineThrough),
        ));
      } else if (match.group(4) != null) {
        spans.add(TextSpan(
          text: ' ${match.group(4)} ',
          style: baseStyle.copyWith(
            fontFamily: 'monospace',
            fontSize: widget.fontSize - 1,
            backgroundColor: codeBg,
          ),
        ));
      } else if (match.group(5) != null) {
        final raw = match.group(5)!;
        final clean = raw.replaceAll(RegExp(r'[).,;:!?]+$'), '');
        final trailing = raw.substring(clean.length);
        final rec = TapGestureRecognizer()..onTap = () => _launchLink(clean);
        _recognizers.add(rec);
        spans.add(TextSpan(
          text: clean,
          recognizer: rec,
          style: baseStyle.copyWith(
            color: linkColor,
            fontWeight: FontWeight.w600,
            decoration: TextDecoration.underline,
            decorationColor: linkColor.withValues(alpha: 0.7),
          ),
        ));
        if (trailing.isNotEmpty) {
          spans.add(TextSpan(text: trailing));
        }
      }
      lastEnd = match.end;
    }

    if (lastEnd < widget.text.length) {
      spans.add(TextSpan(text: widget.text.substring(lastEnd)));
    }

    return Text.rich(TextSpan(style: baseStyle, children: spans));
  }
}