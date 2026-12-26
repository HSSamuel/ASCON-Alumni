// Full file content: lib/screens/call_screen.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; 
import 'package:flutter/foundation.dart'; 
import 'package:ascon_mobile/config/theme.dart';
import 'package:audioplayers/audioplayers.dart'; 
import 'package:agora_rtc_engine/agora_rtc_engine.dart'; 
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/call_service.dart';
import '../services/socket_service.dart';
import '../utils/call_utils.dart';
import 'package:go_router/go_router.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

class CallScreen extends StatefulWidget {
  final bool isGroupCall;          
  final bool isVideoCall;          
  final String? groupId;
  final List<String>? targetIds;   
  final String remoteName;
  final String? remoteId;          
  final String channelName; 
  final String? remoteAvatar; 
  final bool isIncoming; 
  final bool autoAccept;
  final String? currentUserName;   
  final String? currentUserAvatar; 

  const CallScreen({
    super.key, 
    this.isGroupCall = false, 
    this.isVideoCall = false,      
    this.groupId,
    this.targetIds,
    required this.remoteName, 
    this.remoteId,
    required this.channelName,
    this.remoteAvatar,
    this.isIncoming = false, 
    this.autoAccept = false,
    this.currentUserName,     
    this.currentUserAvatar,   
  });

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> with TickerProviderStateMixin {
  static const MethodChannel _callWindowChannel =
      MethodChannel('com.ascon.app/call_window');
  final CallService _callService = CallService();
  final SocketService _socketService = SocketService();
  final AudioPlayer _audioPlayer = AudioPlayer(); 

  void _setAndroidCallWindowFlags(bool enabled) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    _callWindowChannel
        .invokeMethod<void>('setCallWindowFlags', {'enabled': enabled})
        .catchError((_) {});
  }
  
  late String _currentChannel;
  int _myUid = 0;

  final Map<int, String> _participantNames = {};
  final Map<int, String> _participantAvatars = {};

  String _status = "Connecting...";
  bool _isMuted = false;
  bool _isVideoOff = false; 
  String _selectedAudioRoute = 'Earpiece'; 
  bool _isConnected = false;
  bool _hasAccepted = false;
  bool _isDisconnecting = false;
  bool _hasEndedUI = false;
  bool _isMergingCollision = false;
  int _activeGroupUsers = 0;
  bool _isDialing = false;

  StreamSubscription<CallEvent>? _listener;
  StreamSubscription<Map<String, dynamic>>? _socketListener;
  StreamSubscription<Map<String, dynamic>>? _userStatusSub; 
  
  Timer? _callTimer;
  final ValueNotifier<Duration> _callDurationNotifier =
      ValueNotifier<Duration>(Duration.zero);
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _callService.isRinging = true;
    WakelockPlus.enable().catchError((_) {});
    _setAndroidCallWindowFlags(true);
    
    _currentChannel = widget.channelName; 
    
