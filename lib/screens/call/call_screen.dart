import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';
import '../../services/webrtc_call_service.dart';
import '../../theme/app_theme.dart';

class CallScreen extends StatefulWidget {
  final String callId;   // Empty string for caller (generated inside)
  final String otherName;
  final bool isVideo;
  final bool isCaller;
  final String chatId;
  final String? callerId;  // Only for caller side
  final String? calleeId;  // Only for caller side

  const CallScreen({
    super.key,
    required this.callId,
    required this.otherName,
    required this.isVideo,
    required this.isCaller,
    required this.chatId,
    this.callerId,
    this.calleeId,
  });

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> with TickerProviderStateMixin {
  // Service instance — NOT a singleton
  late final WebRtcCallService _callService;

  // Renderers owned by this screen
  final _localRenderer = RTCVideoRenderer();
  final _remoteRenderer = RTCVideoRenderer();
  bool _renderersReady = false;

  // State
  CallState _callState = CallState.ringing;
  bool _isMuted = false;
  bool _isCameraOff = false;
  bool _isSpeakerOn = true;

  // Guards — prevent double pop or double hang-up
  bool _hasExited = false;
  bool _isInitialized = false;  // guards the 'late' _callService field

  // Call timer
  Duration _callDuration = Duration.zero;
  Timer? _callTimer;

  // Auto-cancel ringing after 60s
  Timer? _ringTimeoutTimer;

  // UI
  bool _showControls = true;
  Timer? _controlsTimer;

  // PiP drag
  Offset _pipOffset = const Offset(16, 80);

  // Animations
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  StreamSubscription<CallState>? _callStateSub;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    WakelockPlus.enable();
    _initAnimations();
    _initCall();
  }

  void _initAnimations() {
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.94, end: 1.06).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  Future<void> _initCall() async {
    // 1. Request permissions
    final perms = [Permission.microphone];
    if (widget.isVideo) perms.add(Permission.camera);
    final result = await perms.request();
    
    final micDenied = result[Permission.microphone]?.isDenied ?? false;
    if (micDenied) {
      _exit(reason: CallState.failed);
      return;
    }

    // 2. Create per-call service
    _callService = WebRtcCallService();
    _isInitialized = true;

    // 3. Initialize renderers
    await _localRenderer.initialize();
    await _remoteRenderer.initialize();
    _callService.localRenderer = _localRenderer;
    _callService.remoteRenderer = _remoteRenderer;

    if (mounted) setState(() => _renderersReady = true);

    // 4. Subscribe to call state before starting
    _callStateSub = _callService.callStateStream.listen(_onCallStateChanged);

    // 5. Connect
    try {
      if (widget.isCaller) {
        // Caller: create call document and SDP offer
        if (widget.callerId == null || widget.calleeId == null) {
          _exit(reason: CallState.failed);
          return;
        }
        
        // 🎵 Start Ringback for caller
        FlutterRingtonePlayer().playRingtone(looping: true, volume: 0.5);

        await _callService.startCall(
          callerId: widget.callerId!,
          calleeId: widget.calleeId!,
          chatId: widget.chatId,
          isVideo: widget.isVideo,
        );
      } else {
        // Callee: answer the incoming call
        await _callService.answerCall(
          callId: widget.callId,
          isVideo: widget.isVideo,
        );
      }
      if (mounted) setState(() {});
    } catch (e) {
      _exit(reason: CallState.failed);
      return;
    }

    // 6. Auto-cancel if callee doesn't answer in 60s (caller side)
    if (widget.isCaller) {
      _ringTimeoutTimer = Timer(const Duration(seconds: 60), () {
        if (_callState == CallState.ringing) {
          _hangUpAndExit();
        }
      });
    }
  }

  void _onCallStateChanged(CallState state) {
    if (!mounted || _hasExited) return;
    setState(() => _callState = state);

    // 🛑 Stop ringtone as soon as we transition out of 'ringing'
    if (state != CallState.ringing) {
      FlutterRingtonePlayer().stop();
    }

    switch (state) {
      case CallState.active:
        _startCallTimer();
        if (widget.isVideo) _startControlsAutoHide();
      case CallState.ended:
      case CallState.declined:
      case CallState.failed:
        _exit(reason: state);
      default:
        break;
    }
  }

  // ─── Timer ───────────────────────────────────────────────────────────────────

