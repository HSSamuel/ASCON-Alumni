import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:ascon_mobile/services/api_client.dart';
import 'package:audio_session/audio_session.dart';

typedef _JsonMap = Map<String, dynamic>;

enum CallEvent {
  ringing,
  connected,
  callEnded,
  error,
  userJoined,
  userOffline,
  volumeChanged,
  maxDurationReached,
}

class CallService with WidgetsBindingObserver {
  static final CallService _instance = CallService._internal();
  factory CallService() => _instance;
  CallService._internal();

  RtcEngine? _engine;
  Future<void>? _initFuture;
  bool _isInitialized = false;
  bool isJoined = false;
  bool isCallActive = false;
  bool isRinging = false;
  bool get hasOngoingOrRingingCall => isCallActive || isJoined || isRinging;
  bool _isVideo = false;
  bool _isVideoMutedByUser = false;
  int _callSessionEpoch = 0;
  int _activeJoinEpoch = 0;
  int localUid = 0;
  String? lastJoinError;
  bool lastJoinWasCallEnded = false;

  Set<int> remoteUids = {};
  Set<int> activeSpeakers = {};

  final _callEventController = StreamController<CallEvent>.broadcast();
  Stream<CallEvent> get callEvents => _callEventController.stream;

  bool get isInitialized => _isInitialized && _engine != null;
  RtcEngine get engine {
    if (_engine == null) {
      throw StateError("Agora RtcEngine is not initialized.");
    }
    return _engine!;
  }

  Future<bool> _ensurePermission(Permission permission, String label) async {
    if (kIsWeb) return true;
    try {
      var status = await permission.status;
      if (status.isGranted) return true;
      if (status.isPermanentlyDenied || status.isRestricted) {
        lastJoinError = "$label permission disabled in Settings";
        return false;
      }
      status = await permission.request();
      if (status.isGranted) return true;
      lastJoinError = "$label permission required";
      return false;
    } catch (e) {
      debugPrint("❌ $label permission check failed: $e");
      lastJoinError = "$label permission check failed";
      return false;
    }
  }

  Future<void> init() async {
    if (_isInitialized) return;
    _initFuture ??= _performInit().whenComplete(() => _initFuture = null);
    await _initFuture;
  }

