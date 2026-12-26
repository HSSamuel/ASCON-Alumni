import 'package:flutter/material.dart';
import 'package:ascon_mobile/config/theme.dart';

import 'highlight_card.dart';

class HighlightsSection extends StatelessWidget {
  final List<dynamic> highlights;
  final bool isSearching;

  const HighlightsSection({
    super.key,
    required this.highlights,
    required this.isSearching,
  });

  @override
  Widget build(BuildContext context) {
    final validItems = highlights
        .whereType()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    if (validItems.isEmpty || isSearching) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final double textScale =
        MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.3);

    return SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Row(
              children: [
                const Icon(
                  Icons.auto_awesome_rounded,
                  size: 16,
                  color: Color(0xFFD4AF37),
                ),
                const SizedBox(width: 6),
                Text(
                  "ASCON Highlights",
                  style: AppFonts.text(
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                    color: textColor,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 146.0 * textScale,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: validItems.length,
              itemBuilder: (context, index) => HighlightCard(
                item: validItems[index],
              ),
            ),
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}