  void _startCallTimer() {
    _callTimer?.cancel();
    _callTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _callDuration += const Duration(seconds: 1));
    });
  }

  void _startControlsAutoHide() {
    _controlsTimer?.cancel();
    _controlsTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _showControls = false);
    });
  }

  void _resetControlsTimer() {
    setState(() => _showControls = true);
    _controlsTimer?.cancel();
    if (widget.isVideo && _callState == CallState.active) {
      _startControlsAutoHide();
    }
  }

  String _formatDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  String get _statusText {
    switch (_callState) {
      case CallState.ringing:
        return widget.isCaller ? 'Ringing...' : 'Connecting...';
      case CallState.connecting:
        return 'Connecting...';
      case CallState.active:
        return _formatDuration(_callDuration);
      case CallState.ended:
        return 'Call Ended';
      case CallState.declined:
        return 'Call Declined';
      case CallState.failed:
        return 'Connection Failed';
      default:
        return '';
    }
  }

  Color get _statusColor {
    switch (_callState) {
      case CallState.ringing:
        return Colors.amber;
      case CallState.connecting:
        return Colors.blue;
      case CallState.active:
        return Colors.green;
      case CallState.ended:
      case CallState.declined:
      case CallState.failed:
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  // ─── Hang Up & Exit ──────────────────────────────────────────────────────────

  /// Called when the LOCAL user taps End Call or presses back.
  /// Writes 'ended' to Firestore immediately so the remote side gets notified.
  Future<void> _hangUpAndExit() async {
    if (_hasExited || !_isInitialized) return;
    _hasExited = true;

    _callTimer?.cancel();
    _ringTimeoutTimer?.cancel();
    _controlsTimer?.cancel();

    if (mounted) setState(() => _callState = CallState.ended);

    // Explicitly hang up — writes 'ended' to Firestore right now.
    await _callService.hangUp();

    await Future.delayed(const Duration(milliseconds: 400));
    _doExit();
  }

  /// Called when the REMOTE side ends the call (service emits CallState.ended).
  /// We just update UI and pop — dispose() calls hangUp() for cleanup.
  void _exit({required CallState reason}) {
    if (_hasExited) return;
    _hasExited = true;

    _callTimer?.cancel();
    _ringTimeoutTimer?.cancel();
    _controlsTimer?.cancel();

    if (mounted) setState(() => _callState = reason);
    Future.delayed(const Duration(milliseconds: 500), _doExit);
  }

  void _doExit() {
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  // ─── Dispose ──────────────────────────────────────────────────────────────────

  @override
  void dispose() {
    FlutterRingtonePlayer().stop(); // 🛑 Ensure ringtone stops
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    WakelockPlus.disable();

    _callStateSub?.cancel();
    _callTimer?.cancel();
    _ringTimeoutTimer?.cancel();
    _controlsTimer?.cancel();
    _pulseController.dispose();

    // Dispose renderers safely
    _localRenderer.dispose();
    _remoteRenderer.dispose();

    // Always hang up — hangUp() is idempotent (_isHungUp guard inside service)
    if (_isInitialized) _callService.hangUp();

    super.dispose();
  }

  // ─── Build ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) async {
        if (!didPop) await _hangUpAndExit();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: widget.isVideo ? _buildVideoLayout() : _buildAudioLayout(),
      ),
    );
  }

  // ─── VIDEO LAYOUT ─────────────────────────────────────────────────────────────

  Widget _buildVideoLayout() {
    return GestureDetector(
      onTap: _resetControlsTimer,
      child: Stack(
        children: [
          // Remote video (full screen)
          Positioned.fill(
            child: _callState == CallState.active && _renderersReady
                ? RTCVideoView(
                    _remoteRenderer,
                    objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  )
                : _buildWaitingBg(),
          ),

          // Local video (PiP)
          if (_renderersReady && !_isCameraOff) _buildPipView(),

          // Status + controls
          _buildTopStatusBar(),

          AnimatedOpacity(
            opacity: _showControls ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 300),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: _buildControlsBar(isVideo: true),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWaitingBg() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0D1B2A), Color(0xFF0B1120), Color(0xFF000814)],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _pulseAnimation,
              builder: (_, __) => Transform.scale(
                scale: _pulseAnimation.value,
                child: CircleAvatar(
                  radius: 52,
                  backgroundColor: AppTheme.primary.withOpacity(0.15),
                  child: Text(
                    widget.otherName[0].toUpperCase(),
                    style: const TextStyle(fontSize: 40, color: AppTheme.primary, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(widget.otherName,
                style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  Widget _buildPipView() {
    return Positioned(
      left: _pipOffset.dx,
      top: _pipOffset.dy,
      child: GestureDetector(
        onPanUpdate: (d) {
          setState(() {
            _pipOffset = Offset(
              (_pipOffset.dx + d.delta.dx).clamp(0, MediaQuery.of(context).size.width - 110),
              (_pipOffset.dy + d.delta.dy).clamp(0, MediaQuery.of(context).size.height - 165),
            );
          });
        },
        child: Container(
          width: 100,
          height: 150,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.primary.withOpacity(0.5), width: 1.5),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.5), blurRadius: 8)],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: RTCVideoView(
              _localRenderer,
              mirror: true,
              objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
            ),
          ),
        ),
      ),
    );
  }

  // ─── AUDIO LAYOUT ─────────────────────────────────────────────────────────────

  Widget _buildAudioLayout() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0D1B2A), Color(0xFF0B1120), Color(0xFF000814)],
        ),
      ),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight,
                ),
                child: IntrinsicHeight(
                  child: Column(
                    children: [
                      _buildTopStatusBar(),
                      const Spacer(),
                      _buildAudioAvatar(),
                      const Spacer(),
                      _buildControlsBar(isVideo: false),
                      const SizedBox(height: 32),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildAudioAvatar() {
    return Column(
      children: [
        AnimatedBuilder(
          animation: _pulseAnimation,
          builder: (_, child) => Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 180 * _pulseAnimation.value,
                height: 180 * _pulseAnimation.value,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppTheme.primary.withOpacity(0.05),
                ),
              ),
              Container(
                width: 145 * _pulseAnimation.value,
                height: 145 * _pulseAnimation.value,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppTheme.primary.withOpacity(0.09),
                ),
              ),
              child!,
            ],
          ),
          child: CircleAvatar(
            radius: 60,
            backgroundColor: AppTheme.primary.withOpacity(0.2),
            child: Text(
              widget.otherName[0].toUpperCase(),
              style: const TextStyle(fontSize: 46, color: AppTheme.primary, fontWeight: FontWeight.bold),
            ),
          ),
        ),
        const SizedBox(height: 28),
        Text(
          widget.otherName,
          style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),
        _buildStatusChip(),
      ],
    );
  }

  // ─── SHARED WIDGETS ──────────────────────────────────────────────────────────

  Widget _buildTopStatusBar() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          children: [
            // Back/minimize (doesn't end call)
            GestureDetector(
              onTap: () => Navigator.of(context).pop(), // Not ending — just minimizing for now
              child: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white54, size: 20),
            ),
            const SizedBox(width: 12),
            if (widget.isVideo)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(widget.otherName,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                  _buildStatusChip(),
                ],
              )
            else
              const Spacer(),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusChip() {
    final color = _statusColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 400),
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(_statusText,
              style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _buildControlsBar({required bool isVideo}) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.07),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.white.withOpacity(0.10)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.25), blurRadius: 16)],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _ctrlBtn(
            icon: _isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
            label: _isMuted ? 'Unmute' : 'Mute',
            active: _isMuted,
            onTap: () {
              _callService.toggleMute();
              setState(() => _isMuted = !_isMuted);
            },
          ),
          if (isVideo)
            _ctrlBtn(
              icon: _isCameraOff ? Icons.videocam_off_rounded : Icons.videocam_rounded,
              label: _isCameraOff ? 'Camera' : 'Camera Off',
              active: _isCameraOff,
              onTap: () {
                _callService.toggleCamera();
                setState(() => _isCameraOff = !_isCameraOff);
              },
            ),
          if (!isVideo)
            _ctrlBtn(
              icon: _isSpeakerOn ? Icons.volume_up_rounded : Icons.hearing_rounded,
              label: _isSpeakerOn ? 'Speaker' : 'Earpiece',
              active: _isSpeakerOn,
              onTap: () {
                _callService.toggleSpeaker();
                setState(() => _isSpeakerOn = !_isSpeakerOn);
              },
            ),

          // ── HANG UP ──────────────────────────────────
          GestureDetector(
            onTap: _hangUpAndExit,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.red.shade600,
                    boxShadow: [
                      BoxShadow(color: Colors.red.withOpacity(0.45), blurRadius: 16, spreadRadius: 2),
                    ],
                  ),
                  child: const Icon(Icons.call_end_rounded, color: Colors.white, size: 28),
                ),
                const SizedBox(height: 5),
                const Text('End', style: TextStyle(color: Colors.red, fontSize: 10, fontWeight: FontWeight.bold)),
              ],
            ),
          ),

          if (isVideo)
            _ctrlBtn(
              icon: Icons.flip_camera_ios_rounded,
              label: 'Flip',
              active: false,
              onTap: () => _callService.switchCamera(),
            ),
          if (isVideo)
            _ctrlBtn(
              icon: _isSpeakerOn ? Icons.volume_up_rounded : Icons.hearing_rounded,
              label: 'Speaker',
              active: _isSpeakerOn,
              onTap: () {
                _callService.toggleSpeaker();
                setState(() => _isSpeakerOn = !_isSpeakerOn);
              },
            ),
        ],
      ),
    );
  }

  Widget _ctrlBtn({
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active ? AppTheme.primary.withOpacity(0.85) : Colors.white.withOpacity(0.09),
              border: Border.all(
                color: active ? AppTheme.primary : Colors.white.withOpacity(0.18),
                width: 1.5,
              ),
            ),
            child: Icon(icon, color: Colors.white.withOpacity(0.9), size: 22),
          ),
          const SizedBox(height: 5),
          Text(label, style: TextStyle(color: Colors.white.withOpacity(0.55), fontSize: 10)),
        ],
      ),
    );
  }
}
