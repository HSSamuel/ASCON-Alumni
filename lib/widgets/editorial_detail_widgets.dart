import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb, listEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:ascon_mobile/config/theme.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_selection_area.dart';
import 'full_screen_image.dart';
import 'updates/post_image_gallery.dart';

/// Extracts a deduplicated list of image URLs/strings from an Event or Programme map.
List<String> extractEditorialImages(Map<String, dynamic> doc) {
  final Set<String> seen = {};
  final List<String> result = [];

  void addIfValid(dynamic val) {
    if (val is! String) return;
    final trimmed = val.trim();
    if (trimmed.isNotEmpty && seen.add(trimmed)) {
      result.add(trimmed);
    }
  }

  if (doc['images'] is List) {
    for (final item in doc['images'] as List) {
      addIfValid(item);
    }
  }
  addIfValid(doc['image']);
  addIfValid(doc['imageUrl']);

  return result;
}

/// Clean swipeable gallery that preserves full flyers/portraits without cropping.
class EditorialMediaCarousel extends StatefulWidget {
  final List<String> images;
  final String heroPrefix;
  final IconData fallbackIcon;
  final double height;

  const EditorialMediaCarousel({
    super.key,
    required this.images,
    required this.heroPrefix,
    this.fallbackIcon = Icons.event_note_rounded,
    this.height = 260,
  });

  @override
  State<EditorialMediaCarousel> createState() => _EditorialMediaCarouselState();
}

class _EditorialMediaCarouselState extends State<EditorialMediaCarousel> {
  final PageController _pageController = PageController();
  int _currentIndex = 0;
  final Map<String, Uint8List?> _decodedBase64 = {};

  @override
  void initState() {
    super.initState();
    _cacheBase64Images();
  }

