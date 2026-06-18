import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'signaling_service.dart';

enum CallState { idle, ringing, connecting, active, ended, declined, failed }

/// Per-call instance. Create a new one for each call.
class WebRtcCallService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  MediaStream? _remoteStream;

  // Renderers assigned by CallScreen
  RTCVideoRenderer? localRenderer;
  RTCVideoRenderer? remoteRenderer;

  final _stateController = StreamController<CallState>.broadcast();
  Stream<CallState> get callStateStream => _stateController.stream;

  CallState _state = CallState.idle;
  CallState get currentState => _state;

  String? _callId;
  bool _isOffer = false;
  bool _isHungUp = false;
  bool _remoteDescSet = false;
  final List<RTCIceCandidate> _pendingCandidates = [];
  DateTime? _callStartTime; // set when call becomes active

  StreamSubscription? _callDocSub;

  // ─── State ──────────────────────────────────────────────────────────────────

  void _emit(CallState state) {
    if (_isHungUp && state != CallState.ended) return;
    _state = state;
    if (state == CallState.active && _callStartTime == null) {
      _callStartTime = DateTime.now(); // start the call clock
    }
    if (!_stateController.isClosed) _stateController.add(state);
  }

  // ─── Start Call (Caller) ────────────────────────────────────────────────────

  Future<String> startCall({
    required String callerId,
    required String calleeId,
    required String chatId,
    required bool isVideo,
  }) async {
    _isOffer = true;
    _emit(CallState.ringing);

    final callRef = _db.collection('calls').doc();
    _callId = callRef.id;

    await callRef.set({
      'callerId': callerId,
      'calleeId': calleeId,
      'chatId': chatId,
      'type': isVideo ? 'video' : 'audio',
      'status': 'ringing',
      'offer': null,
      'answer': null,
      'iceCandidates_caller': [],
      'iceCandidates_callee': [],
      'createdAt': FieldValue.serverTimestamp(),
    });

    _peerConnection = await _createPeerConnection(isVideo: isVideo);
    _localStream = await _getUserMedia(isVideo: isVideo);
    _attachLocalStream();
    _addTracks();

    final offer = await _peerConnection!.createOffer({
      'offerToReceiveAudio': 1,
      'offerToReceiveVideo': isVideo ? 1 : 0,
    });
    await _peerConnection!.setLocalDescription(offer);

    await callRef.update({
      'offer': {'sdp': offer.sdp, 'type': offer.type},
    });

    _startDocListener();
    return _callId!;
  }

  // ─── Answer Call (Callee) ────────────────────────────────────────────────────

  Future<void> answerCall({
    required String callId,
    required bool isVideo,
  }) async {
    _isOffer = false;
    _callId = callId;
    _emit(CallState.connecting);

    final callRef = _db.collection('calls').doc(callId);
    final snap = await callRef.get();
    if (!snap.exists) { _emit(CallState.failed); return; }

    final data = snap.data() as Map<String, dynamic>;
    final status = data['status'] as String?;
    if (status == 'ended' || status == 'declined') {
      _emit(CallState.ended);
      return;
    }

    _peerConnection = await _createPeerConnection(isVideo: isVideo);
    _localStream = await _getUserMedia(isVideo: isVideo);
    _attachLocalStream();
    _addTracks();

    final offerData = data['offer'] as Map<String, dynamic>;
    await _peerConnection!.setRemoteDescription(
      RTCSessionDescription(offerData['sdp'], offerData['type']),
    );
    _remoteDescSet = true;

    for (final c in _pendingCandidates) {
      await _peerConnection!.addCandidate(c);
    }
    _pendingCandidates.clear();

    final existingCallerCands = List<dynamic>.from(data['iceCandidates_caller'] ?? []);
    for (final c in existingCallerCands) {
      try {
        await _peerConnection!.addCandidate(
          RTCIceCandidate(c['candidate'], c['sdpMid'], c['sdpMLineIndex']),
        );
      } catch (_) {}
    }

    final answer = await _peerConnection!.createAnswer();
    await _peerConnection!.setLocalDescription(answer);

    await callRef.update({
      'answer': {'sdp': answer.sdp, 'type': answer.type},
      'status': 'connecting',
    });

    _startDocListener();
  }

  // ─── Unified Firestore Listener ──────────────────────────────────────────────

  void _startDocListener() {
    if (_callId == null) return;
    final remoteField = _isOffer ? 'iceCandidates_callee' : 'iceCandidates_caller';
    final processedKeys = <String>{};

    _callDocSub = _db.collection('calls').doc(_callId).snapshots().listen(
      (snap) async {
        if (!snap.exists || _isHungUp) return;
        final data = snap.data() as Map<String, dynamic>;
        final status = data['status'] as String? ?? '';

        // ── Remote ended / declined ──────────────────────────────────────────
        if (status == 'ended' || status == 'declined') {
          _isHungUp = true;            // prevent re-entry
          _callDocSub?.cancel();       // stop listening
          _callDocSub = null;
          _emit(CallState.ended);      // notify CallScreen
          // DO NOT clean up resources here — CallScreen.dispose() will call hangUp()
          return;
        }

        // ── Active ─────────────────────────────────────────────────────────
        if (status == 'active' && _state != CallState.active) {
          _emit(CallState.active);
        }

        // ── Caller: process answer ───────────────────────────────────────────
        if (_isOffer && data['answer'] != null && !_remoteDescSet) {
          final sigState = await _peerConnection?.getSignalingState();
          if (sigState == RTCSignalingState.RTCSignalingStateHaveLocalOffer) {
            try {
              final ans = data['answer'] as Map<String, dynamic>;
              await _peerConnection!.setRemoteDescription(
                RTCSessionDescription(ans['sdp'], ans['type']),
              );
              _remoteDescSet = true;
              _emit(CallState.connecting);

              // Drain callee candidates stored so far
              final calleeCands = List<dynamic>.from(data['iceCandidates_callee'] ?? []);
              for (final c in calleeCands) {
                final key = '${c['candidate']}';
                if (processedKeys.contains(key)) continue;
                processedKeys.add(key);
                try {
                  await _peerConnection!.addCandidate(
                    RTCIceCandidate(c['candidate'], c['sdpMid'], c['sdpMLineIndex']),
                  );
                } catch (_) {}
              }
            } catch (_) {}
          }
        }

        // ── New ICE candidates from remote ───────────────────────────────────
        final remoteCands = List<dynamic>.from(data[remoteField] ?? []);
        for (final c in remoteCands) {
          final key = '${c['candidate']}';
          if (processedKeys.contains(key)) continue;
          processedKeys.add(key);
          final candidate = RTCIceCandidate(
            c['candidate'], c['sdpMid'], c['sdpMLineIndex'],
          );
          if (_remoteDescSet) {
            try { await _peerConnection?.addCandidate(candidate); } catch (_) {}
          } else {
            _pendingCandidates.add(candidate);
          }
        }
      },
      onError: (_) => _emit(CallState.failed),
    );
  }

  // ─── Peer Connection ────────────────────────────────────────────────────────

  Future<RTCPeerConnection> _createPeerConnection({required bool isVideo}) async {
    final config = await SignalingService().getRtcConfiguration();
    final pc = await createPeerConnection(config);

    pc.onIceCandidate = (candidate) async {
      if (_callId == null || (candidate.candidate ?? '').isEmpty) return;
      final field = _isOffer ? 'iceCandidates_caller' : 'iceCandidates_callee';
      try {
        await _db.collection('calls').doc(_callId).update({
          field: FieldValue.arrayUnion([{
            'candidate': candidate.candidate,
            'sdpMid': candidate.sdpMid,
            'sdpMLineIndex': candidate.sdpMLineIndex,
          }]),
        });
      } catch (_) {}
    };

    pc.onIceConnectionState = (state) {
      if (_isHungUp) return;
      if (state == RTCIceConnectionState.RTCIceConnectionStateConnected ||
          state == RTCIceConnectionState.RTCIceConnectionStateCompleted) {
        _emit(CallState.active);
        if (_callId != null) {
          _db.collection('calls').doc(_callId)
              .update({'status': 'active'}).catchError((_) {});
        }
      } else if (state == RTCIceConnectionState.RTCIceConnectionStateFailed) {
        _emit(CallState.failed);
      }
    };

    pc.onConnectionState = (state) {
      if (_isHungUp) return;
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _emit(CallState.active);
      } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        _emit(CallState.failed);
      }
    };

    pc.onTrack = (event) {
      if (event.streams.isNotEmpty) {
        _remoteStream = event.streams[0];
        remoteRenderer?.srcObject = _remoteStream;
      }
    };

    return pc;
  }

  Future<MediaStream> _getUserMedia({required bool isVideo}) async {
    return await navigator.mediaDevices.getUserMedia({
      'audio': {
        'echoCancellation': true,
        'noiseSuppression': true,
        'autoGainControl': true,
      },
      'video': isVideo
          ? {'facingMode': 'user', 'width': {'ideal': 1280}, 'height': {'ideal': 720}}
          : false,
    });
  }

  void _attachLocalStream() {
    if (localRenderer != null && _localStream != null) {
      localRenderer!.srcObject = _localStream;
    }
  }

  void _addTracks() {
    if (_peerConnection == null || _localStream == null) return;
    for (final track in _localStream!.getTracks()) {
      _peerConnection!.addTrack(track, _localStream!);
    }
  }

  // ─── Controls ───────────────────────────────────────────────────────────────

  bool _isMuted = false;
  bool _isCameraOff = false;
  bool _isSpeakerOn = true;

  bool get isMuted => _isMuted;
  bool get isCameraOff => _isCameraOff;
  bool get isSpeakerOn => _isSpeakerOn;

  void toggleMute() {
    _isMuted = !_isMuted;
    _localStream?.getAudioTracks().forEach((t) => t.enabled = !_isMuted);
  }

  void toggleCamera() {
    _isCameraOff = !_isCameraOff;
    _localStream?.getVideoTracks().forEach((t) => t.enabled = !_isCameraOff);
  }

  Future<void> switchCamera() async {
    final track = _localStream?.getVideoTracks().firstOrNull;
    if (track != null) await Helper.switchCamera(track);
  }

  Future<void> toggleSpeaker() async {
    _isSpeakerOn = !_isSpeakerOn;
    await Helper.setSpeakerphoneOn(_isSpeakerOn);
  }

  // ─── Hang Up — IDEMPOTENT ────────────────────────────────────────────────────

  Future<void> hangUp() async {
    if (_isHungUp) return;
    _isHungUp = true;

    // Stop listening first
    _callDocSub?.cancel();
    _callDocSub = null;

    // Compute duration and final status for call history
    final int durationSeconds = _callStartTime != null
        ? DateTime.now().difference(_callStartTime!).inSeconds
        : 0;
    final String historyStatus = _callStartTime != null ? 'answered' : 'missed';

    // Tell remote we ended + record history (best-effort)
    if (_callId != null) {
      try {
        await _db.collection('calls').doc(_callId).update({
          'status': 'ended',
          'historyStatus': historyStatus,
          'durationSeconds': durationSeconds,
          'endedAt': FieldValue.serverTimestamp(),
        });
      } catch (_) {}
    }

    // Clean up media and peer connection
    try {
      _localStream?.getTracks().forEach((t) => t.stop());
      _remoteStream?.getTracks().forEach((t) => t.stop());
      await _localStream?.dispose();
      await _remoteStream?.dispose();
    } catch (_) {}
    _localStream = null;
    _remoteStream = null;

    try { await _peerConnection?.close(); } catch (_) {}
    _peerConnection = null;

    try {
      localRenderer?.srcObject = null;
      remoteRenderer?.srcObject = null;
    } catch (_) {}

    _pendingCandidates.clear();
  }
}
