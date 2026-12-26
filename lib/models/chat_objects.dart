import 'dart:typed_data'; 

enum MessageStatus { sending, sent, delivered, read, error }

class ChatMessage {
  final String id;
  final String senderId;
  final String? senderName;
  final String? senderProfilePic;
  final String text;
  final DateTime createdAt;

  final String type;
  final String? fileUrl;
  final String? fileName;

  final Uint8List? localBytes;

  final String? replyToId;
  final String? replyToText;
  final String? replyToSenderName;
  final String? replyToType;

  final bool isDeleted;
  final bool isEdited;
  final bool isRead;
  final MessageStatus status;

  final List<dynamic> reactions;

  const ChatMessage({
    required this.id,
    required this.senderId,
    this.senderName,
    this.senderProfilePic,
    required this.text,
    required this.createdAt,
    this.type = 'text',
    this.fileUrl,
    this.fileName,
    this.localBytes,
    this.replyToId,
    this.replyToText,
    this.replyToSenderName,
    this.replyToType,
    this.isDeleted = false,
    this.isEdited = false,
    this.isRead = false,
    this.status = MessageStatus.sent,
    this.reactions = const [],
  });

  ChatMessage copyWith({
    String? id,
    String? senderId,
    String? senderName,
    String? senderProfilePic,
    String? text,
    DateTime? createdAt,
    String? type,
    String? fileUrl,
    String? fileName,
    Uint8List? localBytes,
    String? replyToId,
    String? replyToText,
    String? replyToSenderName,
    String? replyToType,
    bool? isDeleted,
    bool? isEdited,
    bool? isRead,
    MessageStatus? status,
    List<dynamic>? reactions,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      senderId: senderId ?? this.senderId,
      senderName: senderName ?? this.senderName,
      senderProfilePic: senderProfilePic ?? this.senderProfilePic,
      text: text ?? this.text,
      createdAt: createdAt ?? this.createdAt,
      type: type ?? this.type,
      fileUrl: fileUrl ?? this.fileUrl,
      fileName: fileName ?? this.fileName,
      localBytes: localBytes ?? this.localBytes,
      replyToId: replyToId ?? this.replyToId,
      replyToText: replyToText ?? this.replyToText,
      replyToSenderName: replyToSenderName ?? this.replyToSenderName,
      replyToType: replyToType ?? this.replyToType,
      isDeleted: isDeleted ?? this.isDeleted,
      isEdited: isEdited ?? this.isEdited,
      isRead: isRead ?? this.isRead,
      status: status ?? this.status,
      reactions: reactions ?? this.reactions,
    );
  }

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    String? rId;
    String? rText;
    String? rSender;
    String? rType;

    if (json['replyTo'] != null) {
      if (json['replyTo'] is Map) {
        rId = json['replyTo']['_id']?.toString();
        rText = json['replyTo']['text']?.toString();
        rType = json['replyTo']['type']?.toString();
        if (json['replyTo']['sender'] is Map) {
          rSender = json['replyTo']['sender']['fullName']?.toString();
        }
      } else {
        rId = json['replyTo'].toString();
      }
    }

    final dynamic rawSender = json['sender'];
    final String parsedSenderId = (rawSender is Map
            ? rawSender['_id']
            : rawSender)
        ?.toString() ??
        '';
    final String? parsedSenderName = (rawSender is Map
            ? rawSender['fullName']
            : json['senderName'])
        ?.toString();
    final String? parsedSenderPic = (rawSender is Map
            ? rawSender['profilePicture']
            : json['senderProfilePic'])
        ?.toString();

