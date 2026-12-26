import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb, Uint8List;
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

class RobustAvatar extends StatelessWidget {
  static final Map<String, Uint8List> _base64Cache = {};

  final String? imageUrl;
  final double radius;
  final bool? isDark;
  final String? name;

  const RobustAvatar({
    super.key,
    required this.imageUrl,
    this.radius = 28.0,
    this.isDark,
    this.name,
  });

  static Uint8List? _decodeBase64Cached(String input) {
    final existing = _base64Cache[input];
    if (existing != null) return existing;
    try {
      final cleanBase64 = input.contains(',') ? input.split(',').last : input;
      final bytes = base64Decode(cleanBase64);
      if (_base64Cache.length >= 30) {
        _base64Cache.remove(_base64Cache.keys.first);
      }
      _base64Cache[input] = bytes;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool effectiveDark =
        isDark ?? (Theme.of(context).brightness == Brightness.dark);

    if (imageUrl == null || imageUrl!.trim().isEmpty) {
      return _buildPlaceholder(effectiveDark);
    }

    final trimmed = imageUrl!.trim();
    final cleanUrl = trimmed.toLowerCase();

    if (cleanUrl.contains('default-user') ||
        cleanUrl.contains('profile/picture')) {
      return _buildPlaceholder(effectiveDark);
    }

    if (cleanUrl.startsWith('http')) {
      if (kIsWeb) {
        final double diameter = radius * 2;
        return Container(
          width: diameter,
          height: diameter,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: effectiveDark ? Colors.grey[800] : Colors.grey[200],
          ),
          child: ClipOval(
            child: Image.network(
              trimmed,
              width: diameter,
              height: diameter,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _buildPlaceholder(effectiveDark),
            ),
          ),
        );
      }

      final int cachePx = (radius * 4).round().clamp(64, 512);
      return CachedNetworkImage(
        imageUrl: trimmed,
        memCacheWidth: cachePx,
        memCacheHeight: cachePx,
        imageBuilder: (context, imageProvider) => CircleAvatar(
          radius: radius,
          backgroundImage: imageProvider,
          backgroundColor: effectiveDark ? Colors.grey[800] : Colors.grey[200],
        ),
        placeholder: (context, url) => _buildPlaceholder(effectiveDark),
        errorWidget: (context, url, error) => _buildPlaceholder(effectiveDark),
      );
    }

    final bytes = _decodeBase64Cached(trimmed);
    if (bytes == null) return _buildPlaceholder(effectiveDark);

    return CircleAvatar(
      radius: radius,
      backgroundImage: MemoryImage(bytes),
      onBackgroundImageError: (_, __) {},
      backgroundColor: effectiveDark ? Colors.grey[800] : Colors.grey[200],
    );
  }

  String _extractInitials(String? rawName) {
    if (rawName == null) return '';
    final parts = rawName
        .trim()
        .split(RegExp(r'\s+'))
        .map((p) => p.replaceAll(RegExp(r'[^a-zA-Z0-9]'), ''))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  Widget _buildPlaceholder(bool dark) {
    final initials = _extractInitials(name);
    if (initials.isNotEmpty) {
      const palette = [
        Color(0xFF1B5E3A),
        Color(0xFF26734A),
        Color(0xFF0F766E),
        Color(0xFF1D4ED8),
        Color(0xFF9E7B14),
        Color(0xFF374151),
      ];
      final colorIndex =
          (name ?? '').codeUnits.fold<int>(0, (sum, c) => sum + c) %
              palette.length;
      final base = palette[colorIndex];

      return CircleAvatar(
        radius: radius,
        backgroundColor: base.withValues(alpha: dark ? 0.35 : 0.14),
        child: Text(
          initials,
          style: TextStyle(
            color: dark ? Colors.white : base,
            fontWeight: FontWeight.w800,
            fontSize: (radius * 0.68).clamp(10.0, 24.0),
            letterSpacing: 0.3,
          ),
        ),
      );
    }

    return CircleAvatar(
      radius: radius,
      backgroundColor: dark ? Colors.grey[800] : Colors.grey[200],
      child: Icon(
        Icons.person,
        color: dark ? Colors.grey[500] : Colors.grey,
        size: radius * 1.2,
      ),
    );
  }
}