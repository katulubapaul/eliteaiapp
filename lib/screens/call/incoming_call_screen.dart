import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';
import '../../theme/app_theme.dart';
import '../../services/database_service.dart';
import 'call_screen.dart';

class IncomingCallScreen extends StatefulWidget {
  final String callId;
  final String callerName;
  final bool isVideo;
  final String chatId;

  const IncomingCallScreen({
    super.key,
    required this.callId,
    required this.callerName,
    required this.isVideo,
    required this.chatId,
  });

  @override
  State<IncomingCallScreen> createState() => _IncomingCallScreenState();
}

class _IncomingCallScreenState extends State<IncomingCallScreen>
    with TickerProviderStateMixin {
  late AnimationController _ringController;
  late AnimationController _shakeController;
  late Animation<double> _ring1, _ring2, _ring3;
  late Animation<double> _shakeAnimation;

  Timer? _autoDeclineTimer;
  int _remainingSeconds = 60;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _initAnimations();
    _startAutoDeclineTimer();
    
    // 🎵 Start Ringtone (loops by default on many platforms, but we use system ringtone)
    FlutterRingtonePlayer().playRingtone(
      volume: 1.0,
      looping: true,
      asAlarm: true, // Overrides do-not-disturb if necessary
    );
  }

  void _initAnimations() {
    _ringController = AnimationController(vsync: this, duration: const Duration(seconds: 2))
      ..repeat();

    _ring1 = Tween<double>(begin: 0.8, end: 1.4).animate(
      CurvedAnimation(parent: _ringController, curve: const Interval(0.0, 1.0, curve: Curves.easeOut)),
    );
    _ring2 = Tween<double>(begin: 0.8, end: 1.6).animate(
      CurvedAnimation(parent: _ringController, curve: const Interval(0.2, 1.0, curve: Curves.easeOut)),
    );
    _ring3 = Tween<double>(begin: 0.8, end: 1.8).animate(
      CurvedAnimation(parent: _ringController, curve: const Interval(0.4, 1.0, curve: Curves.easeOut)),
    );

    _shakeController = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
    _shakeAnimation = Tween<double>(begin: -8, end: 8).animate(
      CurvedAnimation(parent: _shakeController, curve: Curves.elasticIn),
    );

    // Shake the phone icon every 2 seconds
    Timer.periodic(const Duration(seconds: 2), (_) {
      if (mounted) _shakeController.forward().then((_) => _shakeController.reverse());
    });
  }

  void _startAutoDeclineTimer() {
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) { t.cancel(); return; }
      setState(() => _remainingSeconds--);
      if (_remainingSeconds <= 0) {
        t.cancel();
        _decline();
      }
    });
  }

  Future<void> _accept() async {
    _countdownTimer?.cancel();
    _autoDeclineTimer?.cancel();

    if (!mounted) return;

    // ⚡ CRITICAL: Mark as 'accepted' in Firestore IMMEDIATELY.
    // This removes it from the 'ringing' query so the shell listener
    // does NOT re-show this IncomingCallScreen while CallScreen loads.
    try {
      await DatabaseService().updateCallStatus(widget.callId, 'accepted');
    } catch (_) {}

    if (!mounted) return;

    // Use push (not pushReplacement) so the IncomingCallScreen is properly
    // removed from the nav stack when CallScreen eventually pops.
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => CallScreen(
          callId: widget.callId,
          otherName: widget.callerName,
          isVideo: widget.isVideo,
          isCaller: false,
          chatId: widget.chatId,
        ),
      ),
    );
  }

  Future<void> _decline() async {
    _countdownTimer?.cancel();
    _autoDeclineTimer?.cancel();
    await DatabaseService().declineCall(widget.callId);
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    FlutterRingtonePlayer().stop(); // 🛑 Stop Ringtone
    _ringController.dispose();
    _shakeController.dispose();
    _countdownTimer?.cancel();
    _autoDeclineTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0D1B2A), Color(0xFF0B1120), Color(0xFF000814)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              const Spacer(flex: 2),
              // Call type badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                decoration: BoxDecoration(
                  color: AppTheme.primary.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppTheme.primary.withOpacity(0.4)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      widget.isVideo ? Icons.videocam_rounded : Icons.call_rounded,
                      color: AppTheme.primary,
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      widget.isVideo ? 'Incoming Video Call' : 'Incoming Audio Call',
                      style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 40),

              // Animated rings around avatar
              AnimatedBuilder(
                animation: _ringController,
                builder: (_, child) {
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      _buildRing(_ring3.value, opacity: (1.0 - _ringController.value).clamp(0.0, 0.08)),
                      _buildRing(_ring2.value, opacity: (1.0 - _ringController.value).clamp(0.0, 0.12)),
                      _buildRing(_ring1.value, opacity: (1.0 - _ringController.value).clamp(0.0, 0.18)),
                      child!,
                    ],
                  );
                },
                child: CircleAvatar(
                  radius: 64,
                  backgroundColor: AppTheme.primary.withOpacity(0.2),
                  child: Text(
                    widget.callerName[0].toUpperCase(),
                    style: const TextStyle(
                      fontSize: 50,
                      color: AppTheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 28),

              Text(
                widget.callerName,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(height: 8),

              // Ringing phone icon with shake
              AnimatedBuilder(
                animation: _shakeAnimation,
                builder: (_, child) => Transform.translate(
                  offset: Offset(_shakeAnimation.value, 0),
                  child: child,
                ),
                child: const Icon(Icons.phone_in_talk_rounded, color: Colors.white38, size: 24),
              ),
              const SizedBox(height: 4),
              Text(
                'Ringing... ($_remainingSeconds s)',
                style: const TextStyle(color: Colors.white38, fontSize: 13),
              ),

              const Spacer(flex: 3),

              // Accept / Decline buttons
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 40),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    // Decline
                    _buildCallActionButton(
                      icon: Icons.call_end_rounded,
                      label: 'Decline',
                      color: Colors.red.shade600,
                      onTap: _decline,
                    ),

                    // Accept
                    _buildCallActionButton(
                      icon: widget.isVideo ? Icons.videocam_rounded : Icons.call_rounded,
                      label: 'Accept',
                      color: Colors.green.shade600,
                      onTap: _accept,
                    ),
                  ],
                ),
              ),

              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRing(double scale, {required double opacity}) {
    return Container(
      width: 128 * scale,
      height: 128 * scale,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppTheme.primary.withOpacity(opacity),
      ),
    );
  }

  Widget _buildCallActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              boxShadow: [BoxShadow(color: color.withOpacity(0.5), blurRadius: 20, spreadRadius: 4)],
            ),
            child: Icon(icon, color: Colors.white, size: 30),
          ),
          const SizedBox(height: 12),
          Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14)),
        ],
      ),
    );
  }
}