    return ChatMessage(
      id: (json['_id'] ?? DateTime.now().millisecondsSinceEpoch).toString(),
      senderId: parsedSenderId,
      senderName: parsedSenderName,
      senderProfilePic: parsedSenderPic,
      text: json['text']?.toString() ?? '',
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
              DateTime.now(),
      type: json['type']?.toString() ?? 'text',
      fileUrl: json['fileUrl']?.toString(),
      fileName: json['fileName']?.toString(),
      replyToId: rId,
      replyToText: rText,
      replyToSenderName: rSender,
      replyToType: rType,
      isDeleted: json['isDeleted'] == true,
      isEdited: json['isEdited'] == true,
      isRead: json['isRead'] == true,
      status: _parseStatus(json['status']?.toString(), json['isRead'] == true),
      reactions: json['reactions'] is List
          ? List<dynamic>.from(json['reactions'])
          : const [],
    );
  }

  static MessageStatus _parseStatus(String? status, bool? isRead) {
    if (isRead == true || status == 'read') return MessageStatus.read;
    switch (status) {
      case 'delivered':
        return MessageStatus.delivered;
      case 'sent':
        return MessageStatus.sent;
      case 'read':
        return MessageStatus.read;
      case 'sending':
        return MessageStatus.sending;
      case 'error':
        return MessageStatus.error;
      default:
        return MessageStatus.sent;
    }
  }

  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'sender': {
        '_id': senderId,
        'fullName': senderName,
        'profilePicture': senderProfilePic,
      },
      'text': text,
      'createdAt': createdAt.toIso8601String(),
      'type': type,
      'fileUrl': fileUrl,
      'fileName': fileName,
      'replyTo': replyToId != null
          ? {
              '_id': replyToId,
              'text': replyToText,
              'type': replyToType,
              'sender': {'fullName': replyToSenderName},
            }
          : null,
      'isDeleted': isDeleted,
      'isEdited': isEdited,
      'isRead': isRead,
      'status': status.name,
      'reactions': reactions,
    };
  }
}

class ChatConversation {
  final String id;
  final String otherUserName;
  final String? otherUserImage;
  final String? otherUserId;
  final String lastMessage;
  final DateTime lastMessageTime;
  
  final bool isGroup;
  final String? groupId; 

  bool isOnline;
  String? lastSeen;
  final int unreadCount;
  final String lastMessageStatus;

  ChatConversation({
    required this.id,
    required this.otherUserName,
    this.otherUserImage,
    this.otherUserId,
    required this.lastMessage,
    required this.lastMessageTime,
    this.isGroup = false,
    this.groupId,
    this.isOnline = false,
    this.lastSeen,
    this.unreadCount = 0,
    this.lastMessageStatus = 'sent',
  });

  factory ChatConversation.fromJson(Map<String, dynamic> json, String myUserId) {
    final bool isGroupChat = json['isGroup'] == true;

    String displayName;
    String? displayImage;
    String? targetId;
    String? grpId;
    bool peerOnline = false;
    String? peerLastSeen;

    if (isGroupChat) {
      displayName = json['groupName']?.toString() ?? 'Unknown Group';
      displayImage = json['groupIcon']?.toString();
      grpId = (json['groupId'] is Map
              ? json['groupId']['_id']
              : json['groupId'])
          ?.toString();
      targetId = grpId;
    } else {
      final participants = (json['participants'] as List?) ?? [];
      Map? otherUser;
      for (final user in participants) {
        if (user is Map && user['_id']?.toString() != myUserId) {
          otherUser = user;
          break;
        }
      }

      if (otherUser != null) {
        displayName = otherUser['fullName']?.toString() ?? 'Alumni Member';
        displayImage = otherUser['profilePicture']?.toString();
        targetId = otherUser['_id']?.toString();
        peerOnline = otherUser['isOnline'] == true;
        peerLastSeen = otherUser['lastSeen']?.toString();
      } else {
        displayName = 'Deleted User';
      }
    }

    return ChatConversation(
      id: json['_id']?.toString() ?? '',
      otherUserName: displayName,
      otherUserImage: displayImage,
      otherUserId: targetId,
      lastMessage: json['lastMessage']?.toString() ??
          (isGroupChat ? 'Group created' : 'Start a conversation'),
      lastMessageTime:
          DateTime.tryParse(json['lastMessageAt']?.toString() ?? '') ??
              DateTime.now(),
      isGroup: isGroupChat,
      groupId: grpId,
      isOnline: peerOnline,
      lastSeen: peerLastSeen,
      unreadCount: (json['unreadCount'] is num)
          ? (json['unreadCount'] as num).toInt()
          : 0,
      lastMessageStatus: json['lastMessageStatus']?.toString() ?? 'sent',
    );
  }
}