import 'dart:io';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import 'package:ascon_mobile/config/theme.dart';
import '../../utils/rich_text_editing_controller.dart';
import '../../viewmodels/events_view_model.dart';
import '../../viewmodels/dashboard_view_model.dart';
import '../../widgets/editorial_detail_widgets.dart';

typedef _LinkData = Map<String, String>;

class AddContentScreen extends ConsumerStatefulWidget {
  final String type; // 'Event' or 'Programme'

  const AddContentScreen({super.key, required this.type});

  @override
  ConsumerState<AddContentScreen> createState() => _AddContentScreenState();
}

class _AddContentScreenState extends ConsumerState<AddContentScreen> {
  static const int _maxImages = 5;
  static const int _maxImageBytes = 10 * 1024 * 1024;
  static const int _maxDescChars = 5000;
  static final RegExp _allowedImgExt =
      RegExp(r'\.(jpg|jpeg|png|webp)$', caseSensitive: false);

  static const List<String> _eventCategories = [
    "News",
    "Event",
    "Reunion",
    "Webinar",
    "Workshop",
    "Conference",
    "Seminar",
    "Symposium",
    "AGM",
    "Induction",
  ];

  final _formKey = GlobalKey<FormState>();
  final TextEditingController _titleController = TextEditingController();
  final RichTextEditingController _descController = RichTextEditingController();
  final FocusNode _descFocusNode = FocusNode();

  String _eventType = "News";
  final List<XFile> _selectedImages = [];
  final ImagePicker _picker = ImagePicker();
  bool _isSubmitting = false;
  bool _mobilePreviewMode = false;

  bool get _isEvent => widget.type == 'Event';

