import 'package:flutter/foundation.dart'; 
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ascon_mobile/config/theme.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'dart:async';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart'; 

import 'package:record/record.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:open_file/open_file.dart'; 
import 'package:vibration/vibration.dart';
import 'package:url_launcher/url_launcher.dart'; 

import '../viewmodels/chat_detail_view_model.dart'; 
import '../viewmodels/profile_view_model.dart';
import '../viewmodels/badge_view_model.dart'; 
import '../models/chat_objects.dart';
import '../utils/call_utils.dart';
import '../utils/presence_formatter.dart';
import 'package:go_router/go_router.dart';
import 'group_info_screen.dart';
import 'alumni_detail_screen.dart';

import '../widgets/chat/message_bubble.dart';
import '../widgets/chat/chat_input_area.dart'; 
import '../widgets/robust_avatar.dart'; 

import '../services/socket_service.dart';
import '../services/data_service.dart';

class ChatScreen extends ConsumerStatefulWidget {
  final String? conversationId;
  final String receiverId;
  final String receiverName;
  final String? receiverProfilePic;
  final bool isOnline;
  final String? lastSeen;
  final bool isGroup; 
  final String? groupId; 

  const ChatScreen({
    super.key,
    this.conversationId,
    required this.receiverId,
    required this.receiverName,
    this.receiverProfilePic,
    this.isOnline = false,
    this.lastSeen,
    this.isGroup = false, 
    this.groupId,
  });

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

// ✅ FIX: Added WidgetsBindingObserver to detect app lifecycle changes directly in the chat
class _ChatScreenState extends ConsumerState<ChatScreen> with WidgetsBindingObserver {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ImagePicker _picker = ImagePicker();
  final FocusNode _focusNode = FocusNode(); 
  final DataService _dataService = DataService(); 

  late AudioRecorder _audioRecorder;
  bool _isRecording = false;
  int _recordDuration = 0;
  Timer? _recordTimer;
  Timer? _typingDebounce;
  bool _isTypingEmit = false;

  final AudioPlayer _audioPlayer = AudioPlayer();
  String? _playingMessageId;
  String? _pausedMessageId;
  Duration _currentPosition = Duration.zero;
  Duration _totalDuration = Duration.zero;
  late final BadgeViewModel _badgeNotifier;
  String? _activeConvIdForDispose;
  StreamSubscription? _playerStateSub;
  StreamSubscription? _playerPositionSub;
  StreamSubscription? _playerDurationSub;

  bool _isSelectionMode = false;
  final Set<String> _selectedMessageIds = {};
  ChatMessage? _replyingTo;
  ChatMessage? _editingMessage;

  String? _downloadingFileId;

  late bool _realtimeIsOnline;
  String? _realtimeLastSeen;
  String _groupParticipants = "Tap for info"; 
  String _displayReceiverName = "";
  List<String> _groupMemberIds = []; 

  StreamSubscription? _statusSubscription;

  AutoDisposeStateNotifierProvider<ChatDetailNotifier, ChatDetailState> get _provider => chatDetailProvider(
    ChatProviderArgs(
      receiverId: widget.receiverId,
      isGroup: widget.isGroup,
      groupId: widget.groupId,
      conversationId: widget.conversationId,
    )
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this); // ✅ Bind lifecycle observer
    _badgeNotifier = ref.read(badgeProvider.notifier);
    _activeConvIdForDispose = widget.conversationId;
    if (widget.conversationId != null) {
      _badgeNotifier.setActiveConversation(widget.conversationId);
    }

    _audioRecorder = AudioRecorder();
    
    _displayReceiverName = (widget.receiverName == "?" || widget.receiverName.isEmpty) 
        ? (widget.isGroup ? "Group Chat" : "Alumni Member") 
        : widget.receiverName;
        
    _realtimeIsOnline = widget.isOnline;
    _realtimeLastSeen = widget.lastSeen;

    _setupAudioPlayerListeners();
    _setupScrollListener();
    _setupLivePresence(); 
    
    if (widget.isGroup) {
      _fetchGroupParticipants(); 
    }
    
    _syncAndOptimizeChat();
  }

