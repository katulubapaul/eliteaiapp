import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

/// Shown while Firebase resolves the auth state.
/// Cycles through mental-health affirmations with:
///   • Bouncing dots (typing illusion) before each phrase
///   • Slow, calm typewriter reveal
///   • Fixed-height text area (prevents layout shaking)
///   • Inline blinking cursor that never shifts the layout
class PatientSplashScreen extends StatefulWidget {
  /// Called after [_minimumAffirmations] have fully played.
  /// AuthWrapper uses this to know the user has seen enough before navigating.
  final VoidCallback? onMinimumShown;

  const PatientSplashScreen({super.key, this.onMinimumShown});

  @override
  State<PatientSplashScreen> createState() => _PatientSplashScreenState();
}

class _PatientSplashScreenState extends State<PatientSplashScreen>
    with TickerProviderStateMixin {

  // ── Affirmations ───────────────────────────────────────────────────────────
  static const _affirmations = [
    'You are not alone in this.',
    'Every step forward matters.',
    'It is okay to ask for help.',
    'Your feelings are valid.',
    'Healing begins with one moment.',
    'You deserve care and kindness.',
    'We are right here with you.',
    'Take a breath. We have got you.',
  ];

  static const int _minimumAffirmations = 3;
  static const int _charDelayMs = 70;   // calm, slow character reveal

  // ── State ──────────────────────────────────────────────────────────────────
  int  _currentIndex  = 0;
  String _displayed   = '';
  bool _showDots      = false;   // bouncing dots phase
  bool _showText      = false;   // typewriter phase
  bool _showCursor    = false;   // cursor visible after typing starts

  // ── Animations ─────────────────────────────────────────────────────────────
  late AnimationController _phraseOpacityCtrl;
  late Animation<double>   _phraseOpacity;

  late AnimationController _cursorCtrl;
  late Animation<double>   _cursorOpacity;

  @override
  void initState() {
    super.initState();

    _phraseOpacityCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _phraseOpacity = CurvedAnimation(
      parent: _phraseOpacityCtrl,
      curve: Curves.easeInOut,
    );

    _cursorCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 540),
    )..repeat(reverse: true);
    _cursorOpacity = _cursorCtrl;

    _runSequence();
  }

  // ── Main animation loop ────────────────────────────────────────────────────
  Future<void> _runSequence() async {
    for (int cycle = 0; ; cycle++) {
      if (!mounted) return;

      // ── Phase 1: show bouncing dots for 1.8s ────────────────────────────
      await _phraseOpacityCtrl.forward(from: 0);
      setState(() {
        _showDots   = true;
        _showText   = false;
        _showCursor = false;
        _displayed  = '';
      });
      await Future.delayed(const Duration(milliseconds: 1800));

      // ── Phase 2: fade out dots, fade in text area ────────────────────────
      if (!mounted) return;
      await _phraseOpacityCtrl.reverse();
      setState(() {
        _showDots   = false;
        _showText   = true;
        _showCursor = true;
      });
      await _phraseOpacityCtrl.forward(from: 0);

      // ── Phase 3: typewrite the affirmation ───────────────────────────────
      final text = _affirmations[_currentIndex];
      for (final rune in text.runes) {
        if (!mounted) return;
        setState(() => _displayed += String.fromCharCodes([rune]));
        await Future.delayed(const Duration(milliseconds: _charDelayMs));
      }

      // ── Phase 4: hold so user can read ──────────────────────────────────
      await Future.delayed(const Duration(milliseconds: 1400));

      // ── After minimum cycles: unlock the auth gate ───────────────────────
      if (cycle == _minimumAffirmations - 1) {
        widget.onMinimumShown?.call();
      }

      // ── Phase 5: fade out, advance ───────────────────────────────────────
      if (!mounted) return;
      setState(() => _showCursor = false);
      await _phraseOpacityCtrl.reverse();
      setState(() {
        _currentIndex = (_currentIndex + 1) % _affirmations.length;
        _displayed    = '';
        _showText     = false;
      });
    }
  }

  @override
  void dispose() {
    _phraseOpacityCtrl.dispose();
    _cursorCtrl.dispose();
    super.dispose();
  }

  // ── Build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF0F1612),
              AppTheme.background,
              AppTheme.surface,
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              const Spacer(flex: 2),

              // ── Logo ──────────────────────────────────────────────────────
              Column(
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withOpacity(0.12),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppTheme.primary.withOpacity(0.3),
                        width: 1.5,
                      ),
                    ),
                    child: const Icon(
                      Icons.spa_outlined,
                      color: AppTheme.primary,
                      size: 40,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'ELITE AI',
                    style: TextStyle(
                      color: AppTheme.primary,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Melinda',
                    style: TextStyle(
                      color: AppTheme.secondary,
                      fontSize: 13,
                      letterSpacing: 1.5,
                    ),
                  ),
                ],
              ),

              const Spacer(flex: 2),

              // ── Affirmation area — FIXED HEIGHT to prevent layout shaking ─
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 40),
                child: FadeTransition(
                  opacity: _phraseOpacity,
                  child: SizedBox(
                    height: 130, // fixed: stops any vertical layout shifts
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // Opening quote mark
                        Text(
                          '\u201C',
                          style: TextStyle(
                            color: AppTheme.primary.withOpacity(0.35),
                            fontSize: 48,
                            height: 0.9,
                            fontWeight: FontWeight.w300,
                          ),
                        ),
                        const SizedBox(height: 6),

                        // Either dots or text — both share the same fixed space
                        if (_showDots)
                          _BouncingDots()
                        else if (_showText)
                          // Inline cursor — never causes layout shift
                          AnimatedBuilder(
                            animation: _cursorOpacity,
                            builder: (_, __) {
                              final showBar = _showCursor &&
                                  _cursorOpacity.value > 0.5;
                              return Text(
                                '$_displayed${showBar ? ' |' : '  '}',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: AppTheme.textLight,
                                  fontSize: 19,
                                  height: 1.5,
                                  fontWeight: FontWeight.w300,
                                  letterSpacing: 0.3,
                                ),
                              );
                            },
                          )
                        else
                          const SizedBox.shrink(),
                      ],
                    ),
                  ),
                ),
              ),

              const Spacer(flex: 3),

              // ── Breathing dot ─────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.only(bottom: 52),
                child: _BreathingDot(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Bouncing three-dot typing indicator ────────────────────────────────────
class _BouncingDots extends StatefulWidget {
  @override
  State<_BouncingDots> createState() => _BouncingDotsState();
}

class _BouncingDotsState extends State<_BouncingDots>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late List<Animation<double>> _anims;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..repeat();

    _anims = List.generate(3, (i) {
      final start = i * 0.2;
      return Tween<double>(begin: 0, end: -8).animate(
        CurvedAnimation(
          parent: _ctrl,
          curve: Interval(start, start + 0.45, curve: Curves.easeInOut),
        ),
      );
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(3, (i) {
          return Transform.translate(
            offset: Offset(0, _anims[i].value),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: AppTheme.primary.withOpacity(0.65),
                  shape: BoxShape.circle,
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

// ── Softly pulsing dot at the bottom ────────────────────────────────────────
class _BreathingDot extends StatefulWidget {
  @override
  State<_BreathingDot> createState() => _BreathingDotState();
}

class _BreathingDotState extends State<_BreathingDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _c;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);
    _scale = Tween<double>(begin: 0.5, end: 1.0)
        .animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scale,
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: AppTheme.primary.withOpacity(0.45),
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
