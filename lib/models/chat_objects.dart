import 'dart:typed_data'; 

enum MessageStatus { sending, sent, delivered, read, error }

class ChatMessage {
  final String id;
  final String senderId;
  final String? senderName; 
  final String? senderProfilePic; 
  String text; 
  final DateTime createdAt;
  
  final String type; 
  final String? fileUrl;
  final String? fileName;
  
  final Uint8List? localBytes; 
  
  final String? replyToId;
  final String? replyToText;
  final String? replyToSenderName;
  final String? replyToType;
  
  bool isDeleted;
  bool isEdited;
  bool isRead; 
  MessageStatus status; 

  List<dynamic> reactions;

  ChatMessage({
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

  // ✅ ADDED: Immutable copy generator to solve Riverpod state breaches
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
        rId = json['replyTo']['_id'];
        rText = json['replyTo']['text'];
        rType = json['replyTo']['type'];
        if (json['replyTo']['sender'] is Map) {
           rSender = json['replyTo']['sender']['fullName'];
        }
      } else {
        rId = json['replyTo'].toString();
      }
    }

    return ChatMessage(
      id: json['_id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
      senderId: (json['sender'] is Map) ? json['sender']['_id'] : json['sender'] ?? '',
      senderName: (json['sender'] is Map) ? json['sender']['fullName'] : null,
      senderProfilePic: (json['sender'] is Map) ? json['sender']['profilePicture'] : null, 
      text: json['text'] ?? '',
      createdAt: DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now(),
      type: json['type'] ?? 'text',
      fileUrl: json['fileUrl'],
      fileName: json['fileName'],
      replyToId: rId,
      replyToText: rText,
      replyToSenderName: rSender,
      replyToType: rType,
      isDeleted: json['isDeleted'] ?? false,
      isEdited: json['isEdited'] ?? false,
      isRead: json['isRead'] ?? false,
      status: _parseStatus(json['status'], json['isRead']), 
      reactions: json['reactions'] != null ? List<dynamic>.from(json['reactions']) : [],
    );
  }

  static MessageStatus _parseStatus(String? status, bool? isRead) {
    if (isRead == true || status == 'read') return MessageStatus.read;
    switch (status) {
      case 'delivered': return MessageStatus.delivered;
      case 'sent': return MessageStatus.sent;
      case 'read': return MessageStatus.read;
      default: return MessageStatus.sent;
    }
  }

  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'sender': senderId, 
      'senderName': senderName, 
      'text': text,
      'createdAt': createdAt.toIso8601String(),
      'type': type,
      'fileUrl': fileUrl,
      'fileName': fileName,
      'replyTo': replyToId != null ? {
        '_id': replyToId,
        'text': replyToText,
        'type': replyToType,
        'sender': {'fullName': replyToSenderName}
      } : null,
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
  });

  factory ChatConversation.fromJson(Map<String, dynamic> json, String myUserId) {
    final bool isGroupChat = json['isGroup'] ?? false;
    
    String displayName;
    String? displayImage;
    String? targetId;
    String? grpId;

    if (isGroupChat) {
      displayName = json['groupName'] ?? 'Unknown Group';
      displayImage = json['groupIcon']; 
      grpId = (json['groupId'] is Map) ? json['groupId']['_id'] : json['groupId'];
      targetId = grpId; 
    } else {
      final participants = (json['participants'] as List?) ?? [];
      var otherUser = participants.firstWhere(
        (user) => user != null && user['_id'].toString() != myUserId, 
        orElse: () => null,
      );

      if (otherUser == null && participants.isNotEmpty) {
        otherUser = participants[0];
      }

      displayName = otherUser?['fullName'] ?? 'Alumni Member';
      displayImage = otherUser?['profilePicture'];
      targetId = otherUser?['_id'];
    }

    return ChatConversation(
      id: json['_id'] ?? '',
      otherUserName: displayName,
      otherUserImage: displayImage,
      otherUserId: targetId,
      lastMessage: json['lastMessage'] ?? (isGroupChat ? 'Group created' : 'Start a conversation'),
      lastMessageTime: DateTime.tryParse(json['lastMessageAt']?.toString() ?? '') ?? DateTime.now(),
      isGroup: isGroupChat,
      groupId: grpId,
      isOnline: false, 
      lastSeen: null,
    );
  }
}