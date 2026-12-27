import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

typedef SyncCallback = void Function(Map<String, dynamic> mediaState, String action, String actorUserId);
typedef SeatsCallback = void Function(List<dynamic> seats);
typedef ChatCallback = void Function(Map<String, dynamic> msg);
typedef GiftCallback = void Function(Map<String, dynamic> tx);
typedef UnlockCallback = void Function(String reason);
typedef ApprovalRequestCallback = void Function(List<String> pendingUsers);
typedef AccessUpdateCallback = void Function(Map<String, dynamic> accessData);
typedef RemoteScreenCallback = void Function(bool active, String? label);
typedef MapEventCallback = void Function(Map<String, dynamic> data);

class RealtimeService {
  io.Socket? _socket;
  int clockOffsetMs = 0; // serverTimeMs - localTimeMs
  int lastRttMs = 0;

  // WebRTC audio + screen-share peer connections keyed by remote userId
  final Map<String, RTCPeerConnection> _peers = {};
  final Map<String, Future<void>> _peerOps = {};
  final Map<String, List<RTCIceCandidate>> _pendingIce = {};
  final Set<String> _makingOffer = {};
  final Set<String> _ignoreOffer = {};
  final Set<String> _roomPeers = {};
  final StreamController<Map<String, dynamic>> _carromUpdatedCtrl = StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _carromAimCtrl = StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _carromShotCtrl = StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _gameLobbyCtrl = StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _gameMatchStartedCtrl = StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _gameInviteCtrl = StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _ludoRollCtrl = StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _ludoUpdatedCtrl = StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get carromUpdatedStream => _carromUpdatedCtrl.stream;
  Stream<Map<String, dynamic>> get carromAimStream => _carromAimCtrl.stream;
  Stream<Map<String, dynamic>> get carromShotStream => _carromShotCtrl.stream;
  Stream<Map<String, dynamic>> get gameLobbyUpdatedStream => _gameLobbyCtrl.stream;
  Stream<Map<String, dynamic>> get gameMatchStartedStream => _gameMatchStartedCtrl.stream;
  Stream<Map<String, dynamic>> get gameInviteStream => _gameInviteCtrl.stream;
  Stream<Map<String, dynamic>> get ludoRollStream => _ludoRollCtrl.stream;
  Stream<Map<String, dynamic>> get ludoUpdatedStream => _ludoUpdatedCtrl.stream;

  void emitRaw(String event, Map<String, dynamic> data) {
    _socket?.emit(event, data);
  }
  String _selfUserId = '';
  bool _speakerEnabled = true;
  MediaStream? _localVoiceStream;
  MediaStream? _localScreenStream;
  final RTCVideoRenderer screenRenderer = RTCVideoRenderer();
  final RTCVideoRenderer remoteScreenRenderer = RTCVideoRenderer();
  bool _rendererInitialized = false;
  bool _remoteRendererInitialized = false;
  bool _micMuted = false;

  Future<void> _enqueuePeerOp(String peerId, Future<void> Function() op) {
    final prev = _peerOps[peerId] ?? Future.value();
    final next = prev.then((_) => op()).catchError((e) {
      debugPrint('WebRTC op($peerId) error: $e');
    });
    _peerOps[peerId] = next;
    return next;
  }

  Future<void> setSpeakerEnabled(bool enabled) async {
    _speakerEnabled = enabled;
    try {
      await Helper.setSpeakerphoneOn(enabled);
    } catch (_) {}
  }

  bool get isConnected => _socket?.connected == true;
  bool get isScreenSharing => _localScreenStream != null;
  bool get hasRemoteScreen => remoteScreenRenderer.srcObject != null;

