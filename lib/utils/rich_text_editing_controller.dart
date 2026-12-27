import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Zero-dependency WYSIWYG rich-text controller that stores clean visible text,
/// renders live Bold, Italic, Strikethrough, Bullet, Link, and #Hashtag spans
/// without showing raw `*` or `~~` characters, and serializes to Markdown on submit.
class RichTextEditingController extends TextEditingController {
  static const int boldBit = 1 << 0;
  static const int italicBit = 1 << 1;
  static const int strikeBit = 1 << 2;

  static final RegExp _hashtagRegex =
      RegExp(r'(?:^|(?<=\s))#[A-Za-z][A-Za-z0-9_]{1,49}');
  static final RegExp _bareUrlRegex =
      RegExp(r'https?:\/\/[^\s\)]+', caseSensitive: false);

  final List<int> _styles;
  final List<String?> _links;

  int _activeStyle = 0;
  bool _hasManualStyleOverride = false;

  RichTextEditingController({super.text})
      : _styles = List<int>.filled(text?.length ?? 0, 0, growable: true),
        _links = List<String?>.filled(text?.length ?? 0, null, growable: true);

  bool get isBoldActive => (_activeStyle & boldBit) != 0;
  bool get isItalicActive => (_activeStyle & italicBit) != 0;
  bool get isStrikeActive => (_activeStyle & strikeBit) != 0;

  bool get isBulletLineActive {
    final sel = selection;
    final int cursor =
        sel.isValid ? sel.baseOffset.clamp(0, text.length) : text.length;
    final int lineStart = _lineStartFor(text, cursor);
    return text.substring(lineStart).startsWith('• ');
  }

  /// Exact character count of the serialized Markdown payload sent to the backend.
  int get markdownLength => toMarkdown().length;

  void _ensureLengths(int len) {
    while (_styles.length < len) {
      _styles.add(0);
    }
    if (_styles.length > len) {
      _styles.removeRange(len, _styles.length);
    }
    while (_links.length < len) {
      _links.add(null);
    }
    if (_links.length > len) {
      _links.removeRange(len, _links.length);
    }
  }

  int _lineStartFor(String source, int offset) {
    final int safeOffset = offset.clamp(0, source.length);
    if (safeOffset == 0) return 0;
    final int prevNewline = source.lastIndexOf('\n', safeOffset - 1);
    return prevNewline == -1 ? 0 : prevNewline + 1;
  }

  void _syncActiveStyleFromSelection(TextSelection sel) {
    if (!sel.isValid || text.isEmpty) {
      _activeStyle = 0;
      return;
    }
    _ensureLengths(text.length);
    if (!sel.isCollapsed) {
      final int start = math.min(sel.start, sel.end).clamp(0, text.length);
      final int end = math.max(sel.start, sel.end).clamp(0, text.length);
      if (start < end) {
        int common = boldBit | italicBit | strikeBit;
        bool sawNonSpace = false;
        for (int i = start; i < end; i++) {
          if (text[i].trim().isEmpty) continue;
          sawNonSpace = true;
          common &= _styles[i];
        }
        _activeStyle = sawNonSpace ? common : _styles[start];
        return;
      }
    }

    final int idx = (sel.baseOffset - 1).clamp(0, text.length - 1);
    // Do not inherit style from a newline or bullet prefix
    if (text[idx] == '\n' || text[idx] == '•') {
      _activeStyle = 0;
    } else {
      _activeStyle = _styles[idx];
    }
  }

