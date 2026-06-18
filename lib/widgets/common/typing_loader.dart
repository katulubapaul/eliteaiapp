import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

/// A calm, wellness-themed loading widget that shows:
///   • A short supportive message
///   • Three staggered bouncing dots (same as the chat typing indicator)
///
/// Use this everywhere a [CircularProgressIndicator] would appear.
class TypingLoader extends StatefulWidget {
  final String message;

  const TypingLoader({
    super.key,
    this.message = 'Just a moment...',
  });

  @override
  State<TypingLoader> createState() => _TypingLoaderState();
}

class _TypingLoaderState extends State<TypingLoader>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late List<Animation<double>> _anims;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();

    _anims = List.generate(3, (i) {
      final start = i * 0.2;
      return Tween<double>(begin: 0, end: -9).animate(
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
    // RepaintBoundary isolates this animation's repaint from the rest of
    // the widget tree, preventing GPU buffer pressure when other
    // animations are also running (e.g. the Talk FAB glow).
    return RepaintBoundary(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Bouncing dots
            AnimatedBuilder(
              animation: _ctrl,
              builder: (_, __) => Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(3, (i) {
                  return Transform.translate(
                    offset: Offset(0, _anims[i].value),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: AppTheme.primary.withOpacity(0.7),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              widget.message,
              style: const TextStyle(
                color: AppTheme.secondary,
                fontSize: 14,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
