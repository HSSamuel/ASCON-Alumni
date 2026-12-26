import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ascon_mobile/config/theme.dart';

class HighlightCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final bool isWideRow;

  const HighlightCard({
    super.key,
    required this.item,
    this.isWideRow = false,
  });

  Widget _buildImage(String imageUrl, bool hasValidImage) {
    if (!hasValidImage) {
      return Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF14452B), Color(0xFF26734A)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Icon(
          Icons.school_rounded,
          color: Colors.white.withValues(alpha: 0.45),
          size: isWideRow ? 28 : 36,
        ),
      );
    }

    if (kIsWeb) {
      return Image.network(
        imageUrl,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
          color: Colors.grey[800],
          child: const Icon(Icons.article_outlined, color: Colors.grey),
        ),
      );
    }

    return CachedNetworkImage(
      imageUrl: imageUrl,
      fit: BoxFit.cover,
      memCacheWidth: 400,
      placeholder: (_, __) => Container(color: Colors.grey[800]),
      errorWidget: (_, __, ___) => Container(
        color: Colors.grey[800],
        child: const Icon(Icons.article_outlined, color: Colors.grey),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = Theme.of(context).cardColor;
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final subTextColor = isDark ? Colors.grey[400]! : Colors.grey[600]!;
    final accentColor = isDark ? Colors.green[300]! : const Color(0xFF1B5E3A);

    final String title = item['title']?.toString() ?? "ASCON Highlight";
    final String fee = (item['fee'] ?? '').toString().trim();
    final String duration = (item['duration'] ?? '').toString().trim();
    final String lowerDur = duration.toLowerCase();
    final bool hasDuration = duration.isNotEmpty &&
        lowerDur != 'nil' &&
        lowerDur != 'n/a' &&
        lowerDur != 'none' &&
        lowerDur != '-';

    String image = (item['image'] ?? item['imageUrl'] ?? '').toString().trim();
    if (image.isEmpty &&
        item['images'] is List &&
        (item['images'] as List).isNotEmpty) {
      image = item['images'][0].toString().trim();
    }
    final bool hasValidImage = image.startsWith('http');

    void openDetail() {
      context.push('/programme_detail', extra: {'programme': item});
    }

    // Sidebar card layout for wide screens
    if (isWideRow) {
      return Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.grey.withValues(alpha: 0.16),
          ),
          boxShadow: [
            if (!isDark)
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
          ],
        ),
        child: InkWell(
          onTap: openDetail,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 66,
                    height: 66,
                    child: _buildImage(image, hasValidImage),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.text(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: textColor,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          if (hasDuration) ...[
                            Icon(Icons.timer_outlined,
                                size: 12, color: subTextColor),
                            const SizedBox(width: 3),
                            Flexible(
                              child: Text(
                                duration,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFonts.text(
                                  fontSize: 11,
                                  color: subTextColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ] else if (fee.isNotEmpty)
                            Flexible(
                              child: Text(
                                fee,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFonts.text(
                                  fontSize: 11,
                                  color: isDark
                                      ? const Color(0xFFF0C95C)
                                      : const Color(0xFF9E7B14),
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          const Spacer(),
                          Text(
                            "Read →",
                            style: AppFonts.text(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: accentColor,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Mobile horizontal editorial card
    return Container(
      width: 148,
      margin: const EdgeInsets.only(right: 12),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.grey.withValues(alpha: 0.16),
        ),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          onTap: openDetail,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 92,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _buildImage(image, hasValidImage),
                    Positioned(
                      top: 7,
                      left: 7,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color:
                              const Color(0xFF1B5E3A).withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          "BRIEF",
                          style: AppFonts.text(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(9, 7, 9, 7),
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.text(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: textColor,
                      height: 1.25,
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
}