  Future<void> connect(
    String socketOrigin, {
    required SyncCallback onMediaSync,
    required SeatsCallback onSeatsUpdated,
    required ChatCallback onChatMessage,
    required GiftCallback onGift,
    required UnlockCallback onPreviewUnlocked,
    required ApprovalRequestCallback onApprovalRequested,
    AccessUpdateCallback? onAccessUpdated,
    RemoteScreenCallback? onRemoteScreenChanged,
    MapEventCallback? onViewerJoined,
    MapEventCallback? onViewerLeft,
    MapEventCallback? onVisitorsUpdated,
    MapEventCallback? onRolesUpdated,
    MapEventCallback? onRoomSettingsUpdated,
    MapEventCallback? onSeatCountUpdated,
    MapEventCallback? onLikeHeartBurst,
    MapEventCallback? onSeatEmojiBurst,
    MapEventCallback? onSeatAudioUpdated,
    MapEventCallback? onGamingWinTicker,
    MapEventCallback? onVoiceRelayFrame,
    MapEventCallback? onSeatDropped,
    MapEventCallback? onKicked,
    MapEventCallback? onNoticeUpdated,
    MapEventCallback? onFriendOnlineNotice,
    VoidCallback? onReconnect,
  }) async {
    disconnect();

    final connectCompleter = Completer<void>();
    _socket = io.io(
      socketOrigin,
      io.OptionBuilder()
          .setTransports(['websocket', 'polling'])
          .setReconnectionDelay(250)
          .setReconnectionDelayMax(1200)
          .setReconnectionAttempts(999999)
          .enableForceNewConnection()
          .enableAutoConnect()
          .enableReconnection()
          .build(),
    );

    _socket!.on('connect', (_) {
      if (!connectCompleter.isCompleted) {
        connectCompleter.complete();
      } else if (onReconnect != null) {
        onReconnect();
      }
    });

    _socket!.on('connect_error', (_) {
      if (!connectCompleter.isCompleted) connectCompleter.complete();
    });

    _socket!.on('media:sync', (data) {
      if (data is Map) {
        final map = Map<String, dynamic>.from(data);
        onMediaSync(
          Map<String, dynamic>.from(map['media'] as Map),
          map['action']?.toString() ?? 'sync',
          map['actorUserId']?.toString() ?? '',
        );
      }
    });

    _socket!.on('room:seats_updated', (data) {
      if (data is Map && data['seats'] is List) {
        onSeatsUpdated(List<dynamic>.from(data['seats'] as List));
      }
    });

    _socket!.on('seat:audio_updated', (data) {
      if (data is Map && onSeatAudioUpdated != null) {
        onSeatAudioUpdated(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('game:win_ticker', (data) {
      if (data is Map && onGamingWinTicker != null) {
        onGamingWinTicker(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('room:chat_message', (data) {
      if (data is Map) onChatMessage(Map<String, dynamic>.from(data));
    });

    _socket!.on('room:gift', (data) {
      if (data is Map) onGift(Map<String, dynamic>.from(data));
    });

    _socket!.on('room:preview_unlocked', (data) {
      if (data is Map) onPreviewUnlocked(data['reason']?.toString() ?? 'unlocked');
    });

    _socket!.on('room:approval_requested', (data) {
      if (data is Map && data['pendingApprovals'] is List) {
        onApprovalRequested(List<String>.from(data['pendingApprovals'] as List));
      }
    });

    _socket!.on('room:access_updated', (data) {
      if (data is Map && onAccessUpdated != null) {
        onAccessUpdated(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('room:viewer_joined', (data) {
      if (data is Map && data['userId'] != null) {
        final map = Map<String, dynamic>.from(data);
        final peerId = map['userId'].toString();
        _roomPeers.add(peerId);
        if (onViewerJoined != null) onViewerJoined(map);
      }
    });

    _socket!.on('room:like_heart_burst', (data) {
      if (data is Map && onLikeHeartBurst != null) {
        onLikeHeartBurst(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('room:seat_emoji_burst', (data) {
      if (data is Map && onSeatEmojiBurst != null) {
        onSeatEmojiBurst(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('room:viewer_left', (data) {
      if (data is Map && data['userId'] != null) {
        final map = Map<String, dynamic>.from(data);
        final peerId = map['userId'].toString();
        _roomPeers.remove(peerId);
        _peers.remove(peerId)?.close();
        if (onViewerLeft != null) onViewerLeft(map);
      }
    });

    _socket!.on('room:visitors_updated', (data) {
      if (data is Map && onVisitorsUpdated != null) {
        onVisitorsUpdated(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('room:roles_updated', (data) {
      if (data is Map && onRolesUpdated != null) {
        onRolesUpdated(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('room:admins_updated', (data) {
      if (data is Map && onRolesUpdated != null) {
        onRolesUpdated(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('room:settings_updated', (data) {
      if (data is Map && onRoomSettingsUpdated != null) {
        onRoomSettingsUpdated(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('room:seat_count_updated', (data) {
      if (data is Map && onSeatCountUpdated != null) {
        onSeatCountUpdated(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('room:notice_updated', (data) {
      if (data is Map && onNoticeUpdated != null) {
        onNoticeUpdated(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('friend:online_notice', (data) {
      if (data is Map && onFriendOnlineNotice != null) {
        onFriendOnlineNotice(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('carrom:updated', (data) {
      if (data is Map) _carromUpdatedCtrl.add(Map<String, dynamic>.from(data));
    });
    _socket!.on('carrom:aim', (data) {
      if (data is Map) _carromAimCtrl.add(Map<String, dynamic>.from(data));
    });
    _socket!.on('carrom:shot', (data) {
      if (data is Map) _carromShotCtrl.add(Map<String, dynamic>.from(data));
    });
    _socket!.on('game:lobby_updated', (data) {
      if (data is Map) _gameLobbyCtrl.add(Map<String, dynamic>.from(data));
    });
    _socket!.on('game:match_started', (data) {
      if (data is Map) _gameMatchStartedCtrl.add(Map<String, dynamic>.from(data));
    });
    _socket!.on('game:invite_received', (data) {
      if (data is Map) _gameInviteCtrl.add(Map<String, dynamic>.from(data));
    });
    _socket!.on('ludo:roll', (data) {
      if (data is Map) _ludoRollCtrl.add(Map<String, dynamic>.from(data));
    });
    _socket!.on('ludo:updated', (data) {
      if (data is Map) _ludoUpdatedCtrl.add(Map<String, dynamic>.from(data));
    });

    _socket!.on('screen:share_started', (data) {
      if (data is Map && onRemoteScreenChanged != null) {
        onRemoteScreenChanged(true, data['label']?.toString());
      }
    });

    _socket!.on('screen:share_stopped', (_) {
      remoteScreenRenderer.srcObject = null;
      if (onRemoteScreenChanged != null) {
        onRemoteScreenChanged(false, null);
      }
    });

    _socket!.on('webrtc:offer', (data) async {
      if (data is Map) await _handleOffer(Map<String, dynamic>.from(data));
    });

    _socket!.on('webrtc:answer', (data) async {
      if (data is Map) await _handleAnswer(Map<String, dynamic>.from(data));
    });

    _socket!.on('webrtc:ice-candidate', (data) async {
      if (data is Map) await _handleIce(Map<String, dynamic>.from(data));
    });

    _socket!.on('voice:relay_frame', (data) {
      if (data is Map && onVoiceRelayFrame != null) {
        onVoiceRelayFrame(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('seat:dropped', (data) {
      if (data is Map && onSeatDropped != null) {
        onSeatDropped(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('room:kicked', (data) {
      if (data is Map && onKicked != null) {
        onKicked(Map<String, dynamic>.from(data));
      }
    });

    _socket!.connect();
    await connectCompleter.future.timeout(const Duration(seconds: 6), onTimeout: () {});
  }

  Future<void> measureClockOffset() async {
    if (!isConnected) return;
    final t0 = DateTime.now().millisecondsSinceEpoch;
    final completer = Completer<void>();
    _socket!.emitWithAck('sync:ping', {'clientSentAtMs': t0}, ack: (resp) {
      if (resp is Map) {
        final t1 = DateTime.now().millisecondsSinceEpoch;
        lastRttMs = (t1 - t0).clamp(0, 10000);
        final serverTime = (resp['serverTimeMs'] as num).toInt();
        clockOffsetMs = serverTime - (t0 + lastRttMs ~/ 2);
      }
      if (!completer.isCompleted) completer.complete();
    });
    await completer.future.timeout(const Duration(seconds: 2), onTimeout: () {});
  }

  int computeTargetPositionMs(Map<String, dynamic> media) {
    final basePos = (media['positionMs'] as num?)?.toInt() ?? 0;
    final isPlaying = media['isPlaying'] == true;
    if (!isPlaying) return basePos;
    final anchor = (media['anchorServerTimeMs'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch;
    final rate = (media['playbackRate'] as num?)?.toDouble() ?? 1.0;
    final estimatedServerNow = DateTime.now().millisecondsSinceEpoch + clockOffsetMs;
    final elapsed = ((estimatedServerNow - anchor) * rate).round();
    return (basePos + elapsed).clamp(0, (media['durationMs'] as num?)?.toInt() ?? 99999999);
  }

  Future<Map<String, dynamic>?> emitWithAck(String event, Map<String, dynamic> payload) async {
    if (!isConnected) {
      try {
        _socket?.connect();
      } catch (_) {}
      for (var i = 0; i < 40 && !isConnected; i++) {
        await Future.delayed(const Duration(milliseconds: 200));
      }
      if (!isConnected) return null;
    }
    final completer = Completer<Map<String, dynamic>?>();
    _socket!.emitWithAck(event, payload, ack: (resp) {
      final raw = (resp is List && resp.isNotEmpty) ? resp.first : resp;
      if (!completer.isCompleted) {
        completer.complete(raw is Map ? Map<String, dynamic>.from(raw) : null);
      }
    });
    return completer.future.timeout(const Duration(seconds: 12), onTimeout: () => null);
  }

  String _optimizeVoiceSdp(String sdp) {
    // Low-data wideband voice: Opus 18 kbps VBR + Discontinuous Transmission (near-0 bytes during silence)
    final lines = sdp.split('\r\n');
    final out = <String>[];
    for (final line in lines) {
      if (line.startsWith('a=fmtp:') && line.contains('minptime=')) {
        var patched = line;
        if (!patched.contains('usedtx=')) patched = '$patched;usedtx=1';
        if (!patched.contains('cbr=')) patched = '$patched;cbr=0';
        if (!patched.contains('stereo=')) patched = '$patched;stereo=0';
        if (!patched.contains('maxplaybackrate=')) patched = '$patched;maxplaybackrate=16000';
        if (!patched.contains('maxaveragebitrate=')) patched = '$patched;maxaveragebitrate=18000';
        out.add(patched);
      } else {
        out.add(line);
      }
    }
    return out.join('\r\n');
  }

  int _voiceRelaySeq = 0;

  void emitVoiceRelayFrame(String roomId, String userId, String data) {
    if (!isConnected || roomId.isEmpty || data.isEmpty) return;
    _socket!.emit('voice:relay_frame', {
      'roomId': roomId,
      'userId': userId,
      'seq': _voiceRelaySeq++,
      'codec': 'adpcm16k',
      'data': data,
    });
  }

  // --- WebRTC P2P HD Voice (Audio-Only, Ultra-Low Data, completely isolated from Movie VideoPlayer) ---
  Future<bool> initLocalVoiceTrack({bool speakerOn = true}) async {
    _speakerEnabled = speakerOn;
    if (_localVoiceStream != null) {
      final existing = _localVoiceStream!.getAudioTracks();
      if (existing.isNotEmpty) {
        existing.first.enabled = !_micMuted;
        try {
          await Helper.setSpeakerphoneOn(speakerOn);
        } catch (_) {}
        return true;
      }
      await _localVoiceStream?.dispose();
      _localVoiceStream = null;
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await Helper.setAndroidAudioConfiguration(
          AndroidAudioConfiguration(
            manageAudioFocus: true,
            androidAudioMode: AndroidAudioMode.inCommunication,
            androidAudioStreamType: AndroidAudioStreamType.voiceCall,
            forceHandleAudioRouting: true,
          ),
        );
      } catch (_) {}
    }
    try {
      _localVoiceStream = await navigator.mediaDevices.getUserMedia({
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
        },
        'video': false,
      });
      await Helper.setSpeakerphoneOn(speakerOn);
      setMicMuted(_micMuted);
      return (_localVoiceStream?.getAudioTracks() ?? []).isNotEmpty;
    } catch (e) {
      try {
        _localVoiceStream = await navigator.mediaDevices.getUserMedia({'audio': true, 'video': false});
        await Helper.setSpeakerphoneOn(speakerOn);
        setMicMuted(_micMuted);
        return (_localVoiceStream?.getAudioTracks() ?? []).isNotEmpty;
      } catch (e2) {
        debugPrint('WebRTC mic init fallback: $e / $e2');
        return false;
      }
    }
  }

  Future<void> releaseMicHardware() async {
    _micMuted = true;
    for (final entry in _peers.entries) {
      final peerId = entry.key;
      final pc = entry.value;
      await _enqueuePeerOp(peerId, () async {
        try {
          final transceivers = await pc.getTransceivers();
          for (final t in transceivers) {
            if (t.sender.track?.kind == 'audio') {
              await t.sender.replaceTrack(null);
            }
          }
          final senders = await pc.getSenders();
          for (final sender in senders) {
            if (sender.track?.kind == 'audio') {
              await sender.replaceTrack(null);
            }
          }
        } catch (_) {}
      });
    }
    try {
      for (final track in _localVoiceStream?.getAudioTracks() ?? <MediaStreamTrack>[]) {
        await track.stop();
      }
      await _localVoiceStream?.dispose();
    } catch (_) {}
    _localVoiceStream = null;
  }

  Future<bool> resumeMicHardware(String roomId, {bool speakerOn = true}) async {
    _micMuted = false;
    _speakerEnabled = speakerOn;
    final hasMic = await initLocalVoiceTrack(speakerOn: speakerOn);
    final tracks = _localVoiceStream?.getAudioTracks() ?? <MediaStreamTrack>[];
    if (!hasMic || tracks.isEmpty) return false;
    final audioTrack = tracks.first;
    audioTrack.enabled = true;
    for (final entry in _peers.entries) {
      final peerId = entry.key;
      final pc = entry.value;
      await _enqueuePeerOp(peerId, () async {
        try {
          final transceivers = await pc.getTransceivers();
          RTCRtpTransceiver? audioTr;
          for (final t in transceivers) {
            if (t.sender.track?.kind == 'audio' || t.receiver.track?.kind == 'audio') {
              audioTr = t;
              break;
            }
          }
          if (audioTr == null && transceivers.isNotEmpty) {
            audioTr = transceivers.first;
          }
          if (audioTr != null) {
            try {
              await audioTr.setDirection(TransceiverDirection.SendRecv);
            } catch (_) {}
            await audioTr.sender.replaceTrack(audioTrack);
          } else {
            await pc.addTrack(audioTrack, _localVoiceStream!);
          }
          if (pc.signalingState == RTCSignalingState.RTCSignalingStateStable) {
            await _sendOfferForPeer(pc, peerId, roomId);
          } else {
            Future.delayed(const Duration(milliseconds: 450), () {
              final p = _peers[peerId];
              if (p != null && !_micMuted && p.signalingState == RTCSignalingState.RTCSignalingStateStable) {
                _enqueuePeerOp(peerId, () => _sendOfferForPeer(p, peerId, roomId));
              }
            });
          }
        } catch (e) {
          debugPrint('resumeMicHardware($peerId) error: $e');
        }
      });
    }
    return true;
  }

  void setMicMuted(bool muted) {
    _micMuted = muted;
    final tracks = _localVoiceStream?.getAudioTracks() ?? [];
    for (final track in tracks) {
      track.enabled = !muted;
    }
  }

  Future<void> syncSeatVoicePeers(String myUserId, String roomId, List<dynamic> seatedUserIds) async {
    _selfUserId = myUserId;
    final activeIds = seatedUserIds.map((e) => e.toString()).where((id) => id.isNotEmpty).toSet();
    _roomPeers
      ..clear()
      ..addAll(activeIds);
    final staleIds = _peers.keys.where((k) => !activeIds.contains(k)).toList();
    for (final stale in staleIds) {
      _pendingIce.remove(stale);
      await _peers.remove(stale)?.close();
    }
    final iAmSeated = activeIds.contains(myUserId);
    for (final peerId in activeIds) {
      if (peerId == myUserId) continue;
      await _enqueuePeerOp(peerId, () async {
        final existing = _peers[peerId];
        if (existing != null) {
          final st = existing.iceConnectionState;
          if (st == RTCIceConnectionState.RTCIceConnectionStateFailed ||
              st == RTCIceConnectionState.RTCIceConnectionStateClosed) {
            _peers.remove(peerId);
            await existing.close();
          } else {
            return;
          }
        }
        // Polite tie-breaker avoids glare; schedule 1.5s safety initiation so 2-way voice never stalls
        if (myUserId.compareTo(peerId) < 0 || !iAmSeated) {
          await _callPeerInternal(peerId, roomId, callerIsSeated: iAmSeated);
        } else {
          Future.delayed(const Duration(milliseconds: 1500), () {
            if (_roomPeers.contains(peerId) && !_peers.containsKey(peerId)) {
              callPeer(peerId, roomId, callerIsSeated: iAmSeated);
            }
          });
        }
      });
    }
  }

  Future<RTCPeerConnection> _getOrCreatePeer(String remoteUserId, String roomId) async {
    if (_peers.containsKey(remoteUserId)) return _peers[remoteUserId]!;
    final pc = await createPeerConnection({
      'iceServers': [
        {'urls': 'stun:stun.l.google.com:19302'},
        {'urls': 'stun:stun1.l.google.com:19302'},
        {'urls': 'stun:stun2.l.google.com:19302'},
        {'urls': 'stun:stun.cloudflare.com:3478'},
      ],
      'sdpSemantics': 'unified-plan',
      'iceCandidatePoolSize': 4,
    });

    if (_localVoiceStream != null && !_micMuted && _localVoiceStream!.getAudioTracks().isNotEmpty) {
      for (final track in _localVoiceStream!.getAudioTracks()) {
        await pc.addTrack(track, _localVoiceStream!);
      }
    } else {
      await pc.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.SendRecv),
      );
    }

    pc.onTrack = (event) async {
      if (event.track.kind == 'video' && event.streams.isNotEmpty) {
        if (!_remoteRendererInitialized) {
          await remoteScreenRenderer.initialize();
          _remoteRendererInitialized = true;
        }
        remoteScreenRenderer.srcObject = event.streams.first;
      } else if (event.track.kind == 'audio') {
        event.track.enabled = true;
        try {
          await Helper.setSpeakerphoneOn(_speakerEnabled);
        } catch (_) {}
      }
    };

    pc.onAddStream = (stream) async {
      for (final track in stream.getAudioTracks()) {
        track.enabled = true;
      }
      try {
        await Helper.setSpeakerphoneOn(_speakerEnabled);
      } catch (_) {}
    };

    pc.onIceCandidate = (candidate) {
      if ((candidate.candidate ?? '').isEmpty) return;
      _socket?.emit('webrtc:ice-candidate', {
        'targetUserId': remoteUserId,
        'roomId': roomId,
        'candidate': candidate.toMap(),
      });
    };

    pc.onIceConnectionState = (state) async {
      if (state == RTCIceConnectionState.RTCIceConnectionStateConnected ||
          state == RTCIceConnectionState.RTCIceConnectionStateCompleted) {
        try {
          await Helper.setSpeakerphoneOn(_speakerEnabled);
        } catch (_) {}
      } else if (state == RTCIceConnectionState.RTCIceConnectionStateFailed) {
        _enqueuePeerOp(remoteUserId, () async {
          try {
            await pc.restartIce();
            await _sendOfferForPeer(pc, remoteUserId, roomId);
          } catch (_) {}
        });
      }
    };

    _peers[remoteUserId] = pc;
    return pc;
  }

  Future<void> _sendOfferForPeer(RTCPeerConnection pc, String remoteUserId, String roomId) async {
    _makingOffer.add(remoteUserId);
    try {
      final offer = await pc.createOffer({
        'mandatory': {'OfferToReceiveAudio': true, 'OfferToReceiveVideo': false},
        'optional': [],
      });
      if (pc.signalingState != RTCSignalingState.RTCSignalingStateStable) return;
      final optOffer = RTCSessionDescription(_optimizeVoiceSdp(offer.sdp ?? ''), offer.type);
      await pc.setLocalDescription(optOffer);
      _socket?.emit('webrtc:offer', {
        'targetUserId': remoteUserId,
        'roomId': roomId,
        'sdp': (await pc.getLocalDescription())?.toMap() ?? optOffer.toMap(),
      });
    } finally {
      _makingOffer.remove(remoteUserId);
    }
  }

  Future<void> _callPeerInternal(String remoteUserId, String roomId, {bool callerIsSeated = true}) async {
    if (callerIsSeated && !_micMuted) {
      await initLocalVoiceTrack(speakerOn: _speakerEnabled);
    }
    final pc = await _getOrCreatePeer(remoteUserId, roomId);
    await _sendOfferForPeer(pc, remoteUserId, roomId);
  }

  Future<void> callPeer(String remoteUserId, String roomId, {bool callerIsSeated = true}) async {
    await _enqueuePeerOp(remoteUserId, () => _callPeerInternal(remoteUserId, roomId, callerIsSeated: callerIsSeated));
  }

  Future<void> _drainPendingIce(String remoteUserId, RTCPeerConnection pc) async {
    final queue = _pendingIce.remove(remoteUserId);
    if (queue == null || queue.isEmpty) return;
    for (final c in queue) {
      try {
        await pc.addCandidate(c);
      } catch (_) {}
    }
  }

  Future<void> _handleOffer(Map<String, dynamic> data) async {
    final fromUser = data['fromUserId']?.toString();
    final roomId = data['roomId']?.toString() ?? '';
    final sdpMap = data['sdp'] as Map?;
    if (fromUser == null || sdpMap == null) return;

    await _enqueuePeerOp(fromUser, () async {
      final pc = await _getOrCreatePeer(fromUser, roomId);
      final polite = _selfUserId.compareTo(fromUser) > 0;
      final offerCollision = _makingOffer.contains(fromUser) ||
          (pc.signalingState != null && pc.signalingState != RTCSignalingState.RTCSignalingStateStable);
      if (!polite && offerCollision) {
        _ignoreOffer.add(fromUser);
        return;
      }
      _ignoreOffer.remove(fromUser);
      if (offerCollision && pc.signalingState != RTCSignalingState.RTCSignalingStateStable) {
        try {
          await pc.setLocalDescription(RTCSessionDescription('', 'rollback'));
        } catch (_) {}
      }

      await pc.setRemoteDescription(
        RTCSessionDescription(sdpMap['sdp']?.toString(), sdpMap['type']?.toString()),
      );
      await _drainPendingIce(fromUser, pc);

      if (!_micMuted && (_localVoiceStream == null || _localVoiceStream!.getAudioTracks().isEmpty)) {
        await initLocalVoiceTrack(speakerOn: _speakerEnabled);
      }

      if (_localVoiceStream != null && !_micMuted && _localVoiceStream!.getAudioTracks().isNotEmpty) {
        final audioTrack = _localVoiceStream!.getAudioTracks().first;
        final transceivers = await pc.getTransceivers();
        RTCRtpTransceiver? audioTr;
        for (final t in transceivers) {
          if (t.sender.track?.kind == 'audio' || t.receiver.track?.kind == 'audio') {
            audioTr = t;
            break;
          }
        }
        if (audioTr == null && transceivers.isNotEmpty) {
          audioTr = transceivers.first;
        }
        if (audioTr != null) {
          try {
            await audioTr.setDirection(TransceiverDirection.SendRecv);
          } catch (_) {}
          await audioTr.sender.replaceTrack(audioTrack);
        } else {
          await pc.addTrack(audioTrack, _localVoiceStream!);
        }
      }

      final answer = await pc.createAnswer({
        'mandatory': {'OfferToReceiveAudio': true, 'OfferToReceiveVideo': false},
        'optional': [],
      });
      final optAnswer = RTCSessionDescription(_optimizeVoiceSdp(answer.sdp ?? ''), answer.type);
      await pc.setLocalDescription(optAnswer);
      try {
        await Helper.setSpeakerphoneOn(_speakerEnabled);
      } catch (_) {}
      _socket?.emit('webrtc:answer', {
        'targetUserId': fromUser,
        'roomId': roomId,
        'sdp': optAnswer.toMap(),
      });
    });
  }

  Future<void> _handleAnswer(Map<String, dynamic> data) async {
    final fromUser = data['fromUserId']?.toString();
    final sdpMap = data['sdp'] as Map?;
    if (fromUser == null || sdpMap == null) return;
    await _enqueuePeerOp(fromUser, () async {
      final pc = _peers[fromUser];
      if (pc == null) return;
      if (pc.signalingState != RTCSignalingState.RTCSignalingStateHaveLocalOffer) return;
      await pc.setRemoteDescription(
        RTCSessionDescription(sdpMap['sdp']?.toString(), sdpMap['type']?.toString()),
      );
      await _drainPendingIce(fromUser, pc);
    });
  }

  Future<void> _handleIce(Map<String, dynamic> data) async {
    final fromUser = data['fromUserId']?.toString();
    final cand = data['candidate'] as Map?;
    if (fromUser == null || cand == null) return;
    if (_ignoreOffer.contains(fromUser)) return;
    final ice = RTCIceCandidate(
      cand['candidate']?.toString(),
      cand['sdpMid']?.toString(),
      (cand['sdpMLineIndex'] as num?)?.toInt(),
    );
    await _enqueuePeerOp(fromUser, () async {
      final pc = _peers[fromUser];
      if (pc == null || (await pc.getRemoteDescription()) == null) {
        _pendingIce.putIfAbsent(fromUser, () => []).add(ice);
        return;
      }
      try {
        await pc.addCandidate(ice);
      } catch (_) {}
    });
  }

  Future<bool> startScreenShare(String roomId, String userId) async {
    try {
      if (!_rendererInitialized) {
        await screenRenderer.initialize();
        _rendererInitialized = true;
      }
      _localScreenStream = await navigator.mediaDevices.getDisplayMedia({
        'video': true,
        'audio': true,
      });
      screenRenderer.srcObject = _localScreenStream;
      for (final peerId in _roomPeers) {
        await callPeer(peerId, roomId);
      }
      for (final entry in _peers.entries) {
        for (final track in _localScreenStream!.getTracks()) {
          await entry.value.addTrack(track, _localScreenStream!);
        }
        final offer = await entry.value.createOffer();
        await entry.value.setLocalDescription(offer);
        _socket?.emit('webrtc:offer', {
          'targetUserId': entry.key,
          'roomId': roomId,
          'sdp': offer.toMap(),
        });
      }
      await emitWithAck('screen:share_start', {
        'roomId': roomId,
        'userId': userId,
        'label': 'Display Share Active',
      });
      return true;
    } catch (e) {
      debugPrint('Screen share fallback: $e');
      return false;
    }
  }

  Future<void> stopScreenShare(String roomId, String userId) async {
    try {
      for (final track in _localScreenStream?.getTracks() ?? <MediaStreamTrack>[]) {
        await track.stop();
      }
      await _localScreenStream?.dispose();
    } catch (_) {}
    _localScreenStream = null;
    screenRenderer.srcObject = null;
    await emitWithAck('screen:share_stop', {'roomId': roomId, 'userId': userId});
  }

  Future<void> disposeVoice() async {
    for (final pc in _peers.values) {
      await pc.close();
    }
    _peers.clear();
    await _localVoiceStream?.dispose();
    _localVoiceStream = null;
    await _localScreenStream?.dispose();
    _localScreenStream = null;
    if (_rendererInitialized) {
      await screenRenderer.dispose();
      _rendererInitialized = false;
    }
    if (_remoteRendererInitialized) {
      await remoteScreenRenderer.dispose();
      _remoteRendererInitialized = false;
    }
  }

  void disconnect() {
    _socket?.dispose();
    _socket = null;
  }
}
