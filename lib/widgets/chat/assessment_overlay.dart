import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

class AssessmentOverlay extends StatefulWidget {
  final List<String> questions;
  final List<String> options;
  final Function(List<int>) onComplete;

  const AssessmentOverlay({
    super.key,
    required this.questions,
    required this.options,
    required this.onComplete,
  });

  @override
  State<AssessmentOverlay> createState() => _AssessmentOverlayState();
}

class _AssessmentOverlayState extends State<AssessmentOverlay> {
  int _currentIndex = 0;
  final List<int> _scores = [];
  bool _isFinishing = false;

  void _next(int score) {
    if (_isFinishing) return;
    
    _scores.add(score);
    if (_currentIndex < widget.questions.length - 1) {
      setState(() => _currentIndex++);
    } else {
      _isFinishing = true;
      widget.onComplete(_scores);
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = (_currentIndex + 1) / widget.questions.length;

    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(),
          const SizedBox(height: 16),
          _buildProgressBar(progress),
          const SizedBox(height: 32),
          _buildQuestion(),
          const SizedBox(height: 40),
          _buildOptions(),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        const Icon(Icons.assessment_outlined, color: AppTheme.primary, size: 28),
        const SizedBox(width: 12),
        const Text(
          'Wellness Check',
          style: TextStyle(
            color: AppTheme.textLight,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: AppTheme.primary.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            '${_currentIndex + 1}/${widget.questions.length}',
            style: const TextStyle(
              color: AppTheme.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildProgressBar(double progress) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: LinearProgressIndicator(
        value: progress,
        backgroundColor: AppTheme.background,
        valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.primary),
        minHeight: 8,
      ),
    );
  }

  Widget _buildQuestion() {
    return Text(
      widget.questions[_currentIndex],
      style: const TextStyle(
        color: AppTheme.textLight,
        fontSize: 22,
        fontWeight: FontWeight.w500,
        height: 1.4,
      ),
      textAlign: TextAlign.center,
    );
  }

  Widget _buildOptions() {
    return Column(
      children: List.generate(widget.options.length, (index) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 12.0),
          child: SizedBox(
            width: double.infinity,
            height: 60,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.background,
                foregroundColor: AppTheme.textLight,
                elevation: 0,
                side: BorderSide(
                  color: AppTheme.primary.withOpacity(0.3),
                  width: 1,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              onPressed: () => _next(index),
              child: Text(
                widget.options[index],
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}
