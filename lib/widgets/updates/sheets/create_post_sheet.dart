import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ascon_mobile/config/theme.dart';
import 'package:image_picker/image_picker.dart';
import 'package:vibration/vibration.dart';

import '../../../utils/rich_text_editing_controller.dart';
import '../../../viewmodels/profile_view_model.dart';
import '../../../viewmodels/updates_view_model.dart';
import '../../robust_avatar.dart';

typedef _LinkData = Map<String, String>;

class _PickedPhoto {
  final XFile file;
  final Uint8List bytes;

  const _PickedPhoto({required this.file, required this.bytes});
}

class CreatePostSheet extends ConsumerStatefulWidget {
  final bool isDialog;

  const CreatePostSheet({super.key, this.isDialog = false});

  static void show(BuildContext context) {
    final bool isWide = MediaQuery.sizeOf(context).width >= 680;

    if (isWide) {
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        useRootNavigator: true,
        builder: (_) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620, maxHeight: 640),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Material(
                color: Theme.of(context).cardColor,
                elevation: 16,
                child: const CreatePostSheet(isDialog: true),
              ),
            ),
          ),
        ),
      );
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      enableDrag: false,
      isDismissible: false,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const FractionallySizedBox(
        heightFactor: 0.94,
        child: CreatePostSheet(isDialog: false),
      ),
    );
  }

  @override
  ConsumerState<CreatePostSheet> createState() => _CreatePostSheetState();
}

class _CreatePostSheetState extends ConsumerState<CreatePostSheet> {
  static const int _maxPostChars = 1000;
  static const int _maxImages = 5;
  static const int _maxImageBytes = 10 * 1024 * 1024;
  static final RegExp _allowedImgExt =
      RegExp(r'\.(jpg|jpeg|png|webp)$', caseSensitive: false);

  final RichTextEditingController _textController = RichTextEditingController();
  final FocusNode _textFocusNode = FocusNode();
  final List<_PickedPhoto> _selectedPhotos = [];

  bool _isPostingLocal = false;
  bool _isPreviewMode = false;
  bool _showFormattingBar = false;
  String? _inlineError;

  bool get _hasUnsavedDraft =>
      _textController.text.trim().isNotEmpty || _selectedPhotos.isNotEmpty;

  @override
  void dispose() {
    _textController.dispose();
    _textFocusNode.dispose();
    super.dispose();
  }