  bool get _hasDraft =>
      _titleController.text.trim().isNotEmpty ||
      _descController.text.trim().isNotEmpty ||
      _selectedImages.isNotEmpty;

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _descFocusNode.dispose();
    super.dispose();
  }

  Future<void> _confirmExit() async {
    if (_isSubmitting) return;
    if (!_hasDraft) {
      if (mounted) Navigator.pop(context);
      return;
    }

    final shouldDiscard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          "Discard Draft?",
          style: AppFonts.display(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        content: Text(
          "Your text and attached images will be lost if you leave now.",
          style: AppFonts.body(fontSize: 14),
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
              style: TextStyle(
                color: Color(0xFFF43F5E),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );

    if (shouldDiscard == true && mounted) {
      Navigator.pop(context);
    }
  }

  void _applyDescStyle(int bit) {
    _descController.toggleStyle(bit);
    _descFocusNode.requestFocus();
    setState(() {});
  }

  void _toggleDescBullet() {
    _descController.toggleBulletList();
    _descFocusNode.requestFocus();
    setState(() {});
  }

  Future<void> _showInsertLinkDialog() async {
    final sel = _descController.selection;
    final String selected = (sel.isValid && !sel.isCollapsed)
        ? sel.textInside(_descController.text).trim()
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
        _descController.insertLink(
          label: result['label']!,
          url: result['url']!,
        );
        _descFocusNode.requestFocus();
        setState(() {});
      }
    } finally {
      labelCtrl.dispose();
      urlCtrl.dispose();
    }
  }

  Future<void> _pickImages() async {
    if (_isSubmitting) return;
    if (_selectedImages.length >= _maxImages) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Maximum of 5 images reached.")),
      );
      return;
    }

    try {
      final List<XFile> picked = await _picker.pickMultiImage(
        imageQuality: 78,
        maxWidth: 1600,
      );
      if (!mounted || picked.isEmpty) return;

      final List<XFile> valid = [];
      bool skippedOversized = false;
      bool skippedUnsupported = false;
      for (final img in picked) {
        if (img.name.isNotEmpty && !_allowedImgExt.hasMatch(img.name)) {
          skippedUnsupported = true;
          continue;
        }
        final int size = await img.length();
        if (size > _maxImageBytes) {
          skippedOversized = true;
          continue;
        }
        valid.add(img);
      }
      if (!mounted) return;

      bool truncated = false;
      setState(() {
        _selectedImages.addAll(valid);
        if (_selectedImages.length > _maxImages) {
          _selectedImages.removeRange(_maxImages, _selectedImages.length);
          truncated = true;
        }
      });

      if (skippedUnsupported) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text("Only JPG, PNG, and WebP images are supported.")),
        );
      } else if (skippedOversized) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text("Images larger than 10 MB were skipped.")),
        );
      } else if (truncated) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Maximum of 5 images allowed.")),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Failed to pick images."),
            backgroundColor: Color(0xFFF43F5E),
          ),
        );
      }
    }
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (!_mobilePreviewMode && !(_formKey.currentState?.validate() ?? true)) {
      return;
    }

    final String cleanTitle = _titleController.text.trim();
    final String cleanDesc = _descController.toMarkdown().trim();

    if (cleanDesc.length > _maxDescChars) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Formatted post exceeds 5000 characters."),
          backgroundColor: Color(0xFFF43F5E),
        ),
      );
      return;
    }

    if (cleanTitle.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Headline must be at least 3 characters."),
          backgroundColor: Color(0xFFF43F5E),
        ),
      );
      return;
    }

    if (cleanDesc.isEmpty && _selectedImages.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text("Write a post body or attach at least one photo/flyer."),
          backgroundColor: Color(0xFFF43F5E),
        ),
      );
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _isSubmitting = true);

    String? error;
    try {
      if (_isEvent) {
        error = await ref.read(eventsProvider.notifier).createEvent(
              title: cleanTitle,
              description: cleanDesc,
              type: _eventType,
              images: _selectedImages,
            );
      } else {
        error = await ref.read(eventsProvider.notifier).createProgramme(
              title: cleanTitle,
              description: cleanDesc,
              images: _selectedImages,
            );
      }

      if (error == null) {
        ref.read(dashboardProvider.notifier).loadData(isRefresh: true);
      }
    } catch (e) {
      error = "Could not publish ${widget.type.toLowerCase()}. Please try again.";
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }

    if (!mounted) return;

    if (error == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("${widget.type} published successfully!"),
          backgroundColor: const Color(0xFF1B5E3A),
        ),
      );
      Navigator.pop(context);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Error: $error"),
          backgroundColor: const Color(0xFFF43F5E),
        ),
      );
    }
  }

  Widget _buildImageThumbnail(XFile img,
      {required double height, double? width, BoxFit fit = BoxFit.cover}) {
    return kIsWeb
        ? Image.network(img.path, height: height, width: width, fit: fit)
        : Image.file(File(img.path), height: height, width: width, fit: fit);
  }

  Widget _buildFormatButton({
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
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: _isSubmitting ? null : onTap,
          child: SizedBox(
            width: 34,
            height: 32,
            child: Icon(
              icon,
              size: 18,
              color: isActive ? Colors.white : color,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;
    final cardColor = Theme.of(context).cardColor;
    final primaryColor = Theme.of(context).primaryColor;
    final accentColor = isDark ? const Color(0xFF34D399) : primaryColor;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subTextColor = isDark ? Colors.grey[400]! : const Color(0xFF64748B);
    final subtleFill =
        isDark ? const Color(0xFF232D29) : const Color(0xFFF1F5F9);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);

    final bool isWideViewport = MediaQuery.sizeOf(context).width >= 900;

    Widget buildComposerPanel({required bool showBottomButton}) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Category Pills (Events / News)
          if (_isEvent) ...[
            Text(
              "CATEGORY",
              style: AppFonts.text(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: subTextColor,
                letterSpacing: 0.7,
              ),
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, box) {
                final bool twoRows = box.maxWidth >= 500;
                final rows = twoRows
                    ? [
                        _eventCategories.sublist(0, 5),
                        _eventCategories.sublist(5, 10),
                      ]
                    : [
                        _eventCategories.sublist(0, 4),
                        _eventCategories.sublist(4, 7),
                        _eventCategories.sublist(7, 10),
                      ];

                return Column(
                  children: [
                    for (int r = 0; r < rows.length; r++) ...[
                      if (r > 0) const SizedBox(height: 6),
                      Row(
                        children: [
                          for (int c = 0; c < rows[r].length; c++) ...[
                            if (c > 0) const SizedBox(width: 6),
                            Expanded(
                              child: Builder(
                                builder: (_) {
                                  final cat = rows[r][c];
                                  final bool selected = _eventType == cat;
                                  return Material(
                                    color: selected ? primaryColor : cardColor,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      side: BorderSide(
                                        color: selected
                                            ? primaryColor
                                            : borderColor,
                                      ),
                                    ),
                                    child: InkWell(
                                      onTap: _isSubmitting
                                          ? null
                                          : () => setState(
                                              () => _eventType = cat),
                                      borderRadius: BorderRadius.circular(12),
                                      child: Container(
                                        height: 36,
                                        alignment: Alignment.center,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            cat,
                                            maxLines: 1,
                                            style: AppFonts.text(
                                              fontSize: 12.5,
                                              fontWeight: selected
                                                  ? FontWeight.w800
                                                  : FontWeight.w600,
                                              color: selected
                                                  ? Colors.white
                                                  : textColor,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
          ],

          // 2. Refined Executive Composer Card
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: borderColor),
              boxShadow: [
                if (!isDark)
                  BoxShadow(
                    color: const Color(0xFF0F172A).withValues(alpha: 0.045),
                    blurRadius: 16,
                    offset: const Offset(0, 5),
                  ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Compact Title Header (zero excess vertical padding)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 13, 16, 11),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 3.5,
                        height: 22,
                        decoration: BoxDecoration(
                          color: _titleController.text.trim().isNotEmpty
                              ? const Color(0xFF10B981)
                              : borderColor,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: TextFormField(
                          controller: _titleController,
                          enabled: !_isSubmitting,
                          maxLength: 200,
                          maxLines: 2,
                          minLines: 1,
                          onChanged: (_) => setState(() {}),
                          textCapitalization: TextCapitalization.sentences,
                          style: AppFonts.display(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            height: 1.25,
                            color: textColor,
                          ),
                          validator: (v) {
                            final trimmed = v?.trim() ?? '';
                            if (trimmed.isEmpty) {
                              return "Please enter a headline";
                            }
                            if (trimmed.length < 3) {
                              return "Headline must be at least 3 characters";
                            }
                            return null;
                          },
                          decoration: InputDecoration(
                            isDense: true,
                            filled: false,
                            counterText: "",
                            constraints: const BoxConstraints(),
                            hintText: _isEvent
                                ? "Headline or event title..."
                                : "Programme or calendar title...",
                            hintStyle: AppFonts.display(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              height: 1.25,
                              color: subTextColor.withValues(alpha: 0.55),
                            ),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            focusedErrorBorder: InputBorder.none,
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 2),
                          ),
                        ),
                      ),
                      if (_titleController.text.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Text(
                          "${_titleController.text.length}/200",
                          style: AppFonts.text(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: subTextColor.withValues(alpha: 0.75),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // Sleek WYSIWYG Formatting Bar
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.03)
                        : const Color(0xFFF8FAFC),
                    border: Border.symmetric(
                      horizontal: BorderSide(color: borderColor),
                    ),
                  ),
                  child: ListenableBuilder(
                    listenable: _descController,
                    builder: (_, __) {
                      final int len = _descController.text.length;
                      final bool nearLimit = len > _maxDescChars - 300;
                      return Row(
                        children: [
                          _buildFormatButton(
                            icon: Icons.format_bold_rounded,
                            tooltip: 'Bold',
                            color: accentColor,
                            isActive: _descController.isBoldActive,
                            onTap: () => _applyDescStyle(
                                RichTextEditingController.boldBit),
                          ),
                          const SizedBox(width: 2),
                          _buildFormatButton(
                            icon: Icons.format_italic_rounded,
                            tooltip: 'Italic',
                            color: accentColor,
                            isActive: _descController.isItalicActive,
                            onTap: () => _applyDescStyle(
                                RichTextEditingController.italicBit),
                          ),
                          const SizedBox(width: 2),
                          _buildFormatButton(
                            icon: Icons.strikethrough_s_rounded,
                            tooltip: 'Strikethrough',
                            color: accentColor,
                            isActive: _descController.isStrikeActive,
                            onTap: () => _applyDescStyle(
                                RichTextEditingController.strikeBit),
                          ),
                          Container(
                            width: 1,
                            height: 18,
                            margin: const EdgeInsets.symmetric(horizontal: 6),
                            color: borderColor,
                          ),
                          _buildFormatButton(
                            icon: Icons.format_list_bulleted_rounded,
                            tooltip: 'Bullet Point',
                            color: accentColor,
                            isActive: _descController.isBulletLineActive,
                            onTap: _toggleDescBullet,
                          ),
                          const SizedBox(width: 2),
                          _buildFormatButton(
                            icon: Icons.link_rounded,
                            tooltip: 'Insert Link',
                            color: accentColor,
                            isActive: false,
                            onTap: _showInsertLinkDialog,
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: nearLimit
                                  ? const Color(0xFFF43F5E)
                                      .withValues(alpha: 0.12)
                                  : subtleFill,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              "$len/$_maxDescChars",
                              style: AppFonts.text(
                                fontSize: 11,
                                color: nearLimit
                                    ? const Color(0xFFF43F5E)
                                    : subTextColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),

                // Right-Sized Body Writing Area
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  child: TextFormField(
                    controller: _descController,
                    focusNode: _descFocusNode,
                    enabled: !_isSubmitting,
                    maxLines: null,
                    minLines: isWideViewport ? 5 : 4,
                    maxLength: _maxDescChars,
                    onChanged: (_) => setState(() {}),
                    textCapitalization: TextCapitalization.sentences,
                    style: AppFonts.body(
                      fontSize: 14.5,
                      height: 1.55,
                      color: textColor,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: false,
                      counterText: "",
                      constraints: const BoxConstraints(),
                      hintText: _isEvent
                          ? "Write the full announcement — include date, time, venue, or registration links..."
                          : "Write the programme brief — include duration, fees, venue, or registration links...",
                      hintStyle: AppFonts.body(
                        fontSize: 14,
                        height: 1.5,
                        color: subTextColor.withValues(alpha: 0.68),
                      ),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),

                // Attached Thumbnails Strip (only shown when images exist)
                if (_selectedImages.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: SizedBox(
                      height: 112,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _selectedImages.length +
                            (_selectedImages.length < _maxImages ? 1 : 0),
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          if (index == _selectedImages.length) {
                            return InkWell(
                              onTap: _isSubmitting ? null : _pickImages,
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                width: 92,
                                decoration: BoxDecoration(
                                  color: subtleFill,
                                  borderRadius: BorderRadius.circular(12),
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
                                      size: 22,
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      "Add More",
                                      style: AppFonts.text(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: accentColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }

                          final img = _selectedImages[index];
                          return Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: _buildImageThumbnail(
                                  img,
                                  height: 112,
                                  width: 102,
                                ),
                              ),
                              Positioned(
                                top: 5,
                                right: 5,
                                child: GestureDetector(
                                  onTap: _isSubmitting
                                      ? null
                                      : () => setState(() =>
                                          _selectedImages.removeAt(index)),
                                  child: Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.black.withValues(alpha: 0.68),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.close_rounded,
                                      size: 13,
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
                  ),

                // Compact Bottom Media Attachment Dock
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.03)
                        : const Color(0xFFF8FAFC),
                    border: Border(top: BorderSide(color: borderColor)),
                  ),
                  child: Row(
                    children: [
                      Material(
                        color: const Color(0xFF10B981)
                            .withValues(alpha: isDark ? 0.16 : 0.11),
                        borderRadius: BorderRadius.circular(20),
                        child: InkWell(
                          onTap: _isSubmitting ? null : _pickImages,
                          borderRadius: BorderRadius.circular(20),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 7),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.add_photo_alternate_rounded,
                                  color: Color(0xFF10B981),
                                  size: 17,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _selectedImages.isEmpty
                                      ? "Add Flyer / Photos"
                                      : "Photos (${_selectedImages.length}/$_maxImages)",
                                  style: AppFonts.text(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: isDark
                                        ? const Color(0xFF34D399)
                                        : const Color(0xFF047857),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          "Up to $_maxImages flyers • JPG, PNG, WebP",
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: AppFonts.text(
                            fontSize: 11,
                            color: subTextColor.withValues(alpha: 0.8),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          if (showBottomButton) ...[
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                onPressed: _isSubmitting ? null : _submit,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 18),
                label: Text(
                  _isSubmitting ? "Publishing..." : "Publish ${widget.type}",
                  style: AppFonts.text(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ],
        ],
      );
    }

    Widget buildLivePreviewPanel({bool includePublishCard = false}) {
      final String previewTitle = _titleController.text.trim();
      final String previewBody = _descController.toMarkdown().trim();
      final String todayStr = DateFormat('EEE, d MMM y').format(DateTime.now());
      final bool isReady = previewTitle.length >= 3 &&
          (previewBody.isNotEmpty || _selectedImages.isNotEmpty);

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.visibility_outlined, size: 16, color: accentColor),
              const SizedBox(width: 6),
              Text(
                "LIVE PREVIEW",
                style: AppFonts.text(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: subTextColor,
                  letterSpacing: 0.7,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: borderColor),
              boxShadow: [
                if (!isDark)
                  BoxShadow(
                    color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(19),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_selectedImages.isNotEmpty)
                    SizedBox(
                      width: double.infinity,
                      height: 230,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ClipRect(
                            child: Transform.scale(
                              scale: 1.15,
                              child: ImageFiltered(
                                imageFilter: ImageFilter.blur(
                                  sigmaX: 20,
                                  sigmaY: 20,
                                  tileMode: TileMode.clamp,
                                ),
                                child: _buildImageThumbnail(
                                  _selectedImages.first,
                                  height: 230,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          ),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.black.withValues(
                                      alpha: isDark ? 0.40 : 0.20),
                                  Colors.black.withValues(
                                      alpha: isDark ? 0.54 : 0.32),
                                ],
                              ),
                            ),
                          ),
                          Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 10),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: _buildImageThumbnail(
                                  _selectedImages.first,
                                  height: 210,
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                          ),
                          if (_selectedImages.length > 1)
                            Positioned(
                              top: 10,
                              right: 10,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 9, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.65),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  "+${_selectedImages.length - 1} more",
                                  style: AppFonts.text(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 9, vertical: 3.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981)
                                    .withValues(alpha: isDark ? 0.18 : 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                (_isEvent ? _eventType : "PROGRAMME")
                                    .toUpperCase(),
                                style: AppFonts.text(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.7,
                                  color: isDark
                                      ? const Color(0xFF34D399)
                                      : const Color(0xFF047857),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              todayStr,
                              style: AppFonts.text(
                                fontSize: 12,
                                color: subTextColor,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          previewTitle.isNotEmpty
                              ? previewTitle
                              : (_isEvent
                                  ? "Your headline will appear here"
                                  : "Your programme title will appear here"),
                          style: AppFonts.display(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: previewTitle.isNotEmpty
                                ? textColor
                                : subTextColor.withValues(alpha: 0.6),
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (previewBody.isNotEmpty)
                          EditorialRichContent(text: previewBody)
                        else
                          Text(
                            _selectedImages.isNotEmpty
                                ? "Flyer-only post ready to publish."
                                : "Start writing on the left or attach a flyer to preview how alumni will see this post.",
                            style: AppFonts.body(
                              fontSize: 13.5,
                              height: 1.5,
                              color: subTextColor.withValues(alpha: 0.75),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (includePublishCard) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.campaign_outlined,
                        size: 18,
                        color: accentColor,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          "Instant Alumni Broadcast",
                          style: AppFonts.text(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: textColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    "Publishing notifies all verified ASCON alumni automatically and updates the Home feed.",
                    style: AppFonts.body(
                      fontSize: 12.5,
                      height: 1.45,
                      color: subTextColor,
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton.icon(
                      onPressed: (_isSubmitting || !isReady) ? null : _submit,
                      icon: _isSubmitting
                          ? const SizedBox(
                              width: 17,
                              height: 17,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(Icons.send_rounded, size: 17),
                      label: Text(
                        _isSubmitting
                            ? "Publishing..."
                            : "Publish ${widget.type}",
                        style: AppFonts.text(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        disabledBackgroundColor:
                            isDark ? Colors.grey[800] : Colors.grey[300],
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _confirmExit();
      },
      child: Scaffold(
        backgroundColor: scaffoldBg,
        appBar: AppBar(
          backgroundColor: cardColor,
          foregroundColor: textColor,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _isSubmitting ? null : _confirmExit,
          ),
          title: Text(
            _isEvent ? "New Event / News" : "New Programme",
            style: AppFonts.display(
              fontSize: 17.5,
              fontWeight: FontWeight.w800,
              color: textColor,
            ),
          ),
          actions: [
            if (!isWideViewport)
              TextButton.icon(
                onPressed: _isSubmitting
                    ? null
                    : () =>
                        setState(() => _mobilePreviewMode = !_mobilePreviewMode),
                icon: Icon(
                  _mobilePreviewMode
                      ? Icons.edit_outlined
                      : Icons.visibility_outlined,
                  size: 16,
                  color: accentColor,
                ),
                label: Text(
                  _mobilePreviewMode ? "Edit" : "Preview",
                  style: AppFonts.text(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: accentColor,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Center(
                child: _isSubmitting
                    ? SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: accentColor,
                        ),
                      )
                    : ElevatedButton(
                        onPressed: _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryColor,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 18, vertical: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                        child: Text(
                          "Publish",
                          style: AppFonts.text(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
              ),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Divider(height: 1, color: borderColor),
          ),
        ),
        body: SafeArea(
          top: false,
          child: Form(
            key: _formKey,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final bool isWide = constraints.maxWidth >= 900;

                if (isWide) {
                  return Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1180),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(24, 22, 24, 40),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 6,
                              child: buildComposerPanel(
                                showBottomButton: false,
                              ),
                            ),
                            const SizedBox(width: 24),
                            Expanded(
                              flex: 4,
                              child: buildLivePreviewPanel(
                                includePublishCard: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }

                // Mobile: Edge-to-edge full-width composer (or preview)
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
                  child: _mobilePreviewMode
                      ? buildLivePreviewPanel(includePublishCard: true)
                      : buildComposerPanel(showBottomButton: true),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}