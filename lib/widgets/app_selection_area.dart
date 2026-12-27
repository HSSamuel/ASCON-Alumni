import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

/// Unified long-press text highlighting and copy wrapper.
/// - Enables smooth cross-paragraph drag selection.
/// - Applies high-contrast ASCON Emerald / Mint (or Champagne Gold on brand surfaces) highlight colors.
/// - Adds subtle haptic feedback on highlight start and a "Copied to clipboard" confirmation on Copy.
class AppSelectionArea extends StatefulWidget {
  final Widget child;
  final bool onBrandSurface;

  const AppSelectionArea({
    super.key,
    required this.child,
    this.onBrandSurface = false,
  });

  @override
  State<AppSelectionArea> createState() => _AppSelectionAreaState();
}

class _AppSelectionAreaState extends State<AppSelectionArea> {
  bool _hasActiveSelection = false;

  void _handleSelectionChanged(SelectedContent? content) {
    final bool hasNow =
        content != null && content.plainText.trim().isNotEmpty;
    if (hasNow && !_hasActiveSelection && !kIsWeb) {
      HapticFeedback.selectionClick();
    }
    _hasActiveSelection = hasNow;
  }

  Widget _buildContextMenu(
    BuildContext context,
    SelectableRegionState selectableRegionState,
  ) {
    final List<ContextMenuButtonItem> items =
        selectableRegionState.contextMenuButtonItems.map((item) {
      if (item.type == ContextMenuButtonType.copy && item.onPressed != null) {
        final VoidCallback originalCopy = item.onPressed!;
        return ContextMenuButtonItem(
          type: item.type,
          label: item.label,
          onPressed: () {
            originalCopy();
            if (!kIsWeb) {
              HapticFeedback.lightImpact();
            }
            final messenger = ScaffoldMessenger.maybeOf(context);
            if (messenger != null) {
              messenger
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  const SnackBar(
                    content: Text('Copied to clipboard'),
                    behavior: SnackBarBehavior.floating,
                    duration: Duration(seconds: 2),
                  ),
                );
            }
          },
        );
      }
      return item;
    }).toList();

    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: selectableRegionState.contextMenuAnchors,
      buttonItems: items,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final TextSelectionThemeData selectionTheme = widget.onBrandSurface
        ? TextSelectionThemeData(
            cursorColor: const Color(0xFFE6C367),
            selectionColor: const Color(0xFFE6C367).withValues(alpha: 0.36),
            selectionHandleColor: const Color(0xFFE6C367),
          )
        : (isDark
            ? TextSelectionThemeData(
                cursorColor: const Color(0xFF34D399),
                selectionColor:
                    const Color(0xFF34D399).withValues(alpha: 0.30),
                selectionHandleColor: const Color(0xFF34D399),
              )
            : TextSelectionThemeData(
                cursorColor: const Color(0xFF1B5E3A),
                selectionColor:
                    const Color(0xFF10B981).withValues(alpha: 0.26),
                selectionHandleColor: const Color(0xFF1B5E3A),
              ));

    return TextSelectionTheme(
      data: selectionTheme,
      child: SelectionArea(
        onSelectionChanged: _handleSelectionChanged,
        contextMenuBuilder: _buildContextMenu,
        child: widget.child,
      ),
    );
  }
}