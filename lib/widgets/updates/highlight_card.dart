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

  static const Set<String> _placeholderMeta = {
    'nil',
    'n/a',
    'na',
    'none',
    '-',
    'tba',
    'tbd',
    'check flyer',
    'see flyer',
    'check brochure',
  };

  bool _isMeaningfulMeta(String value) {
    final clean = value.trim().toLowerCase();
    return clean.isNotEmpty && !_placeholderMeta.contains(clean);
  }

  Widget _fallbackArt() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF0B3521), Color(0xFF1B5E3A), Color(0xFF2B7A50)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Icon(
          Icons.school_rounded,
          color: Colors.white.withValues(alpha: 0.30),
          size: isWideRow ? 28 : 38,
        ),
      ),
    );
  }

  Widget _buildImage(String imageUrl, bool hasValidImage) {
    if (!hasValidImage) return _fallbackArt();

    if (kIsWeb) {
      return Image.network(
        imageUrl,
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
        errorBuilder: (_, __, ___) => _fallbackArt(),
      );
    }

    return CachedNetworkImage(
      imageUrl: imageUrl,
      fit: BoxFit.cover,
      alignment: Alignment.topCenter,
      memCacheWidth: 480,
      placeholder: (_, __) => _fallbackArt(),
      errorWidget: (_, __, ___) => _fallbackArt(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = Theme.of(context).cardColor;
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final subTextColor = isDark ? Colors.grey[400]! : Colors.grey[600]!;
    final accentColor = isDark ? const Color(0xFF34D399) : const Color(0xFF1B5E3A);

    final String title = (item['title'] ?? 'ASCON Highlight').toString().trim();
    final String fee = (item['fee'] ?? '').toString().trim();
    final String duration = (item['duration'] ?? '').toString().trim();
    final bool hasDuration = _isMeaningfulMeta(duration);
    final bool hasFee = _isMeaningfulMeta(fee);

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
                : const Color(0xFFE2E8F0),
          ),
          boxShadow: [
            if (!isDark)
              BoxShadow(
                color: const Color(0xFF0F172A).withValues(alpha: 0.04),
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
                        style: AppFonts.display(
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
                            Icon(Icons.schedule_rounded,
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
                          ] else if (hasFee)
                            Flexible(
                              child: Text(
                                fee,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFonts.text(
                                  fontSize: 11,
                                  color: isDark
                                      ? const Color(0xFFE6C367)
                                      : const Color(0xFF9E7B14),
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            )
                          else
                            Text(
                              "ASCON Brief",
                              style: AppFonts.text(
                                fontSize: 11,
                                color: subTextColor,
                                fontWeight: FontWeight.w600,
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

    // Mobile full-bleed Deep Emerald poster card
    return Container(
      width: 164,
      margin: const EdgeInsets.only(right: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.12)
              : const Color(0xFF0B3521).withValues(alpha: 0.14),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF092A1B)
                .withValues(alpha: isDark ? 0.34 : 0.15),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Top-aligned full-bleed flyer
            _buildImage(image, hasValidImage),

            // 2. Smooth Deep Emerald scrim
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.32, 0.64, 1.0],
                  colors: [
                    Colors.black.withValues(alpha: 0.34),
                    const Color(0xFF0B3521).withValues(alpha: 0.14),
                    const Color(0xFF0A2E1D).withValues(alpha: 0.88),
                    const Color(0xFF071F14).withValues(alpha: 0.98),
                  ],
                ),
              ),
            ),

            // 3. Subtle Champagne Gold glow
            Positioned(
              right: -20,
              bottom: -20,
              child: IgnorePointer(
                child: Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        const Color(0xFFE6C367).withValues(alpha: 0.18),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // 4. Full-card tap ripple
            Positioned.fill(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: openDetail,
                  splashColor: Colors.white.withValues(alpha: 0.14),
                  highlightColor: Colors.white.withValues(alpha: 0.06),
                ),
              ),
            ),

            // 5. Top-left frosted BRIEF badge
            Positioned(
              top: 9,
              left: 9,
              child: IgnorePointer(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7.5, vertical: 3.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0B3521).withValues(alpha: 0.82),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: const Color(0xFFE6C367).withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 5,
                        height: 5,
                        decoration: const BoxDecoration(
                          color: Color(0xFFE6C367),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        "BRIEF",
                        style: AppFonts.text(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // 6. Bottom-aligned executive title & meta row
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: IgnorePointer(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.display(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        height: 1.22,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            hasDuration
                                ? duration
                                : (hasFee ? fee : "Read Brief"),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.text(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: hasFee && !hasDuration
                                  ? const Color(0xFFE6C367)
                                  : Colors.white.withValues(alpha: 0.82),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.arrow_forward_rounded,
                          size: 13,
                          color: Color(0xFFE6C367),
                        ),
                      ],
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
}