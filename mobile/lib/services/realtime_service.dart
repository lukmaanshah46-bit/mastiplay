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
  final Set<String> _roomPeers = {};
  MediaStream? _localVoiceStream;
  MediaStream? _localScreenStream;
  final RTCVideoRenderer screenRenderer = RTCVideoRenderer();
  final RTCVideoRenderer remoteScreenRenderer = RTCVideoRenderer();
  bool _rendererInitialized = false;
  bool _remoteRendererInitialized = false;
  bool _micMuted = false;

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
    MapEventCallback? onLikeHeartBurst,
    MapEventCallback? onSeatEmojiBurst,
  }) async {
    disconnect();

    _socket = io.io(
      socketOrigin,
      io.OptionBuilder()
          .setTransports(['websocket', 'polling'])
          .enableAutoConnect()
          .enableReconnection()
          .build(),
    );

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
      // Handled via room snapshot / listener refresh if needed
      debugPrint('Seat audio updated: $data');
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
        final peerId = data['userId'].toString();
        _roomPeers.remove(peerId);
        _peers.remove(peerId)?.close();
      }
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

    _socket!.connect();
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
    if (!isConnected) return null;
    final completer = Completer<Map<String, dynamic>?>();
    _socket!.emitWithAck(event, payload, ack: (resp) {
      if (!completer.isCompleted) {
        completer.complete(resp is Map ? Map<String, dynamic>.from(resp) : null);
      }
    });
    return completer.future.timeout(const Duration(seconds: 4), onTimeout: () => null);
  }

  // --- WebRTC P2P HD Voice (Audio-Only, completely isolated from Movie VideoPlayer) ---
  Future<void> initLocalVoiceTrack() async {
    if (_localVoiceStream != null) return;
    try {
      _localVoiceStream = await navigator.mediaDevices.getUserMedia({
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
        },
        'video': false,
      });
      setMicMuted(_micMuted);
    } catch (e) {
      debugPrint('WebRTC mic init fallback: $e');
    }
  }

  void setMicMuted(bool muted) {
    _micMuted = muted;
    final tracks = _localVoiceStream?.getAudioTracks() ?? [];
    for (final track in tracks) {
      track.enabled = !muted;
    }
  }

  Future<void> syncSeatVoicePeers(String myUserId, String roomId, List<dynamic> seatedUserIds) async {
    if (_localVoiceStream == null) return;
    for (final rawId in seatedUserIds) {
      final peerId = rawId.toString();
      if (peerId.isEmpty || peerId == myUserId || _peers.containsKey(peerId)) continue;
      if (myUserId.compareTo(peerId) < 0) {
        await callPeer(peerId, roomId);
      }
    }
  }

  Future<RTCPeerConnection> _getOrCreatePeer(String remoteUserId, String roomId) async {
    if (_peers.containsKey(remoteUserId)) return _peers[remoteUserId]!;
    final pc = await createPeerConnection({
      'iceServers': [
        {'urls': 'stun:stun.l.google.com:19302'},
      ]
    });

    if (_localVoiceStream != null) {
      for (final track in _localVoiceStream!.getAudioTracks()) {
        await pc.addTrack(track, _localVoiceStream!);
      }
    }

    pc.onTrack = (event) async {
      if (event.track.kind == 'video' && event.streams.isNotEmpty) {
        if (!_remoteRendererInitialized) {
          await remoteScreenRenderer.initialize();
          _remoteRendererInitialized = true;
        }
        remoteScreenRenderer.srcObject = event.streams.first;
      }
    };

    pc.onIceCandidate = (candidate) {
      _socket?.emit('webrtc:ice-candidate', {
        'targetUserId': remoteUserId,
        'roomId': roomId,
        'candidate': candidate.toMap(),
      });
    };

    _peers[remoteUserId] = pc;
    return pc;
  }

  Future<void> callPeer(String remoteUserId, String roomId) async {
    await initLocalVoiceTrack();
    final pc = await _getOrCreatePeer(remoteUserId, roomId);
    final offer = await pc.createOffer();
    await pc.setLocalDescription(offer);
    _socket?.emit('webrtc:offer', {
      'targetUserId': remoteUserId,
      'roomId': roomId,
      'sdp': offer.toMap(),
    });
  }

  Future<void> _handleOffer(Map<String, dynamic> data) async {
    final fromUser = data['fromUserId']?.toString();
    final roomId = data['roomId']?.toString() ?? '';
    final sdpMap = data['sdp'] as Map?;
    if (fromUser == null || sdpMap == null) return;

    await initLocalVoiceTrack();
    final pc = await _getOrCreatePeer(fromUser, roomId);
    await pc.setRemoteDescription(
      RTCSessionDescription(sdpMap['sdp']?.toString(), sdpMap['type']?.toString()),
    );
    final answer = await pc.createAnswer();
    await pc.setLocalDescription(answer);
    _socket?.emit('webrtc:answer', {
      'targetUserId': fromUser,
      'roomId': roomId,
      'sdp': answer.toMap(),
    });
  }

  Future<void> _handleAnswer(Map<String, dynamic> data) async {
    final fromUser = data['fromUserId']?.toString();
    final sdpMap = data['sdp'] as Map?;
    if (fromUser == null || sdpMap == null) return;
    final pc = _peers[fromUser];
    if (pc != null) {
      await pc.setRemoteDescription(
        RTCSessionDescription(sdpMap['sdp']?.toString(), sdpMap['type']?.toString()),
      );
    }
  }

  Future<void> _handleIce(Map<String, dynamic> data) async {
    final fromUser = data['fromUserId']?.toString();
    final cand = data['candidate'] as Map?;
    if (fromUser == null || cand == null) return;
    final pc = _peers[fromUser];
    if (pc != null) {
      await pc.addCandidate(
        RTCIceCandidate(
          cand['candidate']?.toString(),
          cand['sdpMid']?.toString(),
          (cand['sdpMLineIndex'] as num?)?.toInt(),
        ),
      );
    }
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