  @override
  void didUpdateWidget(covariant EditorialMediaCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.images, widget.images)) {
      final activeSet = widget.images.toSet();
      _decodedBase64.removeWhere((k, _) => !activeSet.contains(k));
      _cacheBase64Images();
      if (_currentIndex >= widget.images.length) {
        _currentIndex = 0;
        if (_pageController.hasClients) {
          _pageController.jumpToPage(0);
        }
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _cacheBase64Images() {
    for (final src in widget.images) {
      if (src.startsWith('http') || _decodedBase64.containsKey(src)) continue;
      try {
        final clean = src.contains(',') ? src.split(',').last : src;
        _decodedBase64[src] = base64Decode(clean);
      } catch (_) {
        _decodedBase64[src] = null;
      }
    }
  }

  void _openZoom(String imageUrl, int index) {
    if (imageUrl.isEmpty) return;
    final bool allNetwork =
        widget.images.length > 1 && widget.images.every((u) => u.startsWith('http'));
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => allNetwork
            ? FullScreenGallery(images: widget.images, initialIndex: index)
            : FullScreenImage(
                imageUrl: imageUrl,
                heroTag: '${widget.heroPrefix}_$index',
              ),
      ),
    );
  }

  Widget _buildRawImage(
    String src,
    bool isDark, {
    required BoxFit fit,
    bool isBackdrop = false,
  }) {
    if (src.startsWith('http')) {
      if (kIsWeb) {
        return Image.network(
          src,
          fit: fit,
          errorBuilder: (_, __, ___) =>
              isBackdrop ? const SizedBox.shrink() : _fallbackPlaceholder(isDark),
        );
      }
      return CachedNetworkImage(
        imageUrl: src,
        fit: fit,
        memCacheWidth: isBackdrop ? 220 : 1200,
        placeholder: (_, __) => isBackdrop
            ? const SizedBox.shrink()
            : Center(
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: isDark ? Colors.green[300] : const Color(0xFF1B5E3A),
                ),
              ),
        errorWidget: (_, __, ___) =>
            isBackdrop ? const SizedBox.shrink() : _fallbackPlaceholder(isDark),
      );
    }

    final bytes = _decodedBase64[src];
    if (bytes != null) {
      return Image.memory(
        bytes,
        fit: fit,
        errorBuilder: (_, __, ___) =>
            isBackdrop ? const SizedBox.shrink() : _fallbackPlaceholder(isDark),
      );
    }
    return isBackdrop ? const SizedBox.shrink() : _fallbackPlaceholder(isDark);
  }

  Widget _buildImageItem(String src, bool isDark) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // 1. Softly blurred ambient backdrop filling edge-to-edge
        ClipRect(
          child: Transform.scale(
            scale: 1.15,
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(
                sigmaX: 22,
                sigmaY: 22,
                tileMode: TileMode.clamp,
              ),
              child: _buildRawImage(
                src,
                isDark,
                fit: BoxFit.cover,
                isBackdrop: true,
              ),
            ),
          ),
        ),
        // 2. Subtle dark scrim so bright flyers & dark screenshots both pop
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: isDark ? 0.42 : 0.22),
                Colors.black.withValues(alpha: isDark ? 0.56 : 0.34),
              ],
            ),
          ),
        ),
        // 3. Crisp uncropped foreground flyer with floating shadow
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.32),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: _buildRawImage(src, isDark, fit: BoxFit.contain),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _fallbackPlaceholder(bool isDark) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF14452B), Color(0xFF26734A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Icon(
          widget.fallbackIcon,
          size: 54,
          color: Colors.white.withValues(alpha: 0.35),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceBg =
        isDark ? const Color(0xFF171717) : const Color(0xFFF3F5F7);

    if (widget.images.isEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: SizedBox(
          height: 180,
          width: double.infinity,
          child: _fallbackPlaceholder(isDark),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Container(
            height: widget.height,
            width: double.infinity,
            decoration: BoxDecoration(
              color: surfaceBg,
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.grey.withValues(alpha: 0.16),
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                PageView.builder(
                  controller: _pageController,
                  itemCount: widget.images.length,
                  onPageChanged: (i) => setState(() => _currentIndex = i),
                  itemBuilder: (context, index) {
                    final src = widget.images[index];
                    return GestureDetector(
                      onTap: () => _openZoom(src, index),
                      child: Hero(
                        tag: '${widget.heroPrefix}_$index',
                        child: _buildImageItem(src, isDark),
                      ),
                    );
                  },
                ),
                // Photo Counter Pill (when multiple images)
                if (widget.images.length > 1)
                  Positioned(
                    top: 12,
                    left: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.62),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        "${_currentIndex + 1} / ${widget.images.length}",
                        style: AppFonts.text(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                // Expand / Fullscreen Button
                Positioned(
                  bottom: 12,
                  right: 12,
                  child: GestureDetector(
                    onTap: () =>
                        _openZoom(widget.images[_currentIndex], _currentIndex),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.62),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.open_in_full_rounded,
                            color: Colors.white,
                            size: 13.5,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            "Zoom",
                            style: AppFonts.text(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (widget.images.length > 1) ...[
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(widget.images.length, (index) {
              final active = index == _currentIndex;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: active ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: active
                      ? (isDark ? Colors.green[300] : const Color(0xFF1B5E3A))
                      : Colors.grey.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(3),
                ),
              );
            }),
          ),
        ],
      ],
    );
  }
}

/// Compact Slate/Emerald inline pill for Date, Location, Duration, or Fee.
class EditorialMetaPill extends StatelessWidget {
  final IconData icon;
  final String text;
  final bool highlight;

  const EditorialMetaPill({
    super.key,
    required this.icon,
    required this.text,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color bgColor = highlight
        ? const Color(0xFF10B981).withValues(alpha: isDark ? 0.16 : 0.10)
        : (isDark
            ? Colors.white.withValues(alpha: 0.08)
            : const Color(0xFFF1F5F9));
    final Color iconColor = highlight
        ? (isDark ? const Color(0xFF34D399) : const Color(0xFF047857))
        : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569));
    final Color labelColor = highlight
        ? (isDark ? const Color(0xFF6EE7B7) : const Color(0xFF14532D))
        : (isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlight
              ? const Color(0xFF10B981).withValues(alpha: 0.25)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : const Color(0xFFE2E8F0)),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: iconColor),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: AppFonts.text(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: labelColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared formatted description with continuous multi-paragraph long-press highlighting,
/// headings, blockquotes, bullets, numbered lists, inline formatting, and safe Link Cards.
class EditorialRichContent extends StatefulWidget {
  final String text;

  const EditorialRichContent({super.key, required this.text});

  @override
  State<EditorialRichContent> createState() => _EditorialRichContentState();
}

class _EditorialRichContentState extends State<EditorialRichContent> {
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

  Future<void> _openUrl(BuildContext context, String rawUrl) async {
    try {
      final bool hasScheme = RegExp(r'^(https?|mailto|tel):', caseSensitive: false)
          .hasMatch(rawUrl);
      final normalized = hasScheme ? rawUrl : 'https://$rawUrl';
      final uri = Uri.tryParse(normalized);
      if (uri != null &&
          const {'http', 'https', 'mailto', 'tel'}.contains(uri.scheme) &&
          await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return;
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Could not open link.")),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Could not open link.")),
        );
      }
    }
  }

  static final RegExp _hashtagOnlyLineRegex =
      RegExp(r'^(?:#[A-Za-z][A-Za-z0-9_]{1,49}\s*)+$');
  static final RegExp _hashtagExtractRegex =
      RegExp(r'#[A-Za-z][A-Za-z0-9_]{1,49}');

  Widget _buildHashtagPills(List<String> tags, bool isDark) {
    final Color accent =
        isDark ? const Color(0xFF34D399) : const Color(0xFF047857);
    final Color hashTint =
        isDark ? const Color(0xFFE6C367) : const Color(0xFF10B981);

    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Wrap(
        spacing: 7,
        runSpacing: 7,
        children: tags.map((tag) {
          final String body = tag.startsWith('#') ? tag.substring(1) : tag;
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981)
                  .withValues(alpha: isDark ? 0.14 : 0.09),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: const Color(0xFF10B981)
                    .withValues(alpha: isDark ? 0.30 : 0.22),
              ),
            ),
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
                    text: body,
                    style: AppFonts.text(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  TextSpan _parseRichSpans(
    BuildContext context,
    String line,
    TextStyle baseStyle,
    bool isDark,
  ) {
    final List<InlineSpan> spans = [];
    final Color linkColor =
        isDark ? const Color(0xFF34D399) : const Color(0xFF047857);
    final Color hashtagColor =
        isDark ? const Color(0xFF6EE7B7) : const Color(0xFF0F766E);
    final Color codeBg = isDark
        ? Colors.white.withValues(alpha: 0.09)
        : const Color(0xFFF1F5F9);

    final tokenRegex = RegExp(
      r'\[([^\]]+)\]\((https?:\/\/[^\s\)]+)\)'
      r'|\*\*\*([^\*\n]+?)\*\*\*'
      r'|\*\*([^\*\n]+?)\*\*'
      r'|\*([^\*\n]+?)\*'
      r'|~~([^~\n]+?)~~'
      r'|`([^`\n]+?)`'
      r'|(https?:\/\/[^\s\)]+)'
      r'|(?:^|(?<=\s))(#[A-Za-z][A-Za-z0-9_]{1,49})',
      caseSensitive: false,
    );

    int lastEnd = 0;

    for (final match in tokenRegex.allMatches(line)) {
      if (match.start > lastEnd) {
        spans.add(TextSpan(text: line.substring(lastEnd, match.start)));
      }

      if (match.group(1) != null && match.group(2) != null) {
        final label = match.group(1)!;
        final url = match.group(2)!;
        final rec = TapGestureRecognizer()..onTap = () => _openUrl(context, url);
        _recognizers.add(rec);
        spans.add(TextSpan(
          text: label,
          recognizer: rec,
          style: baseStyle.copyWith(
            color: linkColor,
            fontWeight: FontWeight.w600,
            decoration: TextDecoration.underline,
            decorationColor: linkColor.withValues(alpha: 0.6),
          ),
        ));
      } else if (match.group(3) != null) {
        spans.add(TextSpan(
          text: match.group(3),
          style: baseStyle.copyWith(
            fontWeight: FontWeight.w700,
            fontStyle: FontStyle.italic,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
          ),
        ));
      } else if (match.group(4) != null) {
        spans.add(TextSpan(
          text: match.group(4),
          style: baseStyle.copyWith(
            fontWeight: FontWeight.w700,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
          ),
        ));
      } else if (match.group(5) != null) {
        spans.add(TextSpan(
          text: match.group(5),
          style: baseStyle.copyWith(fontStyle: FontStyle.italic),
        ));
      } else if (match.group(6) != null) {
        spans.add(TextSpan(
          text: match.group(6),
          style: baseStyle.copyWith(
            decoration: TextDecoration.lineThrough,
            color: isDark ? Colors.grey[400] : Colors.grey[600],
          ),
        ));
      } else if (match.group(7) != null) {
        spans.add(TextSpan(
          text: ' ${match.group(7)} ',
          style: baseStyle.copyWith(
            fontFamily: 'monospace',
            fontSize: (baseStyle.fontSize ?? 14) - 1,
            backgroundColor: codeBg,
            color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF14532D),
          ),
        ));
      } else if (match.group(8) != null) {
        final raw = match.group(8)!;
        final clean = raw.replaceAll(RegExp(r'[).,;:!?]+$'), '');
        final trailing = raw.substring(clean.length);
        final rec = TapGestureRecognizer()
          ..onTap = () => _openUrl(context, clean);
        _recognizers.add(rec);
        spans.add(TextSpan(
          text: clean,
          recognizer: rec,
          style: baseStyle.copyWith(
            color: linkColor,
            fontWeight: FontWeight.w600,
            decoration: TextDecoration.underline,
            decorationColor: linkColor.withValues(alpha: 0.55),
          ),
        ));
        if (trailing.isNotEmpty) {
          spans.add(TextSpan(text: trailing));
        }
      } else if (match.group(9) != null) {
        spans.add(TextSpan(
          text: match.group(9),
          style: baseStyle.copyWith(
            color: hashtagColor,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        ));
      }
      lastEnd = match.end;
    }

    if (lastEnd < line.length) {
      spans.add(TextSpan(text: line.substring(lastEnd)));
    }
    return TextSpan(style: baseStyle, children: spans);
  }

  @override
  Widget build(BuildContext context) {
    _clearRecognizers();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color headingColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final Color accentColor =
        isDark ? const Color(0xFF34D399) : const Color(0xFF1B5E3A);
    final baseStyle = AppFonts.bodyCopy(
      color: isDark ? const Color(0xFFE5E7EB) : const Color(0xFF1E293B),
    );

    final paragraphs = widget.text.split('\n');
    final numberedListRegex = RegExp(r'^(\d+)\.\s+(.*)$');
    final headingRegex = RegExp(r'^(#{1,3})\s+(.*)$');

    return AppSelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: paragraphs.map((paragraph) {
          final String trimmed = paragraph.trim();
          if (trimmed.isEmpty) return const SizedBox(height: 8);

          // Render lines composed solely of #Hashtags as distinct tactile pills
          if (_hashtagOnlyLineRegex.hasMatch(trimmed)) {
            final tags = _hashtagExtractRegex
                .allMatches(trimmed)
                .map((m) => m.group(0)!)
                .toList();
            return _buildHashtagPills(tags, isDark);
          }

          final headingMatch = headingRegex.firstMatch(trimmed);
          final numberedMatch = numberedListRegex.firstMatch(trimmed);

          if (headingMatch != null) {
            final int level = headingMatch.group(1)!.length;
            final String titleBody = headingMatch.group(2)!.trim();
            final double size = level == 1 ? 18.5 : (level == 2 ? 16.5 : 15.0);
            return Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 8),
              child: Text.rich(
                _parseRichSpans(
                  context,
                  titleBody,
                  AppFonts.display(
                    fontSize: size,
                    fontWeight: FontWeight.w800,
                    height: 1.28,
                    color: headingColor,
                  ),
                  isDark,
                ),
              ),
            );
          } else if (trimmed.startsWith('> ')) {
            final quoteBody = trimmed.substring(2).trimLeft();
            return Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: isDark ? 0.12 : 0.06),
                borderRadius: const BorderRadius.horizontal(
                  right: Radius.circular(10),
                ),
                border: Border(
                  left: BorderSide(color: accentColor, width: 3.5),
                ),
              ),
              child: Text.rich(
                _parseRichSpans(
                  context,
                  quoteBody,
                  baseStyle.copyWith(fontStyle: FontStyle.italic),
                  isDark,
                ),
              ),
            );
          } else if (trimmed.startsWith('- ') ||
              trimmed.startsWith('* ') ||
              trimmed.startsWith('• ')) {
            final bulletBody = trimmed.substring(2).trimLeft();
            return Padding(
              padding: const EdgeInsets.only(bottom: 7, left: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "•  ",
                    style: baseStyle.copyWith(
                      fontWeight: FontWeight.w800,
                      color: accentColor,
                    ),
                  ),
                  Expanded(
                    child: Text.rich(
                      _parseRichSpans(context, bulletBody, baseStyle, isDark),
                    ),
                  ),
                ],
              ),
            );
          } else if (numberedMatch != null) {
            final numPrefix = '${numberedMatch.group(1)}. ';
            final itemBody = numberedMatch.group(2)!.trimLeft();
            return Padding(
              padding: const EdgeInsets.only(bottom: 7, left: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    numPrefix,
                    style: baseStyle.copyWith(
                      fontWeight: FontWeight.w700,
                      color: accentColor,
                    ),
                  ),
                  Expanded(
                    child: Text.rich(
                      _parseRichSpans(context, itemBody, baseStyle, isDark),
                    ),
                  ),
                ],
              ),
            );
          } else {
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text.rich(
                _parseRichSpans(context, trimmed, baseStyle, isDark),
              ),
            );
          }
        }).toList(),
      ),
    );
  }
}

/// Shared error state with retry button when deep-linked content fails to fetch.
class EditorialErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const EditorialErrorState({
    super.key,
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor = isDark ? Colors.green[300]! : const Color(0xFF1B5E3A);
    final subTextColor = isDark ? Colors.grey[400]! : Colors.grey[600]!;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded, size: 52, color: Colors.grey[400]),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppFonts.text(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: subTextColor,
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: Icon(Icons.refresh_rounded, size: 18, color: accentColor),
              label: Text(
                "Try Again",
                style: AppFonts.text(
                  fontWeight: FontWeight.w800,
                  color: accentColor,
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: accentColor),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}