  Future<void> _confirmClose() async {
    if (_isPostingLocal) return;
    if (!_hasUnsavedDraft) {
      if (mounted) Navigator.pop(context);
      return;
    }

    final shouldDiscard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          "Discard Update?",
          style: AppFonts.text(fontWeight: FontWeight.w900),
        ),
        content: Text(
          "Your text and attached photos will be lost if you leave now.",
          style: AppFonts.text(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Keep Editing"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              "Discard",
              style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (shouldDiscard == true && mounted) {
      Navigator.pop(context);
    }
  }

  void _applyStyle(int bit) {
    if (_isPreviewMode) {
      setState(() => _isPreviewMode = false);
    }
    _textController.toggleStyle(bit);
    _textFocusNode.requestFocus();
  }

  void _toggleBullet() {
    if (_isPreviewMode) {
      setState(() => _isPreviewMode = false);
    }
    _textController.toggleBulletList();
    _textFocusNode.requestFocus();
  }

  Future<void> _showInsertLinkDialog() async {
    if (_isPreviewMode) {
      setState(() => _isPreviewMode = false);
    }
    final sel = _textController.selection;
    final String selected = (sel.isValid && !sel.isCollapsed)
        ? sel.textInside(_textController.text).trim()
        : '';

    final labelCtrl = TextEditingController(text: selected);
    final urlCtrl = TextEditingController();

    try {
      final result = await showDialog<_LinkData>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(
            "Insert Link",
            style: AppFonts.display(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelCtrl,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: "Display Text",
                  hintText: "e.g. Register Here",
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: urlCtrl,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: "Website URL",
                  hintText: "https://ascon.gov.ng",
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text("Cancel"),
            ),
            FilledButton(
              onPressed: () {
                final u = urlCtrl.text.trim();
                final l = labelCtrl.text.trim();
                if (u.isEmpty) return;
                Navigator.pop(ctx, {
                  'label': l.isNotEmpty ? l : u,
                  'url': u,
                });
              },
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF1B5E3A),
                foregroundColor: Colors.white,
              ),
              child: const Text("Insert"),
            ),
          ],
        ),
      );

      if (result != null && mounted) {
        _textController.insertLink(
          label: result['label']!,
          url: result['url']!,
        );
        _textFocusNode.requestFocus();
      }
    } finally {
      labelCtrl.dispose();
      urlCtrl.dispose();
    }
  }

  Future<void> _pickImages() async {
    if (_isPostingLocal) return;
    if (_selectedPhotos.length >= _maxImages) {
      setState(() => _inlineError = "Maximum of $_maxImages photos reached.");
      return;
    }

    try {
      final picker = ImagePicker();
      final pickedFiles = await picker.pickMultiImage(
        imageQuality: 75,
        maxWidth: 1600,
      );
      if (!mounted || pickedFiles.isEmpty) return;

      final List<_PickedPhoto> validPhotos = [];
      bool skippedOversized = false;
      bool skippedUnsupported = false;

      for (final file in pickedFiles) {
        if (file.name.isNotEmpty && !_allowedImgExt.hasMatch(file.name)) {
          skippedUnsupported = true;
          continue;
        }
        final bytes = await file.readAsBytes();
        if (bytes.length > _maxImageBytes) {
          skippedOversized = true;
          continue;
        }
        validPhotos.add(_PickedPhoto(file: file, bytes: bytes));
      }
      if (!mounted) return;

      bool truncated = false;
      setState(() {
        _inlineError = null;
        _selectedPhotos.addAll(validPhotos);
        if (_selectedPhotos.length > _maxImages) {
          _selectedPhotos.removeRange(_maxImages, _selectedPhotos.length);
          truncated = true;
        }
        if (skippedUnsupported) {
          _inlineError = "Only JPG, PNG, and WebP images are supported.";
        } else if (skippedOversized) {
          _inlineError = "Images over 10 MB were skipped.";
        } else if (truncated) {
          _inlineError = "Maximum of $_maxImages images allowed.";
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() => _inlineError = "Could not pick images.");
      }
    }
  }

  Future<void> _submitPost() async {
    if (_textController.text.trim().isEmpty && _selectedPhotos.isEmpty) return;
    if (_isPostingLocal) return;

    final String serializedMarkdown = _textController.toMarkdown().trim();
    if (serializedMarkdown.length > _maxPostChars) {
      setState(() {
        _inlineError =
            "Formatted post exceeds $_maxPostChars characters. Please shorten slightly.";
      });
      return;
    }

    setState(() {
      _isPostingLocal = true;
      _inlineError = null;
    });

    String? error;
    try {
      error = await ref.read(updatesProvider.notifier).createPost(
            serializedMarkdown,
            _selectedPhotos.map((p) => p.file).toList(),
          );
    } catch (_) {
      error = "Could not publish update. Please try again.";
    }

    if (!mounted) return;

    if (error == null) {
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(
        const SnackBar(
          content: Text("Update posted!"),
          backgroundColor: Color(0xFF1B5E3A),
        ),
      );
      if (!kIsWeb) {
        Vibration.hasVibrator().then((v) {
          if (v) Vibration.vibrate(duration: 30);
        }).catchError((_) {});
      }
    } else {
      setState(() {
        _isPostingLocal = false;
        _inlineError = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;
    final accentColor = isDark ? Colors.green[300]! : primaryColor;
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final subTextColor = isDark ? Colors.grey[400]! : Colors.grey[600]!;
    final subtleFill =
        isDark ? const Color(0xFF262626) : const Color(0xFFF3F5F7);
    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.grey.withValues(alpha: 0.16);

    final userProfile = ref.watch(profileProvider).userProfile;
    final String authorName =
        (userProfile?['fullName'] ?? 'ASCON Alumnus').toString().trim();
    final String? authorAvatar = userProfile?['profilePicture']?.toString();
    final String rawYear =
        (userProfile?['yearOfAttendance'] ?? '').toString().trim();
    final String audienceLabel = RegExp(r'^\d{4}$').hasMatch(rawYear)
        ? "ASCON Alumni • Class of $rawYear"
        : "ASCON Alumni Community";

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _confirmClose();
      },
      child: Padding(
        padding: EdgeInsets.only(
          bottom: widget.isDialog ? 0 : MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.max,
          children: [
            // Mobile Drag Handle
            if (!widget.isDialog)
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(top: 10, bottom: 2),
                decoration: BoxDecoration(
                  color: Colors.grey.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),

            // 1. TOP HEADER BAR
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: textColor),
                    tooltip: "Close",
                    onPressed: _isPostingLocal ? null : _confirmClose,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      "Create Update",
                      style: AppFonts.text(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: textColor,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                  // Write / Preview segmented toggle
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _textController,
                    builder: (_, value, __) {
                      if (value.text.trim().isEmpty) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: InkWell(
                          onTap: _isPostingLocal
                              ? null
                              : () => setState(
                                    () => _isPreviewMode = !_isPreviewMode,
                                  ),
                          borderRadius: BorderRadius.circular(18),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: _isPreviewMode
                                  ? accentColor.withValues(alpha: 0.16)
                                  : subtleFill,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _isPreviewMode
                                      ? Icons.edit_outlined
                                      : Icons.visibility_outlined,
                                  size: 14,
                                  color: _isPreviewMode
                                      ? accentColor
                                      : subTextColor,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  _isPreviewMode ? "Edit" : "Preview",
                                  style: AppFonts.text(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: _isPreviewMode
                                        ? accentColor
                                        : subTextColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  // Publish CTA
                  _isPostingLocal
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        )
                      : ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _textController,
                          builder: (_, value, __) {
                            final bool canPost = value.text.trim().isNotEmpty ||
                                _selectedPhotos.isNotEmpty;
                            return ElevatedButton(
                              onPressed: canPost ? _submitPost : null,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF1B5E3A),
                                disabledBackgroundColor: isDark
                                    ? Colors.grey[800]
                                    : Colors.grey[300],
                                foregroundColor: Colors.white,
                                disabledForegroundColor: isDark
                                    ? Colors.grey[500]
                                    : Colors.grey[500],
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 10,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(22),
                                ),
                              ),
                              child: Text(
                                "Post",
                                style: AppFonts.text(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 14,
                                ),
                              ),
                            );
                          },
                        ),
                ],
              ),
            ),

            Divider(height: 1, color: dividerColor),

            // 2. INLINE ERROR BANNER
            if (_inlineError != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.redAccent.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline_rounded,
                        color: Colors.redAccent, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _inlineError!,
                        style: AppFonts.text(
                          color: Colors.redAccent,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close,
                          size: 16, color: Colors.redAccent),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => setState(() => _inlineError = null),
                    ),
                  ],
                ),
              ),

            // 3. AUTHOR IDENTITY STRIP
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
              child: Row(
                children: [
                  RobustAvatar(
                    imageUrl: authorAvatar,
                    name: authorName,
                    radius: 22,
                    isDark: isDark,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          authorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.text(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: textColor,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: subtleFill,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.public_rounded,
                                  size: 12, color: accentColor),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  audienceLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFonts.text(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: subTextColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // 4. BORDERLESS COMPOSER CANVAS (OR LIVE MARKDOWN PREVIEW)
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_isPreviewMode)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: subtleFill,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: MarkdownBody(
                          data: _textController.toMarkdown().trim(),
                          imageBuilder: (_, __, ___) => const SizedBox.shrink(),
                          styleSheet: MarkdownStyleSheet(
                            p: AppFonts.text(
                              fontSize: 15.5,
                              height: 1.5,
                              color: textColor,
                            ),
                            listBullet: AppFonts.text(
                              fontSize: 15.5,
                              height: 1.5,
                              color: textColor,
                            ),
                            a: const TextStyle(
                              color: Colors.blue,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      )
                    else
                      TextField(
                        controller: _textController,
                        focusNode: _textFocusNode,
                        enabled: !_isPostingLocal,
                        maxLength: _maxPostChars,
                        maxLines: null,
                        minLines: 6,
                        autofocus: true,
                        textCapitalization: TextCapitalization.sentences,
                        cursorColor: isDark
                            ? const Color(0xFFD4AF37)
                            : const Color(0xFF1B5E3A),
                        style: AppFonts.text(
                          fontSize: 16.5,
                          height: 1.5,
                          color: textColor,
                        ),
                        decoration: InputDecoration(
                          filled: false,
                          counterText: "",
                          hintText:
                              "Share a career milestone, insight, or alumni moment...",
                          hintStyle: AppFonts.text(
                            fontSize: 16.5,
                            color: isDark ? Colors.grey[500] : Colors.grey[400],
                            height: 1.5,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),

                    // Attached Photo Strip
                    if (_selectedPhotos.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 128,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _selectedPhotos.length +
                              (_selectedPhotos.length < _maxImages ? 1 : 0),
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 10),
                          itemBuilder: (context, index) {
                            if (index == _selectedPhotos.length) {
                              return InkWell(
                                onTap: _isPostingLocal ? null : _pickImages,
                                borderRadius: BorderRadius.circular(14),
                                child: Container(
                                  width: 102,
                                  decoration: BoxDecoration(
                                    color: subtleFill,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: accentColor.withValues(alpha: 0.35),
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.add_photo_alternate_outlined,
                                        color: accentColor,
                                        size: 26,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        "Add More",
                                        style: AppFonts.text(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                          color: accentColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }

                            final photo = _selectedPhotos[index];
                            return Stack(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: Image.memory(
                                    photo.bytes,
                                    width: 116,
                                    height: 128,
                                    cacheWidth: 300,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                Positioned(
                                  top: 6,
                                  right: 6,
                                  child: GestureDetector(
                                    onTap: _isPostingLocal
                                        ? null
                                        : () => setState(
                                              () => _selectedPhotos
                                                  .removeAt(index),
                                            ),
                                    child: Container(
                                      padding: const EdgeInsets.all(5),
                                      decoration: BoxDecoration(
                                        color:
                                            Colors.black.withValues(alpha: 0.65),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.close_rounded,
                                        size: 14,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // 5. EXPANDABLE WYSIWYG FORMATTING STRIP (ACTIVE STATE HIGHLIGHTS)
            AnimatedCrossFade(
              duration: const Duration(milliseconds: 180),
              crossFadeState: _showFormattingBar
                  ? CrossFadeState.showFirst
                  : CrossFadeState.showSecond,
              firstChild: ListenableBuilder(
                listenable: _textController,
                builder: (_, __) => Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  decoration: BoxDecoration(
                    color: subtleFill,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _formatBtn(
                        icon: Icons.format_bold_rounded,
                        tooltip: 'Bold',
                        color: accentColor,
                        isActive: _textController.isBoldActive,
                        onTap: () =>
                            _applyStyle(RichTextEditingController.boldBit),
                      ),
                      _formatBtn(
                        icon: Icons.format_italic_rounded,
                        tooltip: 'Italic',
                        color: accentColor,
                        isActive: _textController.isItalicActive,
                        onTap: () =>
                            _applyStyle(RichTextEditingController.italicBit),
                      ),
                      _formatBtn(
                        icon: Icons.strikethrough_s_rounded,
                        tooltip: 'Strikethrough',
                        color: accentColor,
                        isActive: _textController.isStrikeActive,
                        onTap: () =>
                            _applyStyle(RichTextEditingController.strikeBit),
                      ),
                      _formatBtn(
                        icon: Icons.format_list_bulleted_rounded,
                        tooltip: 'Bullet List',
                        color: accentColor,
                        isActive: _textController.isBulletLineActive,
                        onTap: _toggleBullet,
                      ),
                      _formatBtn(
                        icon: Icons.link_rounded,
                        tooltip: 'Insert Link',
                        color: accentColor,
                        isActive: false,
                        onTap: _showInsertLinkDialog,
                      ),
                    ],
                  ),
                ),
              ),
              secondChild: const SizedBox.shrink(),
            ),

            // 6. UNIFIED BOTTOM DOCK (Photos + Format Toggle + Circular Counter)
            Divider(height: 1, color: dividerColor),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    InkWell(
                      onTap: _isPostingLocal ? null : _pickImages,
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981)
                              .withValues(alpha: isDark ? 0.16 : 0.11),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.photo_library_rounded,
                              color: Color(0xFF10B981),
                              size: 18,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _selectedPhotos.isEmpty
                                  ? "Photo"
                                  : "Photos (${_selectedPhotos.length}/$_maxImages)",
                              style: AppFonts.text(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: isDark
                                    ? Colors.greenAccent
                                    : const Color(0xFF047857),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: _isPostingLocal
                          ? null
                          : () => setState(
                                () => _showFormattingBar = !_showFormattingBar,
                              ),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: _showFormattingBar
                              ? accentColor.withValues(alpha: 0.16)
                              : subtleFill,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.text_format_rounded,
                              size: 18,
                              color: _showFormattingBar
                                  ? accentColor
                                  : subTextColor,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              "Format",
                              style: AppFonts.text(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: _showFormattingBar
                                    ? accentColor
                                    : subTextColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    // Live Circular Character Meter
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _textController,
                      builder: (_, value, __) {
                        final int count = value.text.length;
                        final int remaining = _maxPostChars - count;
                        final double progress =
                            (count / _maxPostChars).clamp(0.0, 1.0);
                        final Color ringColor = remaining <= 50
                            ? Colors.redAccent
                            : (remaining <= 150
                                ? Colors.orange
                                : accentColor);

                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (count > 0) ...[
                              Text(
                                remaining <= 150
                                    ? "$remaining left"
                                    : "$count/$_maxPostChars",
                                style: AppFonts.text(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: remaining <= 150
                                      ? ringColor
                                      : subTextColor,
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                value: progress,
                                strokeWidth: 2.6,
                                backgroundColor: dividerColor,
                                valueColor: AlwaysStoppedAnimation(ringColor),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _formatBtn({
    required IconData icon,
    required String tooltip,
    required Color color,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: isActive ? color : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: _isPostingLocal ? null : onTap,
          child: SizedBox(
            width: 36,
            height: 34,
            child: Icon(
              icon,
              size: 19,
              color: isActive ? Colors.white : color,
            ),
          ),
        ),
      ),
    );
  }
}