  @override
  set value(TextEditingValue newValue) {
    final String oldText = value.text;
    final String newText = newValue.text;

    if (oldText == newText) {
      final bool selectionMoved = value.selection != newValue.selection;
      super.value = newValue;
      if (selectionMoved && !_hasManualStyleOverride) {
        _syncActiveStyleFromSelection(newValue.selection);
      } else if (selectionMoved) {
        _hasManualStyleOverride = false;
        _syncActiveStyleFromSelection(newValue.selection);
      }
      return;
    }

    _ensureLengths(oldText.length);

    if (newText.isEmpty) {
      _styles.clear();
      _links.clear();
      _activeStyle = 0;
      _hasManualStyleOverride = false;
      super.value = newValue;
      return;
    }

    // Determine exact edited range [changeStart, oldEnd) -> [changeStart, newEnd)
    int changeStart = 0;
    int oldEnd = oldText.length;
    int newEnd = newText.length;

    bool resolvedBySelection = false;
    final int delta = newText.length - oldText.length;

    if (delta > 0 && newValue.selection.isCollapsed) {
      final int insertEnd = newValue.selection.baseOffset;
      final int insertStart = insertEnd - delta;
      if (insertStart >= 0 &&
          insertEnd <= newText.length &&
          oldText.substring(0, insertStart) ==
              newText.substring(0, insertStart) &&
          oldText.substring(insertStart) == newText.substring(insertEnd)) {
        changeStart = insertStart;
        oldEnd = insertStart;
        newEnd = insertEnd;
        resolvedBySelection = true;
      }
    } else if (delta < 0 && newValue.selection.isCollapsed) {
      final int deleteStart = newValue.selection.baseOffset;
      final int deleteEnd = deleteStart - delta;
      if (deleteStart >= 0 &&
          deleteEnd <= oldText.length &&
          oldText.substring(0, deleteStart) ==
              newText.substring(0, deleteStart) &&
          oldText.substring(deleteEnd) == newText.substring(deleteStart)) {
        changeStart = deleteStart;
        oldEnd = deleteEnd;
        newEnd = deleteStart;
        resolvedBySelection = true;
      }
    }

    if (!resolvedBySelection) {
      final int minLen = math.min(oldText.length, newText.length);
      int prefix = 0;
      while (prefix < minLen &&
          oldText.codeUnitAt(prefix) == newText.codeUnitAt(prefix)) {
        prefix++;
      }
      int suffix = 0;
      while (suffix < (minLen - prefix) &&
          oldText.codeUnitAt(oldText.length - 1 - suffix) ==
              newText.codeUnitAt(newText.length - 1 - suffix)) {
        suffix++;
      }
      changeStart = prefix;
      oldEnd = oldText.length - suffix;
      newEnd = newText.length - suffix;
    }

    final int insertedLen = newEnd - changeStart;
    final String insertedText =
        insertedLen > 0 ? newText.substring(changeStart, newEnd) : '';

    // Auto-continue or exit bullet lists when pressing Enter
    if (insertedText == '\n' && oldEnd == changeStart) {
      final int prevLineStart = _lineStartFor(oldText, changeStart);
      final String prevLine = oldText.substring(prevLineStart, changeStart);

      if (prevLine == '• ' || prevLine == '•') {
        // Pressing Enter on an empty bullet cleanly exits bullet list mode
        final int removeCount = prevLine.length;
        final String updatedText = oldText.replaceRange(
          prevLineStart,
          prevLineStart + removeCount,
          '',
        );
        _styles.removeRange(prevLineStart, prevLineStart + removeCount);
        _links.removeRange(prevLineStart, prevLineStart + removeCount);
        _ensureLengths(updatedText.length);
        _activeStyle = 0;
        _hasManualStyleOverride = false;
        super.value = TextEditingValue(
          text: updatedText,
          selection: TextSelection.collapsed(offset: prevLineStart),
        );
        return;
      } else if (prevLine.startsWith('• ')) {
        // Continue bullet list automatically on the new line
        const String continuation = '\n• ';
        final String updatedText =
            oldText.replaceRange(changeStart, oldEnd, continuation);
        _styles.replaceRange(
          changeStart,
          oldEnd,
          const [0, 0, 0],
        );
        _links.replaceRange(
          changeStart,
          oldEnd,
          const [null, null, null],
        );
        _ensureLengths(updatedText.length);
        _activeStyle = 0;
        _hasManualStyleOverride = false;
        super.value = TextEditingValue(
          text: updatedText,
          selection: TextSelection.collapsed(
            offset: changeStart + continuation.length,
          ),
        );
        return;
      }
    }

    // Apply active formatting style to newly inserted characters
    final List<int> nextStyles = List<int>.filled(
      insertedLen,
      insertedText.contains('\n') ? 0 : _activeStyle,
    );
    final List<String?> nextLinks = List<String?>.filled(insertedLen, null);

    _styles.replaceRange(changeStart, oldEnd, nextStyles);
    _links.replaceRange(changeStart, oldEnd, nextLinks);
    _ensureLengths(newText.length);

    if (insertedText.endsWith('\n')) {
      _activeStyle = 0;
      _hasManualStyleOverride = false;
    } else if (insertedLen == 0) {
      // Deletion: keep cursor style synced with surrounding text
      _hasManualStyleOverride = false;
      super.value = newValue;
      _syncActiveStyleFromSelection(newValue.selection);
      return;
    }

    super.value = newValue;
  }

