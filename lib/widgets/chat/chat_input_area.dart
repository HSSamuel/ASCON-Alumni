import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ascon_mobile/config/theme.dart';
import '../../models/chat_objects.dart';

class ChatInputArea extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isDark;
  final Color primaryColor;
  final bool isRecording;
  final int recordDuration;
  
  // Reply/Edit Context
  final ChatMessage? replyingTo;
  final ChatMessage? editingMessage;
  final String myUserId;

  // Callbacks
  final VoidCallback onCancelReply;
  final VoidCallback onCancelEdit;
  final VoidCallback onStartRecording;
  final VoidCallback onStopRecording;
  final VoidCallback onCancelRecording;
  final VoidCallback onSendMessage;
  final VoidCallback onAttachmentMenu;
  final Function(String) onTyping;

  const ChatInputArea({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.isDark,
    required this.primaryColor,
    required this.isRecording,
    required this.recordDuration,
    this.replyingTo,
    this.editingMessage,
    required this.myUserId,
    required this.onCancelReply,
    required this.onCancelEdit,
    required this.onStartRecording,
    required this.onStopRecording,
    required this.onCancelRecording,
    required this.onSendMessage,
    required this.onAttachmentMenu,
    required this.onTyping,
  });

  @override
  State<ChatInputArea> createState() => _ChatInputAreaState();
}

class _ChatInputAreaState extends State<ChatInputArea> {
  DateTime? _lastSendAt;

  void _handleSend() {
    if (widget.controller.text.trim().isEmpty) return;
    final now = DateTime.now();
    // Lightweight 150ms double-tap guard without blocking rapid typing
    if (_lastSendAt != null &&
        now.difference(_lastSendAt!).inMilliseconds < 150) {
      return;
    }
    _lastSendAt = now;
    widget.onSendMessage();
  }

  @override
  Widget build(BuildContext context) {
    final cardColor = Theme.of(context).cardColor;
    final Color pillBg =
        widget.isDark ? const Color(0xFF232D29) : const Color(0xFFF1F5F9);
    final Color borderColor = widget.isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);
    final Color textColor =
        widget.isDark ? Colors.white : const Color(0xFF0F172A);
    final Color subTextColor =
        widget.isDark ? Colors.grey[400]! : const Color(0xFF64748B);

    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: widget.controller,
      builder: (context, value, child) {
        final bool hasText = value.text.trim().isNotEmpty;
        final bool showSend = hasText || widget.isRecording || kIsWeb;
        final bool sendDisabled = kIsWeb && !hasText && !widget.isRecording;
        final Color accentColor =
            widget.isDark ? const Color(0xFF34D399) : widget.primaryColor;

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 1. Reply/Edit Preview
            if (widget.replyingTo != null || widget.editingMessage != null)
              Container(
                margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: pillBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 3,
                      height: 32,
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.editingMessage != null
                                ? "Editing Message"
                                : "Replying to ${widget.replyingTo!.senderId == widget.myUserId ? 'Yourself' : (widget.replyingTo!.senderName ?? 'User')}",
                            style: AppFonts.text(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: accentColor,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            widget.editingMessage != null
                                ? widget.editingMessage!.text
                                : (widget.replyingTo!.type == 'text'
                                    ? widget.replyingTo!.text
                                    : "Media attachment"),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.text(
                              fontSize: 12,
                              color: subTextColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded,
                          size: 18, color: subTextColor),
                      visualDensity: VisualDensity.compact,
                      onPressed: widget.editingMessage != null
                          ? widget.onCancelEdit
                          : widget.onCancelReply,
                    ),
                  ],
                ),
              ),

            // 2. Main Input Row
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              color: cardColor,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (!widget.isRecording) ...[
                    Tooltip(
                      message: "Attach",
                      child: Material(
                        color: pillBg,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: widget.onAttachmentMenu,
                          child: SizedBox(
                            width: 40,
                            height: 40,
                            child: Icon(
                              Icons.add_rounded,
                              color: accentColor,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Container(
                      constraints:
                          const BoxConstraints(minHeight: 42, maxHeight: 112),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: pillBg,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: borderColor),
                      ),
                      child: widget.isRecording
                          ? SizedBox(
                              height: 42,
                              child: Row(
                                children: [
                                  const Icon(Icons.mic_rounded,
                                      color: Color(0xFFF43F5E), size: 19),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      "Recording ${widget.recordDuration ~/ 60}:${(widget.recordDuration % 60).toString().padLeft(2, '0')}",
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppFonts.text(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                        color: textColor,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: widget.onCancelRecording,
                                    child: Text(
                                      "Cancel",
                                      style: AppFonts.text(
                                        color: const Color(0xFFF43F5E),
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : Focus(
                              skipTraversal: true,
                              onKeyEvent: (node, event) {
                                final bool isDesktopOrWeb = kIsWeb ||
                                    defaultTargetPlatform ==
                                        TargetPlatform.windows ||
                                    defaultTargetPlatform ==
                                        TargetPlatform.macOS ||
                                    defaultTargetPlatform ==
                                        TargetPlatform.linux;
                                if (isDesktopOrWeb &&
                                    event is KeyDownEvent &&
                                    event.logicalKey ==
                                        LogicalKeyboardKey.enter) {
                                  if (HardwareKeyboard.instance.isShiftPressed ||
                                      widget.controller.value.composing.isValid) {
                                    return KeyEventResult.ignored;
                                  }
                                  if (hasText) _handleSend();
                                  return KeyEventResult.handled;
                                }
                                return KeyEventResult.ignored;
                              },
                              child: TextField(
                                controller: widget.controller,
                                focusNode: widget.focusNode,
                                maxLength: 5000,
                                maxLines: null,
                                minLines: 1,
                                onChanged: widget.onTyping,
                                cursorColor: widget.isDark
                                    ? const Color(0xFF10B981)
                                    : widget.primaryColor,
                                style: AppFonts.body(
                                  fontSize: 14.5,
                                  color: textColor,
                                ),
                                decoration: InputDecoration(
                                  filled: false,
                                  isDense: true,
                                  counterText: "",
                                  hintText: "Write a message...",
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  hintStyle: AppFonts.body(
                                    fontSize: 14.5,
                                    color: subTextColor,
                                  ),
                                  contentPadding:
                                      const EdgeInsets.symmetric(vertical: 11),
                                ),
                                textCapitalization:
                                    TextCapitalization.sentences,
                                keyboardType: TextInputType.multiline,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: showSend ? "Send" : "Record",
                    child: Material(
                      color: sendDisabled
                          ? (widget.isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : const Color(0xFFE2E8F0))
                          : widget.primaryColor,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: sendDisabled
                            ? null
                            : () {
                                if (widget.isRecording) {
                                  widget.onStopRecording();
                                } else if (hasText) {
                                  _handleSend();
                                } else if (!kIsWeb) {
                                  widget.onStartRecording();
                                }
                              },
                        child: SizedBox(
                          width: 42,
                          height: 42,
                          child: Icon(
                            showSend ? Icons.send_rounded : Icons.mic_rounded,
                            color: sendDisabled
                                ? (widget.isDark
                                    ? Colors.white38
                                    : const Color(0xFF94A3B8))
                                : Colors.white,
                            size: 19,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}