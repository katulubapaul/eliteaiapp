import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

class PhqAdsScreen extends StatefulWidget {
  const PhqAdsScreen({super.key});

  @override
  State<PhqAdsScreen> createState() => _PhqAdsScreenState();
}

class _PhqAdsScreenState extends State<PhqAdsScreen> {
  final PageController _pageController = PageController();
  int _currentIndex = 0;
  
  // Mixed selection of PHQ-9 and GAD-7
  final List<String> _questions = [
    "Little interest or pleasure in doing things",
    "Feeling down, depressed, or hopeless",
    "Feeling nervous, anxious or on edge",
    "Not being able to stop or control worrying",
    "Trouble falling or staying asleep, or sleeping too much",
    "Feeling tired or having little energy",
    "Poor appetite or overeating",
    "Trouble relaxing"
  ];
  
  // Store responses: 0 = Not at all, 1 = Several days, 2 = More than half the days, 3 = Nearly every day
  late List<int?> _answers;

  @override
  void initState() {
    super.initState();
    _answers = List.filled(_questions.length, null);
  }

  void _nextPage() {
    if (_currentIndex < _questions.length - 1) {
      _pageController.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
    } else {
      _calculateAndSubmit();
    }
  }

  void _calculateAndSubmit() {
    int totalScore = _answers.whereType<int>().fold(0, (a, b) => a + b);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Assessment saved. Severity Score: $totalScore. Our AI is personalizing your experience.'),
        backgroundColor: AppTheme.primary,
      ),
    );
    // TODO: Save to Firestore checkIns collection
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Periodic Check-in'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Column(
        children: [
          LinearProgressIndicator(
            value: (_currentIndex + 1) / _questions.length,
            backgroundColor: AppTheme.background,
            color: AppTheme.primary,
            minHeight: 6,
          ),
          Expanded(
            child: PageView.builder(
              controller: _pageController,
              physics: const NeverScrollableScrollPhysics(), // Force using buttons
              onPageChanged: (index) => setState(() => _currentIndex = index),
              itemCount: _questions.length,
              itemBuilder: (context, index) {
                return _buildQuestionCard(index);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuestionCard(int index) {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Over the last 2 weeks, how often have you been bothered by the following problem?',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(color: AppTheme.secondary),
          ),
          const SizedBox(height: 32),
          Text(
            _questions[index],
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: AppTheme.textLight,
              fontWeight: FontWeight.bold,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 48),
          _buildOptionButton("Not at all", 0, index),
          const SizedBox(height: 12),
          _buildOptionButton("Several days", 1, index),
          const SizedBox(height: 12),
          _buildOptionButton("More than half the days", 2, index),
          const SizedBox(height: 12),
          _buildOptionButton("Nearly every day", 3, index),
        ],
      ),
    );
  }

  Widget _buildOptionButton(String text, int value, int questionIndex) {
    bool isSelected = _answers[questionIndex] == value;
    
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 20),
        backgroundColor: isSelected ? AppTheme.primary.withOpacity(0.2) : Colors.transparent,
        side: BorderSide(
          color: isSelected ? AppTheme.primary : AppTheme.secondary.withOpacity(0.5),
          width: 2,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        alignment: Alignment.centerLeft,
      ),
      onPressed: () {
        setState(() {
          _answers[questionIndex] = value;
        });
        // Auto advance after short delay
        Future.delayed(const Duration(milliseconds: 300), () {
          _nextPage();
        });
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20.0),
        child: Text(
          text,
          style: TextStyle(
            color: isSelected ? AppTheme.primary : AppTheme.textLight,
            fontSize: 16,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}