  /// Toggles Bold, Italic, or Strikethrough on the selected text,
  /// or switches live typing mode when the cursor is collapsed.
  void toggleStyle(int bit) {
    _ensureLengths(text.length);
    final sel = selection;

    if (sel.isValid && !sel.isCollapsed) {
      final int start = math.min(sel.start, sel.end).clamp(0, text.length);
      final int end = math.max(sel.start, sel.end).clamp(0, text.length);

      bool allHaveBit = true;
      bool sawNonSpace = false;
      for (int i = start; i < end; i++) {
        if (text[i].trim().isEmpty) continue;
        sawNonSpace = true;
        if ((_styles[i] & bit) == 0) {
          allHaveBit = false;
          break;
        }
      }

      final bool shouldEnable = !sawNonSpace || !allHaveBit;
      for (int i = start; i < end; i++) {
        if (shouldEnable) {
          _styles[i] |= bit;
        } else {
          _styles[i] &= ~bit;
        }
      }

      if (shouldEnable) {
        _activeStyle |= bit;
      } else {
        _activeStyle &= ~bit;
      }
      _hasManualStyleOverride = false;
      notifyListeners();
      return;
    }

    _activeStyle ^= bit;
    _hasManualStyleOverride = true;
    notifyListeners();
  }

  /// Toggles a clean visual `• ` bullet prefix on the current line.
  void toggleBulletList() {
    _ensureLengths(text.length);
    final sel = selection;
    final int cursor =
        sel.isValid ? sel.baseOffset.clamp(0, text.length) : text.length;
    final int lineStart = _lineStartFor(text, cursor);

    if (text.substring(lineStart).startsWith('• ')) {
      final String nextText = text.replaceRange(lineStart, lineStart + 2, '');
      _styles.removeRange(lineStart, lineStart + 2);
      _links.removeRange(lineStart, lineStart + 2);
      _ensureLengths(nextText.length);

      final int nextBase = sel.isValid
          ? math.max(lineStart, sel.baseOffset - 2).clamp(0, nextText.length)
          : nextText.length;
      final int nextExtent = sel.isValid
          ? math.max(lineStart, sel.extentOffset - 2).clamp(0, nextText.length)
          : nextText.length;

      super.value = TextEditingValue(
        text: nextText,
        selection: TextSelection(baseOffset: nextBase, extentOffset: nextExtent),
      );
    } else {
      final String nextText = text.replaceRange(lineStart, lineStart, '• ');
      _styles.insertAll(lineStart, const [0, 0]);
      _links.insertAll(lineStart, const [null, null]);
      _ensureLengths(nextText.length);

      final int nextBase = sel.isValid
          ? (sel.baseOffset + 2).clamp(0, nextText.length)
          : nextText.length;
      final int nextExtent = sel.isValid
          ? (sel.extentOffset + 2).clamp(0, nextText.length)
          : nextText.length;

      super.value = TextEditingValue(
        text: nextText,
        selection: TextSelection(baseOffset: nextBase, extentOffset: nextExtent),
      );
    }
  }