    if (widget.isVideoCall) {
      _selectedAudioRoute = 'Speaker'; 
    } else {
      _selectedAudioRoute = 'Earpiece';
    }

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1, milliseconds: 500),
    )..repeat(reverse: true);

    _listenToEvents();

    if (widget.isIncoming) {
      if (widget.autoAccept) {
        _status = "Connecting...";
        _hasAccepted = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_isDisconnecting) {
            _acceptIncomingCall(fromAutoAccept: true);
          }
        });
      } else {
        _status = widget.isVideoCall ? "Incoming Video Call..." : "Incoming Call...";
        _pulseController.repeat(reverse: true);
        _playRingtone(); 
      }
    } else {
      _status = "Calling...";
      _startOutgoingCall();
      _playDialingSound(); 
      
      if (!widget.isGroupCall && widget.remoteId != null) {
        _socketService.checkUserStatus(widget.remoteId!);
      }
    }
  }

  Future<void> _playRingtone() async {
    try {
      await _audioPlayer.setReleaseMode(ReleaseMode.loop);
      await _audioPlayer.play(AssetSource('sounds/ringtone.mp3'));
    } catch (e) {
      debugPrint("Ringtone playback skipped: $e");
    }
  }

  Future<void> _playDialingSound() async {
    _isDialing = true;
    try {
      await _audioPlayer.setReleaseMode(ReleaseMode.loop);
      if (_isDialing &&
          mounted &&
          (_status == "Calling..." || _status == "Ringing...")) {
        await _audioPlayer.play(AssetSource('sounds/dialing.mp3'));
      }
    } catch (e) {
      debugPrint("Dialing sound playback skipped: $e");
    }
  }

  Future<void> _stopAudio() async {
    _isDialing = false;
    try {
      await _audioPlayer.stop();
    } catch (_) {}
  }

  Future<int> _resolveMyUid() async {
    if (_myUid != 0) return _myUid;
    final String seed = (await AuthService().currentUserId) ??
        '${widget.currentUserName ?? "user"}_${DateTime.now().microsecondsSinceEpoch}';
    // Deterministic 31-bit positive FNV-1a hash (valid Agora uint32 UID > 0)
    int hash = 0x811c9dc5;
    for (final unit in seed.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    _myUid = hash == 0 ? 1 : hash;
    return _myUid;
  }

  Future<bool> _ensureSocketConnected() async {
    if (_socketService.socket != null && _socketService.socket!.connected) {
      return true;
    }
    await _socketService.initSocket();
    int waited = 0;
    while ((_socketService.socket == null ||
            !_socketService.socket!.connected) &&
        waited < 3000) {
      await Future.delayed(const Duration(milliseconds: 150));
      waited += 150;
      if (!mounted || _isDisconnecting) return false;
    }
    return _socketService.socket?.connected == true;
  }

  Future<void> _startOutgoingCall() async {
    try {
      await _startOutgoingCallInner();
    } catch (e) {
      debugPrint("Outgoing call error: $e");
      if (mounted && !_isDisconnecting) _endCallUI("Call Failed");
    }
  }

  Future<void> _startOutgoingCallInner() async {
    final bool socketReady = await _ensureSocketConnected();
    if (!mounted || _isDisconnecting) return;
    if (!socketReady) {
      _endCallUI("Connection Failed");
      return;
    }

    final int myUid = await _resolveMyUid();
    if (!mounted || _isDisconnecting) return;

    final Map<String, dynamic> callerPayload = {
      'callerName': widget.currentUserName ?? "Unknown User",
      'callerAvatar': widget.currentUserAvatar,
      'isGroupCall': widget.isGroupCall,
      'isVideoCall': widget.isVideoCall,
      'groupName': widget.remoteName,
      if (widget.groupId != null && widget.groupId!.isNotEmpty)
        'groupId': widget.groupId,
    };

    if (!widget.isGroupCall && widget.remoteId != null) {
      // Create CallLog on server FIRST so /api/agora/token authorizes this session
      final ack = await _socketService.initiateCall(
        widget.remoteId!,
        _currentChannel,
        callerPayload,
      );
      if (!mounted || _isDisconnecting) return;

      if (ack['ok'] != true) {
        if (_isMergingCollision) return;
        final reason = ack['reason']?.toString();
        // user_busy and collision_merge are handled by the accompanying call_ended socket event
        if (reason == 'user_busy' || reason == 'collision_merge') return;
        _endCallUI("Call Failed");
        return;
      }

      final bool success = await _callService.joinCall(
        channelName: _currentChannel,
        isVideo: widget.isVideoCall,
        uid: myUid,
      );
      if (!mounted || _isDisconnecting) return;

      if (!success) {
        _socketService.endCall(widget.remoteId!, _currentChannel);
        _endCallUI("Call Failed");
        return;
      }
    } else {
      final bool success = await _callService.joinCall(
        channelName: _currentChannel,
        isVideo: widget.isVideoCall,
        uid: myUid,
        groupId: widget.groupId,
      );
      if (!mounted || _isDisconnecting) return;

      if (!success) {
        _endCallUI("Call Failed");
        return;
      }

      if (widget.targetIds != null) {
        for (final String target in widget.targetIds!) {
          _socketService.initiateCall(target, _currentChannel, callerPayload);
        }
      }
    }

    if (_callService.localUid != 0) {
      _myUid = _callService.localUid;
    }

    if (!kIsWeb) {
      _callService.setAudioRoute(_selectedAudioRoute);
    }

    final bool joinedRoom =
        await _socketService.joinRoomWithAck(_currentChannel);
    if (joinedRoom && mounted && !_isDisconnecting) {
      _socketService.socket?.emit('call_participant_info', {
        'channelName': _currentChannel,
        'uid': _myUid,
        'name': widget.currentUserName ?? "Unknown User",
        'avatar': widget.currentUserAvatar ?? "",
      });
    }
  }

  Future<void> _waitForAppResumed() async {
    if (kIsWeb) return;
    int waitedMs = 0;
    while (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed &&
        waitedMs < 2500) {
      await Future.delayed(const Duration(milliseconds: 100));
      waitedMs += 100;
      if (!mounted || _isDisconnecting) return;
    }
  }

  Future<void> _acceptIncomingCall({bool fromAutoAccept = false}) async {
    if (!fromAutoAccept && _hasAccepted) return;
    if (_isDisconnecting) return;
    try {
      await _acceptIncomingCallInner(fromAutoAccept: fromAutoAccept);
    } catch (e) {
      debugPrint("Accept call error: $e");
      if (mounted && !_isDisconnecting) {
        _endCallUI(_callService.lastJoinError ?? "Connection Failed");
      }
    }
  }

  Future<void> _acceptIncomingCallInner({bool fromAutoAccept = false}) async {
    if (!fromAutoAccept && mounted) {
      setState(() {
        _hasAccepted = true;
        _status = "Connecting...";
      });
    }

    _stopAudio();

    // Start waking Socket.IO immediately without blocking Agora join
    final Future<bool> socketFuture = _ensureSocketConnected();

    // Wait briefly for Activity to reach resumed when answering from status bar/lock screen
    if (fromAutoAccept) {
      await _waitForAppResumed();
      if (!mounted || _isDisconnecting) return;
    }

    final int myUid = await _resolveMyUid();
    if (!mounted || _isDisconnecting) return;

    final bool joined = await _callService.joinCall(
      channelName: _currentChannel,
      isVideo: widget.isVideoCall,
      uid: myUid,
      groupId: widget.groupId,
    );

    if (!mounted || _isDisconnecting) return;
    if (!joined) {
      if (!_callService.lastJoinWasCallEnded &&
          widget.remoteId != null &&
          widget.remoteId!.isNotEmpty) {
        if (_socketService.socket?.connected == true) {
          _socketService.rejectCall(
            widget.remoteId!,
            channelName: _currentChannel,
            reason: 'failed',
          );
        } else {
          ApiClient().post('/api/calls/decline', {
            'channelName': _currentChannel,
            'targetUserId': widget.remoteId,
            'reason': 'failed',
          }).catchError((_) => <String, dynamic>{});
        }
      }
      _endCallUI(
        _callService.lastJoinError ?? "Permission or Connection Failed",
      );
      return;
    }

    if (_callService.localUid != 0) {
      _myUid = _callService.localUid;
    }

    if (!kIsWeb) {
      final String callKitUuid = callKitUuidFromChannel(_currentChannel);
      if (fromAutoAccept) {
        FlutterCallkitIncoming.setCallConnected(callKitUuid)
            .catchError((_) {});
      } else {
        FlutterCallkitIncoming.endCall(callKitUuid).catchError((_) {});
      }
      _callService.setAudioRoute(_selectedAudioRoute);
    }

    final bool socketReady = await socketFuture;
    if (!mounted || _isDisconnecting) return;

    if (socketReady) {
      if (widget.remoteId != null && widget.remoteId!.isNotEmpty) {
        _socketService.answerCall(widget.remoteId!, _currentChannel);
      }
      final bool joinedRoom =
          await _socketService.joinRoomWithAck(_currentChannel);
      if (joinedRoom && mounted && !_isDisconnecting) {
        _socketService.socket?.emit('call_participant_info', {
          'channelName': _currentChannel,
          'uid': _myUid,
          'name': widget.currentUserName ?? "Unknown User",
          'avatar': widget.currentUserAvatar ?? "",
        });
      }
    }
  }

  void _rejectCall() {
    if (_isDisconnecting) return;
    setState(() => _isDisconnecting = true);

    if (widget.remoteId != null) {
      _socketService.rejectCall(
        widget.remoteId!,
        channelName: _currentChannel,
        reason: 'declined',
      );
    }
    _endCallUI("Declined");
  }

  void _endCall() {
    if (_isDisconnecting) return;
    setState(() => _isDisconnecting = true);

    if (widget.isGroupCall) {
      // Only cancel unanswered invites if the initiator hangs up before anyone connects
      if (!widget.isIncoming && !_isConnected && widget.targetIds != null) {
        for (final String target in widget.targetIds!) {
          _socketService.endCall(target, _currentChannel);
        }
      }
    } else if (widget.remoteId != null) {
      _socketService.endCall(widget.remoteId!, _currentChannel);
    }
    _endCallUI("Call Ended");
  }

  void _listenToEvents() {
    _listener = _callService.callEvents.listen((event) {
      if (!mounted || _hasEndedUI) return;

      if (event == CallEvent.volumeChanged) {
        if (widget.isGroupCall && !widget.isVideoCall && _isConnected) {
          setState(() {});
        }
        return;
      }

      if (event == CallEvent.maxDurationReached) {
        _endCallUI("Max Call Duration Reached");
        return;
      }

      if (event == CallEvent.error) {
        if (!widget.isGroupCall || !_isConnected) {
          _endCallUI("Connection Lost");
        }
        return;
      }

      if (event == CallEvent.callEnded) {
        if (_isMergingCollision) return;
        if (widget.isGroupCall) {
          setState(() {
            _activeGroupUsers = _callService.remoteUids.length;
            if (_activeGroupUsers == 0) _status = "Waiting for others...";
          });
        } else {
          _endCallUI("Call Ended");
        }
        return;
      }

      if (event == CallEvent.userOffline) {
        if (widget.isGroupCall) {
          setState(() {
            _activeGroupUsers = _callService.remoteUids.length;
            _status = _activeGroupUsers == 0
                ? "Waiting for others..."
                : "Connected ($_activeGroupUsers joined)";
          });
        }
        return;
      }

      setState(() {
        if (event == CallEvent.connected || event == CallEvent.userJoined) {
          if (event == CallEvent.userJoined) {
            Future.delayed(const Duration(milliseconds: 500), () async {
              if (!mounted || _isDisconnecting) return;
              final int myUid = await _resolveMyUid();
              _socketService.socket?.emit('call_participant_info', {
                'channelName': _currentChannel,
                'uid': myUid,
                'name': widget.currentUserName ?? "Unknown User",
                'avatar': widget.currentUserAvatar ?? "",
              });
            });
          }

          if (widget.isGroupCall) {
            _activeGroupUsers = _callService.remoteUids.length;
            _status = "Connected ($_activeGroupUsers joined)";
          } else {
            _status = "Connected";
          }

          if (!_isConnected) {
            _isConnected = true;
            _stopAudio();
            _pulseController.stop();
            _startTimer();
          }
        }
      });
    });

    _socketListener = _socketService.callEvents.listen((event) {
      if (!mounted) return;
      
      final dynamic rawData = event['data'];
      final Map<String, dynamic> data =
          rawData is Map ? Map<String, dynamic>.from(rawData) : {};

      if (event['type'] == 'participant_info' &&
          data['channelName'] == _currentChannel &&
          data['uid'] is int) {
        setState(() {
          _participantNames[data['uid'] as int] =
              data['name']?.toString() ?? 'Alumni User';
          _participantAvatars[data['uid'] as int] =
              data['avatar']?.toString() ?? '';
        });
      }

      if (event['type'] == 'ended' &&
          (data['channelName'] == null ||
              data['channelName'] == _currentChannel)) {
        if (data['reason'] == "collision_merge" &&
            data['existingChannel'] != null) {
          if (_isMergingCollision) return;
          _isMergingCollision = true;
          final String existingChannel = data['existingChannel'].toString();
          () async {
            try {
              await _stopAudio();
              _socketService.socket?.emit('leave_room', _currentChannel);
              await _callService.leaveCall();
              if (!mounted || _isDisconnecting) return;

              setState(() {
                _currentChannel = existingChannel;
                _status = "Connecting...";
                _hasAccepted = true;
              });

              final int myUid = await _resolveMyUid();
              if (!mounted || _isDisconnecting) return;
              final bool joined = await _callService.joinCall(
                channelName: _currentChannel,
                isVideo: widget.isVideoCall,
                uid: myUid,
                groupId: widget.groupId,
              );
              if (!mounted || _isDisconnecting) return;
              if (!joined) {
                _endCallUI(_callService.lastJoinError ?? "Call Failed");
                return;
              }
              if (_callService.localUid != 0) {
                _myUid = _callService.localUid;
              }
              if (widget.remoteId != null) {
                _socketService.answerCall(widget.remoteId!, _currentChannel);
              }
              final bool joinedRoom =
                  await _socketService.joinRoomWithAck(_currentChannel);
              if (joinedRoom && mounted && !_isDisconnecting) {
                _socketService.socket?.emit('call_participant_info', {
                  'channelName': _currentChannel,
                  'uid': _myUid,
                  'name': widget.currentUserName ?? "Unknown User",
                  'avatar': widget.currentUserAvatar ?? "",
                });
              }
            } finally {
              _isMergingCollision = false;
            }
          }();
          return;
        }

        String endMessage = "Call Ended";
        if (data['reason'] == "No Answer") {
          endMessage = "No answer";
        } else if (data['reason'] == "user_busy") {
          endMessage = "User is busy";
        } else if (data['reason'] == "declined") {
          endMessage = "Call Declined";
        }

        if (widget.isGroupCall) {
          if (widget.isIncoming &&
              !_hasAccepted &&
              data['callerId'] == widget.remoteId) {
            _endCallUI(endMessage);
          }
        } else {
          _endCallUI(endMessage);
        }
      } else if (event['type'] == 'answered' &&
          data['channelName'] == _currentChannel) {
        if (!widget.isGroupCall) {
          setState(() => _status = "Connecting Audio...");
        }
      }
    });

    _userStatusSub = _socketService.userStatusStream.listen((data) {
       if (!mounted || widget.isIncoming || widget.isGroupCall) return;
       
       if (data['userId'] == widget.remoteId) {
          if (data['isOnline'] == true && _status == "Calling...") {
             setState(() => _status = "Ringing...");
          }
       }
    });
  }

  void _endCallUI(String message) async {
    if (!mounted || _hasEndedUI) return;
    _hasEndedUI = true;
    setState(() {
      _status = message;
      _isDisconnecting = true;
    });

    _socketService.socket?.emit('leave_room', _currentChannel);
    await _stopAudio();
    _stopTimer();
    _pulseController.stop();
    await _callService.leaveCall();

    if (!kIsWeb) {
      await FlutterCallkitIncoming.endCall(
        callKitUuidFromChannel(_currentChannel),
      ).catchError((_) {});
    }

    Future.delayed(const Duration(seconds: 1), () {
      if (!mounted) return;
      if (Navigator.canPop(context)) {
        Navigator.pop(context);
      } else {
        context.go('/home');
      }
    });
  }

  void _startTimer() {
    if (_callTimer != null && _callTimer!.isActive) return;
    _callService.isRinging = false;
    _callTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final next = _callDurationNotifier.value + const Duration(seconds: 1);
      _callDurationNotifier.value = next;

      if (next.inSeconds % 10 == 0) {
        _socketService.sendCallHeartbeat(_currentChannel);
      }
    });
  }

  void _stopTimer() => _callTimer?.cancel();

  String _formatCallDuration(Duration d) {
    String twoDigits(int n) => n.toString().padLeft(2, "0");
    String minutes = twoDigits(d.inMinutes.remainder(60));
    String seconds = twoDigits(d.inSeconds.remainder(60));
    return d.inHours > 0
        ? "${twoDigits(d.inHours)}:$minutes:$seconds"
        : "$minutes:$seconds";
  }

  Future<void> _showDeviceSelectorDialog() async {
    List<AudioDeviceInfo> devices = await _callService.getPlaybackDevices();
    
    if (devices.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("No specific audio devices found by browser/OS.")),
        );
      }
      return;
    }

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF2C2C2C),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text("Select Audio Output", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: devices.length,
              itemBuilder: (context, index) {
                final device = devices[index];
                return ListTile(
                  leading: const Icon(Icons.speaker, color: Colors.white70),
                  title: Text(device.deviceName ?? "Unknown Device", style: const TextStyle(color: Colors.white)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  onTap: () {
                    if (device.deviceId != null) {
                      _callService.setPlaybackDevice(device.deviceId!);
                      setState(() => _selectedAudioRoute = 'Speaker'); 
                    }
                    Navigator.pop(context);
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("Cancel", style: TextStyle(color: Colors.redAccent)),
            )
          ],
        );
      }
    );
  }

  @override
  void dispose() {
    if (!_isDisconnecting) {
      _isDisconnecting = true;
      _socketService.socket?.emit('leave_room', _currentChannel);
      if (widget.isGroupCall) {
        if (!widget.isIncoming && !_isConnected && widget.targetIds != null) {
          for (final String target in widget.targetIds!) {
            _socketService.endCall(target, _currentChannel);
          }
        }
      } else if (widget.remoteId != null) {
        _socketService.endCall(widget.remoteId!, _currentChannel);
      }
      _callService.leaveCall();
      if (!kIsWeb) {
        FlutterCallkitIncoming.endCall(
          callKitUuidFromChannel(_currentChannel),
        ).catchError((_) {});
      }
    }
    _callService.isRinging = false;
    _setAndroidCallWindowFlags(false);
    WakelockPlus.disable().catchError((_) {});
    _isDialing = false;
    _audioPlayer.dispose();
    _listener?.cancel();
    _socketListener?.cancel();
    _userStatusSub?.cancel();
    _stopTimer();
    _callDurationNotifier.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _isDisconnecting,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _endCall();
      },
      child: Scaffold(
        backgroundColor:
            widget.isGroupCall ? const Color(0xFF121B22) : Colors.black,
        body: SafeArea(
          child: (widget.isGroupCall && !widget.isVideoCall && _isConnected)
              ? _buildWhatsAppGroupUI()
              : _buildStandardOneOnOneUI(),
        ),
      ),
    );
  }

  Widget _buildWhatsAppGroupUI() {
    return Column(
      children: [
        _buildGroupTopBar(),
        Expanded(
          child: _buildGroupGrid(),
        ),
        _buildGroupBottomBar(),
      ],
    );
  }

  Widget _buildGroupTopBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              children: [
                Text(
                  widget.remoteName.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                ValueListenableBuilder<Duration>(
                  valueListenable: _callDurationNotifier,
                  builder: (_, duration, __) => Text(
                    _formatCallDuration(duration),
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupGrid() {
    List<int> allUsers = [0, ..._callService.remoteUids]; 

    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.85, 
      ),
      itemCount: allUsers.length,
      itemBuilder: (context, index) {
        final uid = allUsers[index];
        final isMe = uid == 0;
        
        final colors = [Colors.pinkAccent, Colors.blueAccent, Colors.purpleAccent, Colors.orangeAccent];
        final cardColor = colors[index % colors.length];
        
        final displayName = isMe ? "You" : (_participantNames[uid] ?? "Unknown User");
        final displayAvatar = isMe ? widget.currentUserAvatar : _participantAvatars[uid];
        final isSpeaking = _callService.activeSpeakers.contains(uid); 
        bool isUserMuted = false;

        return _buildParticipantCard(
          name: displayName, 
          avatarUrl: displayAvatar, 
          isMuted: isUserMuted,
          isSpeaking: isSpeaking,
          activeColor: cardColor,
        );
      },
    );
  }

  Widget _buildParticipantCard({required String name, String? avatarUrl, required bool isMuted, required bool isSpeaking, required Color activeColor}) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2C34), 
        borderRadius: BorderRadius.circular(16),
        border: isSpeaking ? Border.all(color: activeColor, width: 3) : Border.all(color: Colors.transparent, width: 3),
        boxShadow: [
          if (isSpeaking) 
            BoxShadow(
              color: activeColor.withValues(alpha: 0.6),
              blurRadius: 15,
              spreadRadius: 2,
            )
        ]
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 35,
                backgroundColor: Colors.grey[800],
                backgroundImage: (avatarUrl != null &&
                        avatarUrl.startsWith('http') &&
                        !avatarUrl.contains('profile/picture'))
                    ? NetworkImage(avatarUrl)
                    : null,
                onBackgroundImageError: (avatarUrl != null &&
                        avatarUrl.startsWith('http') &&
                        !avatarUrl.contains('profile/picture'))
                    ? (_, __) {}
                    : null,
                child: (avatarUrl == null ||
                        !avatarUrl.startsWith('http') ||
                        avatarUrl.contains('profile/picture'))
                    ? const Icon(Icons.person, color: Colors.white54, size: 35)
                    : null,
              ),
              const SizedBox(height: 12),
              Text(
                name,
                style: TextStyle(
                  color: isSpeaking ? activeColor : Colors.white, 
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          
          if (isMuted)
            Positioned(
              top: 12,
              right: 12,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                child: const Icon(Icons.mic_off, color: Colors.white, size: 14),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildGroupBottomBar() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 24),
      decoration: const BoxDecoration(
        color: Color(0xFF121B22),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _buildWhatsAppBtn(
            _selectedAudioRoute == 'Speaker' ? Icons.volume_up : Icons.hearing,
            Colors.white,
            Colors.black,
            () {
              if (kIsWeb ||
                  defaultTargetPlatform == TargetPlatform.windows ||
                  defaultTargetPlatform == TargetPlatform.linux ||
                  defaultTargetPlatform == TargetPlatform.macOS) {
                _showDeviceSelectorDialog();
              } else {
                final nextRoute =
                    _selectedAudioRoute == 'Speaker' ? 'Earpiece' : 'Speaker';
                _callService.setAudioRoute(nextRoute);
                setState(() => _selectedAudioRoute = nextRoute);
              }
            },
          ),
          _buildWhatsAppBtn(
            _isMuted ? Icons.mic_off : Icons.mic,
            Colors.white,
            Colors.black,
            () {
              setState(() => _isMuted = !_isMuted);
              _callService.toggleMute(_isMuted);
            },
          ),
          _buildWhatsAppBtn(
              Icons.call_end, Colors.redAccent, Colors.white, _endCall),
        ],
      ),
    );
  }

  Widget _buildWhatsAppBtn(IconData icon, Color bgColor, Color iconColor, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: bgColor, shape: BoxShape.circle),
        child: Icon(icon, color: iconColor, size: 26),
      ),
    );
  }

  Widget _buildStandardOneOnOneUI() {
    return Stack( 
      children: [
        if (widget.isVideoCall && _isConnected)
          _buildVideoGrid()
        else
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter, end: Alignment.bottomCenter,
                colors: [Color(0xFF0F3621), Colors.black],
              ),
            ),
          ),

        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (!widget.isVideoCall || !_isConnected) const Spacer(flex: 2),
            
            if (!widget.isVideoCall || !_isConnected)
              _buildPulsingAvatar(),
            
            const SizedBox(height: 30),
            
            if (!widget.isVideoCall || !_isConnected)
              if (widget.isGroupCall)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  margin: const EdgeInsets.only(bottom: 8.0),
                  decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(20)),
                  child: Text(widget.isVideoCall ? "GROUP VIDEO CALL" : "GROUP CALL", style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                ),

            if (!widget.isVideoCall || !_isConnected)
              Text(
                widget.remoteName,
                style: AppFonts.text(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold, shadows: [const Shadow(color: Colors.black, blurRadius: 10)]),
                textAlign: TextAlign.center,
              ),
            
            const SizedBox(height: 12),
            
            if (!widget.isVideoCall || !_isConnected || widget.isGroupCall)
              _isConnected
                  ? ValueListenableBuilder<Duration>(
                      valueListenable: _callDurationNotifier,
                      builder: (_, duration, __) => Text(
                        _formatCallDuration(duration),
                        style: AppFonts.text(
                          color: Colors.white70,
                          fontSize: 20,
                          shadows: [
                            const Shadow(color: Colors.black, blurRadius: 10),
                          ],
                        ),
                      ),
                    )
                  : Text(
                      _status,
                      style: AppFonts.text(
                        color: Colors.white70,
                        fontSize: 16,
                        shadows: [
                          const Shadow(color: Colors.black, blurRadius: 10),
                        ],
                      ),
                    ),

            const Spacer(flex: 3),
            
            Padding(
              padding: const EdgeInsets.only(bottom: 30.0),
              child: widget.isIncoming && !_hasAccepted 
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildActionCircle(Icons.call_end, Colors.redAccent, _rejectCall),
                    _buildActionCircle(widget.isVideoCall ? Icons.videocam : Icons.call, Colors.green, _acceptIncomingCall),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.isVideoCall) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _buildSmallBtn(Icons.flip_camera_ios, "Flip", () {
                            if (kIsWeb) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text("Camera flip is managed by browser."),
                                  duration: Duration(seconds: 2),
                                )
                              );
                              return;
                            }
                            _callService.switchCamera();
                          }),
                          const SizedBox(width: 40),
                          _buildSmallBtn(_isVideoOff ? Icons.videocam_off : Icons.videocam, _isVideoOff ? "Video Off" : "Video On", () {
                            setState(() => _isVideoOff = !_isVideoOff);
                            _callService.toggleVideo(_isVideoOff);
                          }, isActive: !_isVideoOff),
                        ],
                      ),
                      const SizedBox(height: 20),
                    ],

                    Row( 
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _buildControlButton(
                          icon: _isMuted ? Icons.mic_off : Icons.mic,
                          label: "Mute",
                          isActive: _isMuted,
                          onTap: () {
                            setState(() => _isMuted = !_isMuted);
                            _callService.toggleMute(_isMuted);
                          },
                        ),
                        _buildActionCircle(Icons.call_end, Colors.redAccent, _endCall),
                        _buildAudioRouteMenu(),
                      ],
                    ),
                  ],
                ),
            ),
          ],
        ),

        if (widget.isVideoCall && _isConnected && !widget.isGroupCall)
          Positioned(
            left: 16,
            top: 20,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(20),
              ),
              child: ValueListenableBuilder<Duration>(
                valueListenable: _callDurationNotifier,
                builder: (_, duration, __) => Text(
                  _formatCallDuration(duration),
                  style: AppFonts.text(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),

        if (widget.isVideoCall &&
            _isConnected &&
            !_isVideoOff &&
            _callService.isInitialized)
          Positioned(
            right: 16,
            top: 20,
            child: Container(
              width: 110,
              height: 160,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white24, width: 2),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 10)
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: AgoraVideoView(
                  controller: VideoViewController(
                    rtcEngine: _callService.engine,
                    canvas: const VideoCanvas(uid: 0),
                  ),
                ),
              ),
            ),
          )
      ],
    );
  }

  Widget _buildVideoGrid() {
    if (!_callService.isInitialized) {
      return const Center(
          child: CircularProgressIndicator(color: Colors.white));
    }
    List<int> uids = _callService.remoteUids.toList();

    if (uids.isEmpty) {
      return const Center(child: Text("Waiting for others to join...", style: TextStyle(color: Colors.white)));
    }

    if (uids.length == 1) {
      return AgoraVideoView(
        controller: VideoViewController.remote(
          rtcEngine: _callService.engine,
          canvas: VideoCanvas(uid: uids[0]),
          connection: RtcConnection(channelId: _currentChannel),
        ),
      );
    }

    return GridView.builder(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: uids.length > 2 ? 2 : 1,
        childAspectRatio: uids.length > 2 ? 0.8 : 1.5,
      ),
      itemCount: uids.length,
      itemBuilder: (context, index) {
        return Container(
          margin: const EdgeInsets.all(2),
          color: Colors.black,
          child: AgoraVideoView(
            controller: VideoViewController.remote(
              rtcEngine: _callService.engine,
              canvas: VideoCanvas(uid: uids[index]),
              connection: RtcConnection(channelId: _currentChannel),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPulsingAvatar() {
    final bool hasValidAvatar = widget.remoteAvatar != null &&
        widget.remoteAvatar!.startsWith('http') &&
        !widget.remoteAvatar!.contains('default-user');
    Widget avatar = CircleAvatar(
      radius: 65,
      backgroundColor: Colors.white24,
      backgroundImage:
          hasValidAvatar ? NetworkImage(widget.remoteAvatar!) : null,
      onBackgroundImageError: hasValidAvatar ? (_, __) {} : null,
      child: !hasValidAvatar
          ? Text(
              widget.remoteName.isNotEmpty
                  ? widget.remoteName[0].toUpperCase()
                  : "?",
              style: const TextStyle(fontSize: 48, color: Colors.white),
            )
          : null,
    );
    if (_isConnected) return avatar;

    return Stack(
      alignment: Alignment.center,
      children: [
        ScaleTransition(
          scale: Tween(begin: 1.0, end: 1.3).animate(CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut)),
          child: Container(width: 130, height: 130, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.1))),
        ),
        avatar,
      ],
    );
  }

  Widget _buildActionCircle(IconData icon, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(color: color, shape: BoxShape.circle, boxShadow: [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 15)]),
        child: Icon(icon, color: Colors.white, size: 36),
      ),
    );
  }

  Widget _buildControlIcon({required IconData icon, required String label, required bool isActive}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: isActive ? Colors.white : Colors.white.withValues(alpha: 0.1),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white24),
          ),
          child: Icon(icon, color: isActive ? Colors.black : Colors.white, size: 28),
        ),
        const SizedBox(height: 10),
        Text(label, style: TextStyle(color: isActive ? Colors.white : Colors.white60, fontSize: 14)),
      ],
    );
  }

  Widget _buildControlButton({required IconData icon, required String label, required bool isActive, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: _buildControlIcon(icon: icon, label: label, isActive: isActive),
    );
  }

  Widget _buildAudioRouteMenu() {
    bool isDesktopOrWeb = kIsWeb;
    if (!kIsWeb) {
      isDesktopOrWeb = defaultTargetPlatform == TargetPlatform.windows || 
                       defaultTargetPlatform == TargetPlatform.linux || 
                       defaultTargetPlatform == TargetPlatform.macOS;
    }

    IconData getIcon() {
      if (_selectedAudioRoute == 'Speaker') return Icons.volume_up;
      if (_selectedAudioRoute == 'Bluetooth') return Icons.bluetooth_audio;
      return Icons.hearing;
    }

    if (isDesktopOrWeb) {
      return _buildControlButton(
        icon: Icons.speaker,
        label: "Audio",
        isActive: _selectedAudioRoute == 'Speaker',
        onTap: _showDeviceSelectorDialog,
      );
    } else {
      return _buildControlButton(
        icon: getIcon(),
        label: _selectedAudioRoute,
        isActive: _selectedAudioRoute == 'Speaker',
        onTap: () {
          showModalBottomSheet(
            context: context,
            backgroundColor: const Color(0xFF2C2C2C),
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
            ),
            builder: (context) {
              return SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildAudioListItem('Speaker', Icons.volume_up),
                      _buildAudioListItem('Earpiece', Icons.hearing),
                      _buildAudioListItem('Bluetooth', Icons.bluetooth_audio),
                    ],
                  ),
                ),
              );
            }
          );
        },
      );
    }
  }

  Widget _buildAudioListItem(String route, IconData icon) {
    return ListTile(
      dense: true, 
      visualDensity: VisualDensity.compact,
      contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 0),
      leading: Icon(icon, color: Colors.white, size: 20),
      title: Text(route, style: const TextStyle(color: Colors.white, fontSize: 13)),
      onTap: () {
        setState(() => _selectedAudioRoute = route);
        _callService.setAudioRoute(route);
        Navigator.pop(context);
      }
    );
  }

  Widget _buildSmallBtn(IconData icon, String label, VoidCallback onTap, {bool isActive = false}) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: isActive ? Colors.white : Colors.white24, shape: BoxShape.circle),
            child: Icon(icon, color: isActive ? Colors.black : Colors.white, size: 20),
          ),
          const SizedBox(height: 6),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ],
      ),
    );
  }
}