  Future<void> _performInit() async {
    if (_isInitialized) return;

    if (!await _ensurePermission(Permission.microphone, "Microphone")) {
      debugPrint("❌ Microphone permission denied.");
      return;
    }

    if (!dotenv.isInitialized) {
      try {
        await dotenv.load(fileName: "env.txt");
      } catch (e) {
        debugPrint("❌ Failed to load env.txt in CallService: $e");
      }
    }

    String appId = dotenv.isInitialized ? (dotenv.env['AGORA_APP_ID'] ?? '') : '';
    if (appId.isEmpty) {
      debugPrint("❌ Agora App ID is missing from env.txt");
      lastJoinError = "Call service not configured";
      return;
    }

    final engineInstance = createAgoraRtcEngine();
    await engineInstance.initialize(
      RtcEngineContext(
        appId: appId,
        logConfig: const LogConfig(level: LogLevel.logLevelError),
      ),
    );

    engineInstance.registerEventHandler(
      RtcEngineEventHandler(
        onJoinChannelSuccess: (RtcConnection connection, int elapsed) {
          if (!isCallActive || _activeJoinEpoch != _callSessionEpoch) {
            debugPrint("⚠️ Ignoring stale Agora join: ${connection.channelId}");
            engineInstance.leaveChannel().catchError((_) {});
            return;
          }
          debugPrint("✅ Agora Joined Channel: ${connection.channelId}");
          isJoined = true;
          isCallActive = true;
        },
        onUserJoined: (RtcConnection connection, int remoteUid, int elapsed) {
          if (!isCallActive || _activeJoinEpoch != _callSessionEpoch) return;
          debugPrint("📞 Remote user answered! UID: $remoteUid");
          remoteUids.add(remoteUid);
          _callEventController.add(CallEvent.connected);
          _callEventController.add(CallEvent.userJoined);
        },
        onUserOffline: (RtcConnection connection, int remoteUid,
            UserOfflineReasonType reason) {
          if (!isCallActive || _activeJoinEpoch != _callSessionEpoch) return;
          debugPrint("📞 Remote user left! UID: $remoteUid");
          remoteUids.remove(remoteUid);
          if (remoteUids.isEmpty) {
            _callEventController.add(CallEvent.callEnded);
          } else {
            _callEventController.add(CallEvent.userOffline);
          }
        },
        onConnectionStateChanged: (RtcConnection connection,
            ConnectionStateType state, ConnectionChangedReasonType reason) {
          if (!isCallActive || _activeJoinEpoch != _callSessionEpoch) return;
          if (state == ConnectionStateType.connectionStateFailed) {
            debugPrint(
                "❌ Agora Connection Failed: ${connection.channelId} ($reason)");
            _callEventController.add(CallEvent.error);
          }
        },
        onConnectionLost: (RtcConnection connection) {
          if (!isCallActive || _activeJoinEpoch != _callSessionEpoch) return;
          debugPrint("⚠️ Agora Connection Lost (reconnecting): ${connection.channelId}");
        },
        onRequestToken: (RtcConnection connection) {
          if (!isCallActive || _activeJoinEpoch != _callSessionEpoch) return;
          debugPrint("⏱️ Agora Token Expired (Max Call Duration): ${connection.channelId}");
          _callEventController.add(CallEvent.maxDurationReached);
        },
        onError: (ErrorCodeType err, String msg) {
          if (!isCallActive || _activeJoinEpoch != _callSessionEpoch) return;
          debugPrint("⚠️ Agora Error: $err - $msg");
          if (err == ErrorCodeType.errTokenExpired) {
            _callEventController.add(CallEvent.maxDurationReached);
          } else if (err == ErrorCodeType.errInvalidToken ||
              err == ErrorCodeType.errJoinChannelRejected) {
            _callEventController.add(CallEvent.error);
          }
        },
        onAudioVolumeIndication: (RtcConnection connection,
            List<AudioVolumeInfo> speakers, int speakerNumber, int totalVolume) {
          if (!isCallActive || _activeJoinEpoch != _callSessionEpoch) return;
          final Set<int> currentSpeakers = {};
          for (final speaker in speakers) {
            if (speaker.volume != null && speaker.volume! > 3) {
              currentSpeakers.add(speaker.uid ?? 0);
            }
          }
          if (!setEquals(activeSpeakers, currentSpeakers)) {
            activeSpeakers = currentSpeakers;
            _callEventController.add(CallEvent.volumeChanged);
          }
        },
      ),
    );

    await engineInstance.enableAudio();
    await engineInstance.enableAudioVolumeIndication(
        interval: 200, smooth: 3, reportVad: true);

    _engine = engineInstance;
    _isInitialized = true;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!isInitialized || !isCallActive) return;

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (_isVideo) {
        _engine!.muteLocalVideoStream(true);
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_isVideo && !_isVideoMutedByUser) {
        _engine!.muteLocalVideoStream(false);
      }
    }
  }

  Future<_JsonMap> _fetchAgoraTokenWithRetry({
    required String channelName,
    required int uid,
    String? groupId,
    required int sessionEpoch,
  }) async {
    const retryDelays = [
      Duration(milliseconds: 500),
      Duration(milliseconds: 1000),
    ];

    for (int attempt = 0; attempt <= retryDelays.length; attempt++) {
      try {
        return await ApiClient().post('/api/agora/token', {
          'channelName': channelName,
          'uid': uid,
          'bindUid': true,
          if (groupId != null && groupId.isNotEmpty) 'groupId': groupId,
        });
      } on ApiException catch (e) {
        final int code = e.statusCode ?? 0;
        final bool isTransient =
            code == 0 || code == 408 || code == 502 || code == 503 || code == 504;
        if (!isTransient ||
            attempt >= retryDelays.length ||
            sessionEpoch != _callSessionEpoch) {
          rethrow;
        }
        debugPrint(
            "🔄 Transient Agora token error ($code). Retrying (${attempt + 1}/${retryDelays.length})...");
        await Future.delayed(retryDelays[attempt]);
        if (sessionEpoch != _callSessionEpoch) rethrow;
      }
    }
    throw ApiException("Could not reach call server.");
  }

  Future<bool> joinCall({
    required String channelName,
    bool isVideo = false,
    int uid = 0,
    String? groupId,
  }) async {
    final int sessionEpoch = ++_callSessionEpoch;
    lastJoinError = null;
    lastJoinWasCallEnded = false;
    remoteUids.clear();
    activeSpeakers.clear();

    final String safeChannel = channelName.trim();
    if (!safeChannel.startsWith('call_')) {
      lastJoinError = "Invalid call session";
      return false;
    }

    if (!await _ensurePermission(Permission.microphone, "Microphone")) {
      return false;
    }
    if (sessionEpoch != _callSessionEpoch) return false;

    if (isVideo && !await _ensurePermission(Permission.camera, "Camera")) {
      return false;
    }
    if (sessionEpoch != _callSessionEpoch) return false;

    if (!isInitialized) await init();
    if (!isInitialized || sessionEpoch != _callSessionEpoch) {
      lastJoinError ??= "Call engine failed to initialize";
      return false;
    }

    // Ensure no lingering channel session blocks joinChannel (-17)
    if (isJoined || isCallActive) {
      try {
        await _engine!.leaveChannel();
      } catch (_) {}
      isJoined = false;
      isCallActive = false;
    }

    _isVideo = isVideo;
    _isVideoMutedByUser = false;

    try {
      final response = await _fetchAgoraTokenWithRetry(
        channelName: safeChannel,
        uid: uid,
        groupId: groupId,
        sessionEpoch: sessionEpoch,
      );
      if (sessionEpoch != _callSessionEpoch) return false;

      final dynamic rawData = response['data'] ?? response;
      final Map<String, dynamic> responseData =
          rawData is Map ? Map<String, dynamic>.from(rawData) : {};

      if (responseData['token'] != null) {
        final String token = responseData['token'].toString();
        final int effectiveUid = (responseData['uid'] is num)
            ? (responseData['uid'] as num).toInt()
            : uid;
        localUid = effectiveUid;
        isCallActive = true;

        if (isVideo) {
          await _engine!.enableVideo();
          if (sessionEpoch != _callSessionEpoch) {
            return false;
          }
          await _engine!.startPreview();
        } else {
          await _engine!.disableVideo();
        }
        if (sessionEpoch != _callSessionEpoch) {
          if (isVideo) {
            try {
              await _engine!.stopPreview();
            } catch (_) {}
          }
          return false;
        }

        await _engine!.muteLocalAudioStream(false);
        await _engine!.muteLocalVideoStream(!isVideo);
        _activeJoinEpoch = sessionEpoch;

        await _engine!.joinChannel(
          token: token,
          channelId: safeChannel,
          uid: effectiveUid,
          options: ChannelMediaOptions(
            clientRoleType: ClientRoleType.clientRoleBroadcaster,
            channelProfile: ChannelProfileType.channelProfileCommunication,
            publishCameraTrack: isVideo,
            publishMicrophoneTrack: true,
          ),
        );

        if (sessionEpoch != _callSessionEpoch) {
          try {
            await _engine!.stopPreview();
          } catch (_) {}
          try {
            await _engine!.leaveChannel();
          } catch (_) {}
          return false;
        }
        return true;
      } else {
        if (sessionEpoch == _callSessionEpoch) isCallActive = false;
        lastJoinError = "Could not obtain call token";
        return false;
      }
    } on ApiException catch (e) {
      debugPrint("❌ Agora token API error (${e.statusCode}): ${e.message}");
      if (e.statusCode == 403 || e.statusCode == 404) {
        lastJoinWasCallEnded = true;
        lastJoinError = e.message.toLowerCase().contains('ended')
            ? "Call Already Ended"
            : "Call Unavailable";
      } else if (e.statusCode == 401) {
        lastJoinError = "Session Expired";
      } else {
        lastJoinError = "Connection Failed";
      }
      if (isVideo && isInitialized) {
        try {
          await _engine!.stopPreview();
        } catch (_) {}
      }
      if (sessionEpoch == _callSessionEpoch) isCallActive = false;
      return false;
    } catch (e) {
      debugPrint("❌ CallService.joinCall failed: $e");
      lastJoinError = "Connection Failed";
      if (isVideo && isInitialized) {
        try {
          await _engine!.stopPreview();
        } catch (_) {}
      }
      if (sessionEpoch == _callSessionEpoch) isCallActive = false;
      return false;
    }
  }

  Future<void> leaveCall() async {
    _callSessionEpoch++;
    isRinging = false;
    if (isInitialized && (isJoined || isCallActive)) {
      try {
        await _engine!.stopPreview();
      } catch (_) {}
      try {
        await _engine!.leaveChannel();
      } catch (_) {}
      remoteUids.clear();
      activeSpeakers.clear();
      isJoined = false;
      isCallActive = false;
      localUid = 0;
      _isVideo = false;
      _isVideoMutedByUser = false;

      if (!kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)) {
        try {
          final session = await AudioSession.instance;
          await session.setActive(false);
        } catch (_) {}
      }
    }
  }

  Future<void> toggleMute(bool isMuted) async {
    if (isInitialized) await _engine!.muteLocalAudioStream(isMuted);
  }

  Future<void> toggleSpeaker(bool isSpeakerOn) async {
    if (isInitialized) await _engine!.setEnableSpeakerphone(isSpeakerOn);
  }

  Future<List<AudioDeviceInfo>> getPlaybackDevices() async {
    if (!isInitialized) return [];
    try {
      return await _engine!.getAudioDeviceManager().enumeratePlaybackDevices();
    } catch (e) {
      debugPrint("Error fetching audio devices: $e");
      return [];
    }
  }

  Future<void> setPlaybackDevice(String deviceId) async {
    if (!isInitialized) return;
    try {
      await _engine!.getAudioDeviceManager().setPlaybackDevice(deviceId);
      debugPrint("✅ Audio routed to device: $deviceId");
    } catch (e) {
      debugPrint("Error setting playback device: $e");
    }
  }

  Future<void> setAudioRoute(String route) async {
    if (!isInitialized) return;

    try {
      final bool isMobile = !kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS);

      if (!isMobile) {
        await _engine!.setEnableSpeakerphone(route == 'Speaker');
        return;
      }

      final session = await AudioSession.instance;

      if (route == 'Speaker') {
        await session.configure(AudioSessionConfiguration(
          avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
          avAudioSessionCategoryOptions:
              AVAudioSessionCategoryOptions.defaultToSpeaker |
                  AVAudioSessionCategoryOptions.allowBluetooth,
          avAudioSessionMode: AVAudioSessionMode.videoChat,
          avAudioSessionRouteSharingPolicy:
              AVAudioSessionRouteSharingPolicy.defaultPolicy,
          avAudioSessionSetActiveOptions: AVAudioSessionSetActiveOptions.none,
          androidAudioAttributes: const AndroidAudioAttributes(
            contentType: AndroidAudioContentType.speech,
            flags: AndroidAudioFlags.none,
            usage: AndroidAudioUsage.voiceCommunication,
          ),
          androidAudioFocusGainType: AndroidAudioFocusGainType.gain,
          androidWillPauseWhenDucked: true,
        ));
        await session.setActive(true);
        await _engine!.setEnableSpeakerphone(true);
      } else if (route == 'Earpiece') {
        await session.configure(const AudioSessionConfiguration(
          avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
          avAudioSessionCategoryOptions: AVAudioSessionCategoryOptions.none,
          avAudioSessionMode: AVAudioSessionMode.voiceChat,
          avAudioSessionRouteSharingPolicy:
              AVAudioSessionRouteSharingPolicy.defaultPolicy,
          avAudioSessionSetActiveOptions: AVAudioSessionSetActiveOptions.none,
          androidAudioAttributes: AndroidAudioAttributes(
            contentType: AndroidAudioContentType.speech,
            flags: AndroidAudioFlags.none,
            usage: AndroidAudioUsage.voiceCommunication,
          ),
          androidAudioFocusGainType: AndroidAudioFocusGainType.gain,
          androidWillPauseWhenDucked: true,
        ));
        await session.setActive(true);
        await _engine!.setEnableSpeakerphone(false);
      } else if (route == 'Bluetooth') {
        if (defaultTargetPlatform == TargetPlatform.android) {
          final btStatus = await Permission.bluetoothConnect.request();
          if (!btStatus.isGranted) {
            debugPrint("⚠️ Bluetooth Connect permission denied.");
            return;
          }
        }
        await session.configure(const AudioSessionConfiguration(
          avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
          avAudioSessionCategoryOptions:
              AVAudioSessionCategoryOptions.allowBluetooth,
          avAudioSessionMode: AVAudioSessionMode.voiceChat,
          avAudioSessionRouteSharingPolicy:
              AVAudioSessionRouteSharingPolicy.defaultPolicy,
          avAudioSessionSetActiveOptions: AVAudioSessionSetActiveOptions.none,
          androidAudioAttributes: AndroidAudioAttributes(
            contentType: AndroidAudioContentType.speech,
            flags: AndroidAudioFlags.none,
            usage: AndroidAudioUsage.voiceCommunication,
          ),
          androidAudioFocusGainType: AndroidAudioFocusGainType.gain,
          androidWillPauseWhenDucked: true,
        ));
        await session.setActive(true);
        await _engine!.setEnableSpeakerphone(false);
      }
    } catch (e) {
      debugPrint("Error setting native audio route: $e");
    }
  }

  Future<void> toggleVideo(bool isVideoOff) async {
    _isVideoMutedByUser = isVideoOff;
    if (isInitialized) {
      await _engine!.muteLocalVideoStream(isVideoOff);
    }
  }

  Future<void> switchCamera() async {
    if (isInitialized) {
      await _engine!.switchCamera();
    }
  }

  Future<void> dispose() async {
    WidgetsBinding.instance.removeObserver(this);
    await leaveCall();
    if (_engine != null) {
      await _engine!.release();
      _engine = null;
      _isInitialized = false;
    }
  }
}