  /// Inserts a clean clickable-looking hyperlink label without exposing raw `[label](url)` syntax.
  void insertLink({required String label, required String url}) {
    final String cleanLabel = label.trim();
    String cleanUrl = url.trim();
    if (cleanLabel.isEmpty || cleanUrl.isEmpty) return;

    if (!RegExp(r'^(https?|mailto|tel):', caseSensitive: false)
        .hasMatch(cleanUrl)) {
      cleanUrl = 'https://$cleanUrl';
    }

    _ensureLengths(text.length);
    final sel = selection;
    final int start = sel.isValid
        ? math.min(sel.start, sel.end).clamp(0, text.length)
        : text.length;
    final int end = sel.isValid
        ? math.max(sel.start, sel.end).clamp(0, text.length)
        : text.length;

    final String nextText = text.replaceRange(start, end, cleanLabel);
    _styles.replaceRange(start, end, List<int>.filled(cleanLabel.length, 0));
    _links.replaceRange(
      start,
      end,
      List<String?>.filled(cleanLabel.length, cleanUrl),
    );
    _ensureLengths(nextText.length);

    _activeStyle = 0;
    _hasManualStyleOverride = false;
    super.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: start + cleanLabel.length),
    );
  }

  /// Serializes the clean WYSIWYG document into valid Markdown for the backend.
  String toMarkdown() {
    if (text.isEmpty) return '';
    _ensureLengths(text.length);

    final StringBuffer out = StringBuffer();
    final List<String> lines = text.split('\n');
    int offset = 0;

    for (int lineIdx = 0; lineIdx < lines.length; lineIdx++) {
      if (lineIdx > 0) out.write('\n');
      final String line = lines[lineIdx];
      int contentStart = offset;
      final int lineEnd = offset + line.length;

      if (line.startsWith('• ')) {
        out.write('- ');
        contentStart += 2;
      }

      int runStart = contentStart;
      while (runStart < lineEnd) {
        final int runStyle = _styles[runStart];
        final String? runLink = _links[runStart];
        int runEnd = runStart + 1;
        while (runEnd < lineEnd &&
            _styles[runEnd] == runStyle &&
            _links[runEnd] == runLink) {
          runEnd++;
        }

        final String segment = text.substring(runStart, runEnd);
        out.write(_wrapMarkdownSegment(segment, runStyle, runLink));
        runStart = runEnd;
      }

      offset = lineEnd + 1; // +1 for '\n'
    }

    return out.toString();
  }

  String _wrapMarkdownSegment(String segment, int styleBits, String? linkUrl) {
    if (styleBits == 0 && linkUrl == null) return segment;

    final String trimmedLeft = segment.trimLeft();
    if (trimmedLeft.isEmpty) return segment;

    final int leadingLen = segment.length - trimmedLeft.length;
    final String core = trimmedLeft.trimRight();
    final int trailingLen = trimmedLeft.length - core.length;

    final String leadingWs = segment.substring(0, leadingLen);
    final String trailingWs =
        trailingLen > 0 ? segment.substring(segment.length - trailingLen) : '';

    String formatted = linkUrl != null ? '[$core]($linkUrl)' : core;

    if ((styleBits & strikeBit) != 0) {
      formatted = '~~$formatted~~';
    }
    final bool hasBold = (styleBits & boldBit) != 0;
    final bool hasItalic = (styleBits & italicBit) != 0;
    if (hasBold && hasItalic) {
      formatted = '***$formatted***';
    } else if (hasBold) {
      formatted = '**$formatted**';
    } else if (hasItalic) {
      formatted = '*$formatted*';
    }

    return '$leadingWs$formatted$trailingWs';
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final String src = text;
    if (src.isEmpty) {
      return TextSpan(style: style, text: '');
    }

    _ensureLengths(src.length);

    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color boldColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final Color accentColor =
        isDark ? const Color(0xFF34D399) : const Color(0xFF047857);
    final Color hashtagColor =
        isDark ? const Color(0xFF6EE7B7) : const Color(0xFF0F766E);
    final Color strikeColor = isDark ? Colors.grey[400]! : Colors.grey[600]!;

    // Precompute decorative ranges for live #Hashtags and bare URLs
    final List<bool> isHashtagChar = List<bool>.filled(src.length, false);
    final List<bool> isBareUrlChar = List<bool>.filled(src.length, false);

    for (final m in _hashtagRegex.allMatches(src)) {
      for (int i = m.start; i < m.end; i++) {
        isHashtagChar[i] = true;
      }
    }
    for (final m in _bareUrlRegex.allMatches(src)) {
      for (int i = m.start; i < m.end; i++) {
        isBareUrlChar[i] = true;
      }
    }

    final bool hasComposing = withComposing &&
        value.isComposingRangeValid &&
        !value.composing.isCollapsed;
    final int compStart = hasComposing ? value.composing.start : -1;
    final int compEnd = hasComposing ? value.composing.end : -1;

    // Encode visual key per character so adjacent identical chars merge into one TextSpan
    int visualKeyAt(int i) {
      final bool isBullet = src[i] == '•' && (i == 0 || src[i - 1] == '\n');
      final bool isLink = _links[i] != null || isBareUrlChar[i];
      final bool isHash = !isLink && isHashtagChar[i];
      final bool isComp = i >= compStart && i < compEnd;
      return _styles[i] |
          (isBullet ? (1 << 4) : 0) |
          (isLink ? (1 << 5) : 0) |
          (isHash ? (1 << 6) : 0) |
          (isComp ? (1 << 7) : 0);
    }

    final List<TextSpan> children = [];
    int runStart = 0;

    while (runStart < src.length) {
      final int key = visualKeyAt(runStart);
      int runEnd = runStart + 1;
      while (runEnd < src.length && visualKeyAt(runEnd) == key) {
        runEnd++;
      }

      final bool isBold = (key & boldBit) != 0;
      final bool isItalic = (key & italicBit) != 0;
      final bool isStrike = (key & strikeBit) != 0;
      final bool isBullet = (key & (1 << 4)) != 0;
      final bool isLink = (key & (1 << 5)) != 0;
      final bool isHash = (key & (1 << 6)) != 0;
      final bool isComp = (key & (1 << 7)) != 0;

      final List<TextDecoration> decorations = [];
      if (isStrike) decorations.add(TextDecoration.lineThrough);
      if (isLink || isComp) decorations.add(TextDecoration.underline);

      TextStyle? runStyle = style;
      if (key != 0) {
        runStyle = (style ?? const TextStyle()).copyWith(
          fontWeight: isBullet
              ? FontWeight.w900
              : (isBold
                  ? FontWeight.w800
                  : ((isLink || isHash) ? FontWeight.w700 : null)),
          fontStyle: isItalic ? FontStyle.italic : null,
          color: isBullet || isLink
              ? accentColor
              : (isHash
                  ? hashtagColor
                  : (isStrike ? strikeColor : (isBold ? boldColor : null))),
          decoration: decorations.isEmpty
              ? null
              : TextDecoration.combine(decorations),
          decorationColor: isLink ? accentColor.withValues(alpha: 0.6) : null,
        );
      }

      children.add(
        TextSpan(
          text: src.substring(runStart, runEnd),
          style: runStyle,
        ),
      );
      runStart = runEnd;
    }

    return TextSpan(style: style, children: children);
  }
}