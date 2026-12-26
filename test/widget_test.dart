// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';
import 'package:ascon_mobile/router.dart';
import 'package:ascon_mobile/utils/presence_formatter.dart';
import 'package:ascon_mobile/models/chat_objects.dart';

void main() {
  group('isUpdateRequired', () {
    test('detects older major, minor, and patch versions', () {
      expect(isUpdateRequired('2.0.9', '2.1.0'), isTrue);
      expect(isUpdateRequired('1.9.9', '2.0.0'), isTrue);
      expect(isUpdateRequired('2.1.0+7', '2.1.1'), isTrue);
    });

    test('passes equal or newer versions including build suffixes', () {
      expect(isUpdateRequired('2.1.0+7', '2.1.0'), isFalse);
      expect(isUpdateRequired('2.2.0', '2.1.0'), isFalse);
    });
  });

  group('PresenceFormatter', () {
    test('returns expected status strings', () {
      expect(PresenceFormatter.getStatusText(isOnline: true), 'Online');
      expect(
        PresenceFormatter.getStatusText(isOnline: false, isTyping: true),
        'Typing...',
      );
      expect(
        PresenceFormatter.getStatusText(isOnline: false, lastSeen: null),
        'Offline',
      );
      expect(
        PresenceFormatter.getStatusText(
          isOnline: false,
          isGroup: true,
          groupParticipants: 'Ada, Bola',
        ),
        'Ada, Bola',
      );
    });
  });

  group('ChatMessage serialization', () {
    test('preserves senderName, senderProfilePic, and status on round-trip', () {
      final original = ChatMessage(
        id: '65f1a2b3c4d5e6f7a8b9c0d1',
        senderId: 'user123',
        senderName: 'Semako Samuel',
        senderProfilePic: 'https://example.com/pic.jpg',
        text: 'Hello ASCON!',
        createdAt: DateTime.utc(2026, 12, 21, 5, 0),
        type: 'text',
        status: MessageStatus.delivered,
      );

      final roundTripped = ChatMessage.fromJson(original.toJson());
      expect(roundTripped.id, original.id);
      expect(roundTripped.senderId, original.senderId);
      expect(roundTripped.senderName, 'Semako Samuel');
      expect(roundTripped.senderProfilePic, 'https://example.com/pic.jpg');
      expect(roundTripped.text, 'Hello ASCON!');
      expect(roundTripped.status, MessageStatus.delivered);
    });
  });

  group('ChatConversation parsing', () {
    test('labels deleted peer instead of falling back to self', () {
      final conv = ChatConversation.fromJson({
        '_id': 'conv_1',
        'isGroup': false,
        'participants': [
          {'_id': 'me_123', 'fullName': 'Semako Samuel', 'isOnline': true},
        ],
        'lastMessage': 'Hello',
        'lastMessageAt': '2026-12-21T05:00:00.000Z',
      }, 'me_123');

      expect(conv.otherUserName, 'Deleted User');
      expect(conv.otherUserId, isNull);
      expect(conv.isOnline, isFalse);
    });

    test('resolves peer details for active 1-on-1 DM', () {
      final conv = ChatConversation.fromJson({
        '_id': 'conv_2',
        'isGroup': false,
        'participants': [
          {'_id': 'me_123', 'fullName': 'Semako Samuel', 'isOnline': true},
          {'_id': 'peer_456', 'fullName': 'Ada Okafor', 'isOnline': true},
        ],
        'lastMessage': 'See you at ASCON',
        'lastMessageAt': '2026-12-21T05:00:00.000Z',
      }, 'me_123');

      expect(conv.otherUserName, 'Ada Okafor');
      expect(conv.otherUserId, 'peer_456');
      expect(conv.isOnline, isTrue);
    });
  });
}