  // ✅ FIX: Force a presence check if the user resumes the app straight into this chat
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _requestPresence();
    }
  }

  void _syncAndOptimizeChat() {
    // ChatDetailNotifier._init() already loads messages and marks unread items read.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        ref.read(badgeProvider.notifier).clearMessageBadge();
      } catch (_) {}
    });
  }

  void _requestPresence() {
    if (widget.isGroup || !mounted) return;
    try {
      SocketService().checkUserStatus(widget.receiverId);
    } catch (e) {
      debugPrint("Presence request error: $e");
    }
  }

  void _handleDirectPresenceUpdate(dynamic data) {
    if (!mounted || data == null) return;
    if (data['userId'] == widget.receiverId) {
      setState(() {
        _realtimeIsOnline = data['isOnline'] == true;
        if (data['lastSeen'] != null) {
          _realtimeLastSeen = data['lastSeen'].toString();
        }
      });
    }
  }

  void _setupLivePresence() {
    if (widget.isGroup) return;
    _requestPresence();
    _statusSubscription =
        SocketService().userStatusStream.listen(_handleDirectPresenceUpdate);
  }

  Future<void> _fetchGroupParticipants() async {
    if (widget.groupId == null) return;

    try {
      final groupData = await _dataService.fetchGroupDetails(widget.groupId!);
      if (groupData != null && mounted) {
        if (_displayReceiverName == "Group Chat" || _displayReceiverName == "?") {
           setState(() => _displayReceiverName = groupData['name'] ?? "Group Chat");
        }

        final members = groupData['members'] as List<dynamic>? ?? [];
        if (members.isNotEmpty) {
          _groupMemberIds = members.map((m) {
            if (m is Map) return (m['_id'] ?? m['userId']).toString();
            return m.toString();
          }).toList();

          final List<String> names = members.take(4).map<String>((m) {
             if (m is Map) return m['fullName']?.split(" ")[0] ?? "Member";
             return "Member";
          }).toList();
          
          setState(() {
            _groupParticipants = "${names.join(", ")}${members.length > 4 ? "..." : ""}";
          });
        }
      }
    } catch (e) {
      debugPrint("Error fetching group participants: $e");
    }
  }

  void _setupScrollListener() {
    _scrollController.addListener(() {
      final activeConvId = ref.read(_provider).conversationId;
      if (_scrollController.hasClients &&
          _scrollController.position.pixels >=
              _scrollController.position.maxScrollExtent - 100 &&
          activeConvId != null) {
        ref.read(_provider.notifier).loadMoreMessages();
      }
    });
  }

  void _setupAudioPlayerListeners() {
    _playerStateSub = _audioPlayer.onPlayerStateChanged.listen((state) {
      if (mounted && state == PlayerState.completed) {
        setState(() {
          _playingMessageId = null;
          _pausedMessageId = null;
          _currentPosition = Duration.zero;
        });
      }
    });
    _playerPositionSub = _audioPlayer.onPositionChanged.listen((p) {
      if (mounted) setState(() => _currentPosition = p);
    });
    _playerDurationSub = _audioPlayer.onDurationChanged.listen((d) {
      if (mounted) setState(() => _totalDuration = d);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _badgeNotifier.setActiveConversation(null);
    if (_isTypingEmit && _activeConvIdForDispose != null) {
      _isTypingEmit = false;
      SocketService().socket?.emit('stop_typing', {
        'receiverId': widget.receiverId,
        'conversationId': _activeConvIdForDispose,
        'groupId': widget.isGroup ? widget.groupId : null,
      });
    }
    if (_isRecording) {
      _isRecording = false;
      _audioRecorder.stop().then((path) {
        if (!kIsWeb && path != null && path.isNotEmpty) {
          File(path).delete().catchError((_) => File(path));
        }
      }).catchError((_) {});
    }

    _statusSubscription?.cancel();
    _playerStateSub?.cancel();
    _playerPositionSub?.cancel();
    _playerDurationSub?.cancel();

    _textController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    _typingDebounce?.cancel();
    _recordTimer?.cancel();
    _audioRecorder.dispose();
    _audioPlayer.dispose();

    super.dispose();
  }

  void _openDetails() {
    if (widget.isGroup && widget.groupId != null) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => GroupInfoScreen(groupId: widget.groupId!, groupName: _displayReceiverName)));
    } else {
      final Map<String, dynamic> alumniData = {
        'userId': widget.receiverId,
        '_id': widget.receiverId,
        'fullName': _displayReceiverName,
        'profilePicture': widget.receiverProfilePic,
        'isOnline': _realtimeIsOnline, 
        'lastSeen': _realtimeLastSeen,
      };
      Navigator.push(context, MaterialPageRoute(builder: (_) => AlumniDetailScreen(alumniData: alumniData)));
    }
  }

  void _initiateCall({required bool isVideo}) {
    final String uniqueChannel = generateCallChannelName(
      groupId: widget.isGroup ? widget.groupId : null,
    );

    final userProfile = ref.read(profileProvider).userProfile;
    final currentUserName = userProfile?['fullName'] ?? "Alumni User";
    final currentUserAvatar = userProfile?['profilePicture'];

    List<String> targets = [];
    if (widget.isGroup) {
      final myUserId = ref.read(_provider).myUserId;
      targets = _groupMemberIds.where((id) => id != myUserId).toList();
      if (targets.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("No other members in group to call.")),
        );
        return;
      }
    }

    // Cap group call invites to prevent signaling fan-out storms in large class groups
    final safeTargets = targets.take(15).toList();

    context.push('/call', extra: {
      'isGroupCall': widget.isGroup,
      'isVideoCall': isVideo,
      'groupId': widget.isGroup ? widget.groupId : null,
      'targetIds': safeTargets,
      'remoteName': _displayReceiverName,
      'remoteId': widget.isGroup ? null : widget.receiverId,
      'channelName': uniqueChannel,
      'remoteAvatar': widget.receiverProfilePic,
      'isIncoming': false,
      'currentUserName': currentUserName,
      'currentUserAvatar': currentUserAvatar,
    });
  }

  Future<void> _sendMessage({String? text, String? filePath, Uint8List? fileBytes, String? fileName, String type = 'text'}) async {
    try {
      if (_isTypingEmit) {
        _isTypingEmit = false;
        _typingDebounce?.cancel();
        if (ref.read(_provider).conversationId != null) {
          ref.read(_provider.notifier).sendStopTyping();
        }
      }

      if (_editingMessage != null && type == 'text') {
        final trimmedEdit = (text ?? "").trim();
        if (trimmedEdit.isEmpty) return;
        final success = await ref
            .read(_provider.notifier)
            .editMessage(_editingMessage!.id, trimmedEdit);
        if (!mounted) return;
        if (success) {
          setState(() {
            _editingMessage = null;
            _textController.clear();
          });
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Failed to edit message. Please try again."),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      final error = await ref.read(_provider.notifier).sendMessage(
        text: text,
        filePath: filePath,
        fileBytes: fileBytes,
        fileName: fileName,
        type: type,
        replyToId: _replyingTo?.id,
        replyingToMessage: _replyingTo,
      );

      if (!mounted) return;

      if (error == null) {
        setState(() {
          _replyingTo = null;
          if (type == 'text') {
            _textController.clear();
          }
        });
        _scrollToBottom();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      debugPrint("Prevented Chat Crash: $e");
    }
  }

  void _handleTyping(String val) {
    if (ref.read(_provider).conversationId == null) return;
    final notifier = ref.read(_provider.notifier);

    if (val.isNotEmpty) {
      if (!_isTypingEmit) {
        notifier.sendTyping();
        _isTypingEmit = true;
      }
      _typingDebounce?.cancel();
      _typingDebounce = Timer(const Duration(seconds: 2), () {
         notifier.sendStopTyping();
         _isTypingEmit = false;
      });
    } else {
      if (_isTypingEmit) {
        notifier.sendStopTyping();
        _isTypingEmit = false;
        _typingDebounce?.cancel();
      }
    }
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      Future.delayed(const Duration(milliseconds: 100), () {
        if (mounted) {
          _scrollController.animateTo(
            0.0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  Future<void> _startRecording() async {
    if (kIsWeb) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Voice recording not supported on Web yet.")));
      return;
    }
    if (await Permission.microphone.request().isGranted) {
      try {
        if (await Vibration.hasVibrator()) Vibration.vibrate(duration: 50);
        final tempDir = await getTemporaryDirectory();
        final path = '${tempDir.path}/audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
        await _audioRecorder.start(const RecordConfig(), path: path);
        if (!mounted) return;
        setState(() {
          _isRecording = true;
          _recordDuration = 0;
        });
        _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
          if (!mounted) {
            timer.cancel();
            return;
          }
          setState(() => _recordDuration++);
        });
      } catch (e) {
        debugPrint("Recording Error: $e");
      }
    }
  }

  Future<void> _stopRecording({bool send = true}) async {
    _recordTimer?.cancel();
    String? path;
    try {
      path = await _audioRecorder.stop();
    } catch (e) {
      debugPrint("Stop recording error: $e");
    }
    if (mounted) setState(() => _isRecording = false);
    if (send && path != null && path.isNotEmpty) {
      _sendMessage(filePath: path, type: 'audio');
    } else if (!send && path != null && path.isNotEmpty) {
      try {
        final f = File(path);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
  }

  void _cancelRecording() {
    _stopRecording(send: false);
  }

  Future<void> _downloadAndOpenWith(
      String messageId, String url, String fileName) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
      return;
    }

    if (kIsWeb) {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      return;
    }

    try {
      final dir = await getTemporaryDirectory();
      final safeFileName = fileName.replaceAll(RegExp(r'[^\w\s\.-]'), '_');
      final savePath = "${dir.path}/${messageId}_$safeFileName";
      final file = File(savePath);

      if (await file.exists()) {
        await OpenFile.open(savePath);
        return;
      }

      if (mounted) setState(() => _downloadingFileId = messageId);
      final response =
          await http.get(uri).timeout(const Duration(seconds: 30));

      if (!mounted) return;

      if (response.statusCode == 200) {
        await file.writeAsBytes(response.bodyBytes);
        await OpenFile.open(savePath);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Download failed (${response.statusCode})."),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text("Failed to download file."),
              backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _downloadingFileId = null);
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    final XFile? image = await _picker.pickImage(source: source, imageQuality: 70);
    if (image != null) {
      if (kIsWeb) {
        final bytes = await image.readAsBytes();
        _sendMessage(fileBytes: bytes, fileName: image.name, type: 'image');
      } else {
        _sendMessage(filePath: image.path, type: 'image');
      }
    }
  }

  static const int _maxChatFileBytes = 15 * 1024 * 1024;
  static final RegExp _allowedChatExt = RegExp(
    r'\.(jpg|jpeg|png|webp|gif|pdf|doc|docx|xls|xlsx|ppt|pptx|txt|csv|zip|m4a|mp3|wav|aac|ogg)$',
    caseSensitive: false,
  );

  Future<void> _pickFile() async {
    FilePickerResult? result =
        await FilePicker.platform.pickFiles(withData: kIsWeb);
    if (result == null || result.files.isEmpty) return;

    final PlatformFile file = result.files.single;
    if (!_allowedChatExt.hasMatch(file.name)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Unsupported file type."),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    if (file.size > _maxChatFileBytes) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("File is too large. Maximum allowed size is 15 MB."),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    if (kIsWeb) {
      if (file.bytes != null) {
        _sendMessage(fileBytes: file.bytes, fileName: file.name, type: 'file');
      }
    } else if (file.path != null) {
      _sendMessage(
          filePath: file.path!, fileName: file.name, type: 'file');
    }
  }

  void _showAttachmentMenu() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = Theme.of(context).cardColor;
    final primaryColor = Theme.of(context).primaryColor;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 18),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _attachOption(
                    sheetCtx,
                    icon: Icons.photo_library_rounded,
                    color: const Color(0xFF10B981),
                    label: "Gallery",
                    textColor: textColor,
                    isDark: isDark,
                    onTap: () => _pickImage(ImageSource.gallery),
                  ),
                  _attachOption(
                    sheetCtx,
                    icon: Icons.camera_alt_rounded,
                    color: primaryColor,
                    label: "Camera",
                    textColor: textColor,
                    isDark: isDark,
                    onTap: () => _pickImage(ImageSource.camera),
                  ),
                  _attachOption(
                    sheetCtx,
                    icon: Icons.description_outlined,
                    color: isDark
                        ? const Color(0xFFCBD5E1)
                        : const Color(0xFF334155),
                    label: "Document",
                    textColor: textColor,
                    isDark: isDark,
                    onTap: _pickFile,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _attachOption(
    BuildContext sheetCtx, {
    required IconData icon,
    required Color color,
    required String label,
    required Color textColor,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          Navigator.pop(sheetCtx);
          onTap();
        },
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: isDark ? 0.18 : 0.12),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: AppFonts.text(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _toggleSelection(String messageId) {
    setState(() {
      if (_selectedMessageIds.contains(messageId)) {
        _selectedMessageIds.remove(messageId);
        if (_selectedMessageIds.isEmpty) _isSelectionMode = false;
      } else {
        _isSelectionMode = true;
        _selectedMessageIds.add(messageId);
      }
    });
  }

  Future<void> _deleteSelectedMessages() async {
    final idsToDelete = _selectedMessageIds.toList();
    final state = ref.read(_provider);
    
    final bool isCurrentUserGroupAdmin =
        widget.isGroup && state.groupAdminIds.contains(state.myUserId);
    final bool canDeleteForEveryone = isCurrentUserGroupAdmin ||
        idsToDelete.every((id) {
          final msg = state.messages.firstWhere(
            (m) => m.id == id,
            orElse: () => ChatMessage(
                id: '', senderId: '', text: '', createdAt: DateTime.now()),
          );
          return msg.senderId == state.myUserId;
        });

    await showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).cardColor,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (canDeleteForEveryone)
                ListTile(
                  leading: const Icon(Icons.delete_forever_rounded,
                      color: Color(0xFFF43F5E)),
                  title: const Text("Delete for everyone"),
                  onTap: () {
                    Navigator.pop(ctx);
                    ref.read(_provider.notifier).deleteMessages(idsToDelete,
                        deleteForEveryone: true);
                    setState(() {
                      _isSelectionMode = false;
                      _selectedMessageIds.clear();
                    });
                  },
                ),
              ListTile(
                leading: Icon(Icons.delete_outline_rounded,
                    color: Theme.of(context).textTheme.bodyLarge?.color),
                title: const Text("Delete for me"),
                onTap: () {
                  Navigator.pop(ctx);
                  ref.read(_provider.notifier).deleteMessages(idsToDelete,
                      deleteForEveryone: false);
                  setState(() {
                    _isSelectionMode = false;
                    _selectedMessageIds.clear();
                  });
                },
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.close_rounded, color: Colors.grey),
                title: const Text("Cancel"),
                onTap: () => Navigator.pop(ctx),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderIconButton({
    required IconData icon,
    required String tooltip,
    required Color iconColor,
    required bool isDark,
    required VoidCallback onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: isDark
            ? Colors.white.withValues(alpha: 0.08)
            : const Color(0xFFF1F5F9),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(icon, color: iconColor, size: 19),
          ),
        ),
      ),
    );
  }

  Widget _buildDateHeader(String dateStr) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : const Color(0xFFE2E8F0),
            ),
          ),
          child: Text(
            dateStr,
            style: AppFonts.text(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.grey[400] : const Color(0xFF64748B),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(_provider);
    final notifier = ref.read(_provider.notifier);

    ref.listen<ChatDetailState>(_provider, (previous, next) {
      if (next.conversationId != null &&
          next.conversationId != _activeConvIdForDispose) {
        _activeConvIdForDispose = next.conversationId;
        _badgeNotifier.setActiveConversation(next.conversationId);
      }

      // Only auto-scroll when a brand-new message arrives at the end (never when loading older history)
      final prevLastId =
          (previous != null && previous.messages.isNotEmpty)
              ? previous.messages.last.id
              : null;
      final nextLastId =
          next.messages.isNotEmpty ? next.messages.last.id : null;
      if (nextLastId != null && nextLastId != prevLastId) {
        final bool isMyMsg = next.messages.last.senderId == next.myUserId;
        final bool isNearBottom =
            !_scrollController.hasClients || _scrollController.offset < 120;
        if (isMyMsg || isNearBottom) {
          _scrollToBottom();
        }
      }

      // Show "Access Revoked" exactly once on false -> true transition
      if (!(previous?.isKicked ?? false) && next.isKicked && mounted) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (c) => AlertDialog(
            title: const Text("Access Revoked"),
            content:
                const Text("You have been removed from this group by an admin."),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(c);
                  if (mounted) Navigator.pop(context);
                },
                child: const Text("OK"),
              ),
            ],
          ),
        );
      }
    });

    final primaryColor = Theme.of(context).primaryColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = Theme.of(context).cardColor;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subTextColor = isDark ? Colors.grey[400]! : const Color(0xFF64748B);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);
    final accentColor = isDark ? const Color(0xFF34D399) : primaryColor;
    final bool isActiveStatus =
        !widget.isGroup && (_realtimeIsOnline || state.isPeerTyping);

    return PopScope(
      canPop: !_isSelectionMode,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_isSelectionMode) {
          setState(() {
            _isSelectionMode = false;
            _selectedMessageIds.clear();
          });
        }
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: _isSelectionMode
            ? AppBar(
                backgroundColor: cardColor,
                foregroundColor: textColor,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                leading: IconButton(
                  icon: Icon(Icons.close_rounded, color: textColor),
                  onPressed: () => setState(() {
                    _isSelectionMode = false;
                    _selectedMessageIds.clear();
                  }),
                ),
                title: Text(
                  "${_selectedMessageIds.length} Selected",
                  style: AppFonts.display(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: textColor,
                  ),
                ),
                actions: [
                  if (_selectedMessageIds.length == 1)
                    Builder(builder: (context) {
                      final selectedId = _selectedMessageIds.first;
                      final msg = state.messages.firstWhere(
                        (m) => m.id == selectedId,
                        orElse: () => ChatMessage(
                            id: '',
                            senderId: '',
                            text: '',
                            createdAt: DateTime.now()),
                      );
                      if (msg.id.isNotEmpty &&
                          !msg.isDeleted &&
                          msg.senderId == state.myUserId &&
                          msg.type == 'text') {
                        return IconButton(
                          icon: Icon(Icons.edit_outlined, color: accentColor),
                          onPressed: () {
                            setState(() {
                              _editingMessage = msg;
                              _replyingTo = null;
                              _textController.text = msg.text;
                              _isSelectionMode = false;
                              _selectedMessageIds.clear();
                            });
                            _focusNode.requestFocus();
                          },
                        );
                      }
                      return const SizedBox.shrink();
                    }),
                  IconButton(
                    icon: const Icon(Icons.delete_outline_rounded,
                        color: Color(0xFFF43F5E)),
                    onPressed: _deleteSelectedMessages,
                  ),
                  const SizedBox(width: 4),
                ],
                bottom: PreferredSize(
                  preferredSize: const Size.fromHeight(1),
                  child: Divider(height: 1, color: borderColor),
                ),
              )
            : AppBar(
                titleSpacing: 0,
                backgroundColor: cardColor,
                foregroundColor: textColor,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                leading: IconButton(
                  icon: Icon(Icons.arrow_back_rounded, color: textColor),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                title: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _openDetails,
                  child: Row(
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          RobustAvatar(
                            imageUrl: widget.receiverProfilePic,
                            name: _displayReceiverName,
                            radius: 19,
                            isDark: isDark,
                          ),
                          if (!widget.isGroup && _realtimeIsOnline)
                            Positioned(
                              right: -1,
                              bottom: -1,
                              child: Container(
                                width: 11,
                                height: 11,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10B981),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: cardColor,
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _displayReceiverName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppFonts.display(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: textColor,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              PresenceFormatter.getStatusText(
                                isOnline: _realtimeIsOnline,
                                lastSeen: _realtimeLastSeen,
                                isTyping: state.isPeerTyping,
                                isGroup: widget.isGroup,
                                groupParticipants: _groupParticipants,
                              ),
                              style: AppFonts.text(
                                fontSize: 11.5,
                                fontWeight: isActiveStatus
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: isActiveStatus
                                    ? const Color(0xFF10B981)
                                    : subTextColor,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  if (!widget.isGroup ||
                      (widget.isGroup && widget.groupId != null)) ...[
                    _buildHeaderIconButton(
                      icon: Icons.videocam_rounded,
                      tooltip:
                          widget.isGroup ? 'Group Video Call' : 'Video Call',
                      iconColor: accentColor,
                      isDark: isDark,
                      onPressed: () => _initiateCall(isVideo: true),
                    ),
                    const SizedBox(width: 8),
                    _buildHeaderIconButton(
                      icon: Icons.call_rounded,
                      tooltip:
                          widget.isGroup ? 'Group Voice Call' : 'Voice Call',
                      iconColor: accentColor,
                      isDark: isDark,
                      onPressed: () => _initiateCall(isVideo: false),
                    ),
                  ],
                  if (widget.isGroup && widget.groupId != null) ...[
                    const SizedBox(width: 8),
                    _buildHeaderIconButton(
                      icon: Icons.info_outline_rounded,
                      tooltip: 'Group Info',
                      iconColor: textColor,
                      isDark: isDark,
                      onPressed: _openDetails,
                    ),
                  ],
                  const SizedBox(width: 14),
                ],
                bottom: PreferredSize(
                  preferredSize: const Size.fromHeight(1),
                  child: Divider(height: 1, color: borderColor),
                ),
              ),
        body: Column(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 920),
                  child: RefreshIndicator(
                    color: primaryColor,
                    onRefresh: () async {
                      if (ref.read(_provider).conversationId != null) {
                        await notifier.refreshMessages();
                      }
                    },
                    child: state.messages.isEmpty
                        ? SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            child: Container(
                              height: MediaQuery.sizeOf(context).height * 0.65,
                              alignment: Alignment.center,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.06)
                                          : const Color(0xFFE2E8F0)
                                              .withValues(alpha: 0.6),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.chat_bubble_outline_rounded,
                                      size: 32,
                                      color: subTextColor,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    "No messages yet",
                                    style: AppFonts.display(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: textColor,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    "Say hello to start the conversation.",
                                    style: AppFonts.body(
                                      fontSize: 13,
                                      color: subTextColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.builder(
                            reverse: true,
                            controller: _scrollController,
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 16),
                            itemCount: state.messages.length,
                            itemBuilder: (context, index) {
                    
                    final actualIndex = state.messages.length - 1 - index;
                    final msg = state.messages[actualIndex];
                    
                    bool showDate = false;
                    bool showAvatarAndName = true;
                    
                    final localMsgDate = msg.createdAt.toLocal();
                    if (actualIndex == 0) {
                      showDate = true;
                    } else {
                      final prevMsg = state.messages[actualIndex - 1];
                      final localPrevDate = prevMsg.createdAt.toLocal();
                      if (localMsgDate.year != localPrevDate.year ||
                          localMsgDate.month != localPrevDate.month ||
                          localMsgDate.day != localPrevDate.day) {
                        showDate = true;
                      }

                      if (prevMsg.senderId == msg.senderId &&
                          localMsgDate.difference(localPrevDate).inMinutes < 2 &&
                          !showDate) {
                        showAvatarAndName = false;
                      }
                    }

                    String dateLabel = "";
                    if (showDate) {
                      final now = DateTime.now();
                      final todayStart = DateTime(now.year, now.month, now.day);
                      final msgDayStart = DateTime(
                          localMsgDate.year, localMsgDate.month, localMsgDate.day);
                      final dayDiff = todayStart.difference(msgDayStart).inDays;
                      if (dayDiff == 0) {
                        dateLabel = "Today";
                      } else if (dayDiff == 1) {
                        dateLabel = "Yesterday";
                      } else {
                        dateLabel = DateFormat("MMM d, y").format(localMsgDate);
                      }
                    }

                    return Column(
                      children: [
                        if (showDate) _buildDateHeader(dateLabel),
                        
                        MessageBubble(
                          msg: msg,
                          myUserId: state.myUserId,
                          isMe: msg.senderId == state.myUserId,
                          isGroup: widget.isGroup,
                          isDark: isDark,
                          primaryColor: primaryColor,
                          isSelectionMode: _isSelectionMode,
                          isSelected: _selectedMessageIds.contains(msg.id),
                          playingMessageId: _playingMessageId,
                          pausedMessageId: _pausedMessageId,
                          currentPosition: _currentPosition,
                          totalDuration: _totalDuration,
                          downloadingFileId: _downloadingFileId,
                          isAdmin: widget.isGroup &&
                              state.groupAdminIds.contains(msg.senderId),
                          isCurrentUserAdmin: widget.isGroup &&
                              state.groupAdminIds.contains(state.myUserId),
                          showSenderName: widget.isGroup &&
                              msg.senderId != state.myUserId &&
                              showAvatarAndName,
                          uploadProgress: state.uploadProgresses[msg.id],
                          
                          onSwipeReply: (id) {
                            setState(() { _replyingTo = msg; _editingMessage = null; });
                            _focusNode.requestFocus();
                          },
                          onToggleSelection: _toggleSelection,
                          onReply: (id, _) {
                            setState(() { _replyingTo = msg; _editingMessage = null; });
                            _focusNode.requestFocus();
                          },
                          onEdit: (id) {
                            setState(() { _editingMessage = msg; _replyingTo = null; _textController.text = msg.text; });
                            _focusNode.requestFocus();
                          },
                          onDelete: (id, deleteForEveryone) { 
                            notifier.deleteMessages([id], deleteForEveryone: deleteForEveryone);
                          }, 
                          onPlayAudio: (url) async {
                            if (url.isEmpty) return;
                            try {
                              if (_pausedMessageId == msg.id) {
                                await _audioPlayer.resume();
                              } else {
                                await _audioPlayer.stop();
                                if (mounted) {
                                  setState(() {
                                    _currentPosition = Duration.zero;
                                    _totalDuration = Duration.zero;
                                  });
                                }
                                if (url.startsWith('http')) {
                                  await _audioPlayer.play(UrlSource(url));
                                } else {
                                  await _audioPlayer
                                      .play(DeviceFileSource(url));
                                }
                              }
                              if (mounted) {
                                setState(() {
                                  _playingMessageId = msg.id;
                                  _pausedMessageId = null;
                                });
                              }
                            } catch (e) {
                              debugPrint("Audio play error: $e");
                            }
                          },
                          onPauseAudio: (id, _) async {
                            await _audioPlayer.pause();
                            if (mounted) {
                              setState(() {
                                _playingMessageId = null;
                                _pausedMessageId = id;
                              });
                            }
                          },
                          onSeekAudio: (pos) => _audioPlayer.seek(pos),
                          onDownloadFile: (url, name) => _downloadAndOpenWith(msg.id, url, name),
                          
                          onReact: (messageId, emoji) {
                            notifier.sendReaction(messageId, emoji);
                          },
                          onRetry: (messageId) async {
                            final err =
                                await notifier.retryFailedMessage(messageId);
                            if (err != null && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(err),
                                  backgroundColor: const Color(0xFFF43F5E),
                                ),
                              );
                            }
                          },
                          onDismissFailed: (messageId) {
                            notifier.dismissFailedMessage(messageId);
                          },
                        ),
                      ],
                    );
                  },
                ),
              ),
                ),
              ),
            ),

            if (state.isPeerTyping)
              Align(
                alignment: Alignment.center,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 920),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 6),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        "Typing...",
                        style: AppFonts.text(
                          color: const Color(0xFF10B981),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: cardColor,
                border: Border(top: BorderSide(color: borderColor)),
              ),
              child: SafeArea(
                top: false,
                child: Align(
                  alignment: Alignment.center,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 920),
                    child: ChatInputArea(
                      controller: _textController,
                      focusNode: _focusNode,
                      isDark: isDark,
                      primaryColor: primaryColor,
                      isRecording: _isRecording,
                      recordDuration: _recordDuration,
                      replyingTo: _replyingTo,
                      editingMessage: _editingMessage,
                      myUserId: state.myUserId,
                      onCancelReply: () => setState(() => _replyingTo = null),
                      onCancelEdit: () => setState(() {
                        _editingMessage = null;
                        _textController.clear();
                      }),
                      onStartRecording: _startRecording,
                      onStopRecording: () => _stopRecording(send: true),
                      onCancelRecording: _cancelRecording,
                      onSendMessage: () =>
                          _sendMessage(text: _textController.text),
                      onAttachmentMenu: _showAttachmentMenu,
                      onTyping: _handleTyping,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}