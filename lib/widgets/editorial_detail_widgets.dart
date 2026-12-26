import 'dart:convert';
import 'dart:typed_data';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:ascon_mobile/config/theme.dart';
import 'package:url_launcher/url_launcher.dart';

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
    if (oldWidget.images != widget.images) {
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

  Widget _buildImageItem(String src, bool isDark) {
    if (src.startsWith('http')) {
      if (kIsWeb) {
        return Image.network(
          src,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => _fallbackPlaceholder(isDark),
        );
      }
      return CachedNetworkImage(
        imageUrl: src,
        fit: BoxFit.contain,
        placeholder: (_, __) => Center(
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: isDark ? Colors.green[300] : const Color(0xFF1B5E3A),
          ),
        ),
        errorWidget: (_, __, ___) => _fallbackPlaceholder(isDark),
      );
    }

    final bytes = _decodedBase64[src];
    if (bytes != null) {
      return Image.memory(
        bytes,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => _fallbackPlaceholder(isDark),
      );
    }
    return _fallbackPlaceholder(isDark);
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

/// Shared formatted description with **bold**, *italic*, bullets, and safe Link Cards.
class EditorialRichContent extends StatelessWidget {
  final String text;

  const EditorialRichContent({super.key, required this.text});

  Future<void> _openUrl(BuildContext context, String rawUrl) async {
    try {
      final normalized =
          rawUrl.startsWith('http') ? rawUrl : 'https://$rawUrl';
      final uri = Uri.tryParse(normalized);
      if (uri != null &&
          (uri.scheme == 'http' || uri.scheme == 'https') &&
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

  Widget _buildLinkCard(BuildContext context, String url, bool isDark) {
    final String host = (Uri.tryParse(url)?.host ?? "").toLowerCase();
    final String domain = host.isNotEmpty ? host : "website";

    IconData icon = Icons.link_rounded;
    String title = "External Resource";
    Color badgeColor = const Color(0xFF3B82F6);

    if (host == 'drive.google.com' || host.endsWith('.drive.google.com')) {
      icon = Icons.add_to_drive_rounded;
      title = "Google Drive Document";
      badgeColor = const Color(0xFF10B981);
    } else if (host == 'youtube.com' ||
        host.endsWith('.youtube.com') ||
        host == 'youtu.be') {
      icon = Icons.play_circle_fill_rounded;
      title = "YouTube Video";
      badgeColor = Colors.redAccent;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: isDark
            ? const Color(0xFF222222)
            : badgeColor.withValues(alpha: 0.06),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : badgeColor.withValues(alpha: 0.22),
          ),
        ),
        child: InkWell(
          onTap: () => _openUrl(context, url),
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: isDark ? 0.18 : 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: badgeColor, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.text(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: isDark ? Colors.white : const Color(0xFF111827),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        domain,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.text(
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.open_in_new_rounded,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                  size: 16,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  TextSpan _parseRichText(String line, TextStyle baseStyle, bool isDark) {
    final List<TextSpan> spans = [];
    final regex = RegExp(r'\*\*(.*?)\*\*|\*(.*?)\*');
    int lastEnd = 0;

    for (final match in regex.allMatches(line)) {
      if (match.start > lastEnd) {
        spans.add(TextSpan(text: line.substring(lastEnd, match.start)));
      }
      if (match.group(1) != null) {
        spans.add(TextSpan(
          text: match.group(1),
          style: baseStyle.copyWith(
            fontWeight: FontWeight.w800,
            color: isDark ? Colors.white : const Color(0xFF111827),
          ),
        ));
      } else if (match.group(2) != null) {
        spans.add(TextSpan(
          text: match.group(2),
          style: baseStyle.copyWith(fontStyle: FontStyle.italic),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseStyle = AppFonts.text(
      fontSize: 15,
      height: 1.65,
      color: isDark ? Colors.grey[300] : const Color(0xFF374151),
    );

    final paragraphs = text.split('\n');
    final mdLinkRegex = RegExp(
      r'\[([^\]]+)\]\((https?:\/\/[^\s\)]+)\)',
      caseSensitive: false,
    );
    final bareUrlRegex = RegExp(
      r'(?<!\()https?:\/\/[^\s\)]+',
      caseSensitive: false,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: paragraphs.map((paragraph) {
        if (paragraph.trim().isEmpty) return const SizedBox(height: 8);

        final List<String> extractedUrls = [];
        String cleanText = paragraph.replaceAllMapped(mdLinkRegex, (m) {
          final label = m.group(1)!.trim();
          final url = m.group(2)!.trim();
          extractedUrls.add(url);
          return label;
        });

        for (final match in bareUrlRegex.allMatches(cleanText).toList()) {
          final rawMatch = match.group(0)!;
          final cleanUrl = rawMatch.replaceAll(RegExp(r'[).,;:!?]+$'), '');
          if (!extractedUrls.contains(cleanUrl)) {
            extractedUrls.add(cleanUrl);
          }
          cleanText = cleanText
              .replaceFirst(rawMatch, '')
              .replaceAll(RegExp(r'\s{2,}'), ' ')
              .trim();
        }

        Widget textWidget;
        final trimmedLeft = cleanText.trimLeft();
        if (cleanText.isEmpty) {
          textWidget = const SizedBox.shrink();
        } else if (trimmedLeft.startsWith('- ') ||
            trimmedLeft.startsWith('* ') ||
            trimmedLeft.startsWith('• ')) {
          final bulletBody = trimmedLeft.substring(2).trimLeft();
          textWidget = Padding(
            padding: const EdgeInsets.only(bottom: 7, left: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "•  ",
                  style: baseStyle.copyWith(
                    fontWeight: FontWeight.w900,
                    color: isDark ? Colors.green[300] : const Color(0xFF1B5E3A),
                  ),
                ),
                Expanded(
                  child: SelectableText.rich(
                    _parseRichText(bulletBody, baseStyle, isDark),
                  ),
                ),
              ],
            ),
          );
        } else {
          textWidget = Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SelectableText.rich(
              _parseRichText(cleanText, baseStyle, isDark),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            textWidget,
            ...extractedUrls.map((u) => _buildLinkCard(context, u, isDark)),
          ],
        );
      }).toList(),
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