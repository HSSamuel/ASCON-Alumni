import 'dart:math';

final Random _secureRandom = Random.secure();

String _randomHex(int length) {
  final buffer = StringBuffer();
  for (int i = 0; i < length; i++) {
    buffer.write(_secureRandom.nextInt(16).toRadixString(16));
  }
  return buffer.toString();
}

/// Generates a collision-safe Agora channel name matching backend CHANNEL_REGEX
/// (`^call_[a-zA-Z0-9_-]{4,58}$`) and GROUP_CHANNEL_REGEX
/// (`^call_grp_([0-9a-fA-F]{24})_[a-zA-Z0-9_-]{1,25}$`).
String generateCallChannelName({String? groupId}) {
  final String tsBase36 = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
  if (groupId != null && groupId.trim().isNotEmpty) {
    final String cleanGroupId = groupId.trim();
    return 'call_grp_${cleanGroupId}_${tsBase36}_${_randomHex(6)}';
  }
  return 'call_${tsBase36}_${_randomHex(8)}';
}

/// Deterministic RFC-4122 v4 UUID for a channel seed (required by iOS CallKit).
String callKitUuidFromChannel(String seed) {
  int h1 = 0x811c9dc5;
  int h2 = 0x9e3779b9;
  for (final unit in seed.codeUnits) {
    h1 = ((h1 ^ unit) * 0x01000193) & 0xffffffff;
    h2 = ((h2 ^ (unit * 31)) * 0x85ebca6b) & 0xffffffff;
  }
  final int h3 = ((h1 * 0x27d4eb2d) ^ (h2 >> 13)) & 0xffffffff;
  final int h4 = ((h2 * 0x165667b1) ^ (h1 >> 15)) & 0xffffffff;
  final String hex = h1.toRadixString(16).padLeft(8, '0') +
      h2.toRadixString(16).padLeft(8, '0') +
      h3.toRadixString(16).padLeft(8, '0') +
      h4.toRadixString(16).padLeft(8, '0');
  final String variant =
      ((int.parse(hex.substring(16, 18), radix: 16) & 0x3f) | 0x80)
          .toRadixString(16)
          .padLeft(2, '0');
  return '${hex.substring(0, 8)}-'
      '${hex.substring(8, 12)}-'
      '4${hex.substring(13, 16)}-'
      '$variant${hex.substring(18, 20)}-'
      '${hex.substring(20, 32)}';
}