import 'package:flutter/material.dart';
import 'dart:async';
import 'package:intl/intl.dart';
import '../theme/app_theme.dart';
import '../services/ai_service.dart';
import '../services/database_service.dart';
import '../services/auth_service.dart';
import '../models/chat_message.dart';
import '../widgets/chat/message_bubble.dart';
import '../widgets/chat/assessment_overlay.dart';
import 'wellness/wellness_shell.dart';
import '../services/sms_service.dart';
import 'wellness/private_chat_screen.dart';

class ChatScreen extends StatefulWidget {
  /// When true (default), shows a back arrow that pushes the DailyTasksScreen.
  final bool showBackButton;

  const ChatScreen({super.key, this.showBackButton = true});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final AiService _aiService = AiService();

  // PHQ-ADS context loaded from Firestore and injected into the AI persona
  String _phqContext = '';
  String _userName = '';

  // Messages start empty — the greeting is typewritten after the user name loads
  final List<ChatMessage> _messages = [];

  bool _isTyping = false;
  bool _isAssessmentActive = false;
  bool _showGreetingDots = false; // shows dots in the initial greeting bubble

  final List<String> _phqQuestions = [
    "Over the last 2 weeks, how often have you had little interest or pleasure in doing things?",
    "Feeling down, depressed, or hopeless?",
    "Trouble falling or staying asleep, or sleeping too much?",
    "Feeling tired or having little energy?",
    "Poor appetite or overeating?",
    "Feeling bad about yourself—or that you are a failure?",
    "Trouble concentrating on things, such as reading the newspaper?",
    "Moving or speaking so slowly that other people noticed? Or the opposite?",
    "Thoughts that you would be better off dead, or of hurting yourself?",
    "Feeling nervous, anxious, or on edge?",
    "Not being able to stop or control worrying?",
    "Worrying too much about different things?",
    "Trouble relaxing?",
    "Being so restless that it is hard to sit still?",
    "Becoming easily annoyed or irritable?",
    "Feeling afraid as if something awful might happen?"
  ];

  final List<String> _phqOptions = [
    "Not at all",
    "Several days",
    "More than half the days",
    "Nearly every day"
  ];

  @override
  void initState() {
    super.initState();
    _loadUserContext();
  }

  /// Loads user profile (name + PHQ-ADS context) and starts the typewritten greeting.
  Future<void> _loadUserContext() async {
    try {
      final uid = AuthService().currentUid;
      if (uid == null) {
        _typewriteGreeting('');
        return;
      }

      final profile = await DatabaseService().getUserProfile(uid);
      if (!profile.exists) {
        _typewriteGreeting('');
        return;
      }

      final data = profile.data() as Map<String, dynamic>;

      // Extract first name from nested profile map depending on role schema
      final profileMap = data['profile'] as Map<String, dynamic>?;
      final patientName = profileMap?['name'] as String?;
      final expertName = profileMap?['fullName'] as String?;
      final legacyName = profileMap?['username'] as String?;
      
      final fullName = patientName ?? expertName ?? legacyName ?? '';
      _userName = fullName.trim().split(' ').first; // Use first name only

      // Load date of last assessment for trigger check
      final lastDateStr = data['lastPHQAdsDate'] as String?;

      // Load and analyze recent assessments for trends
      await _refreshWellbeingContext(uid);

      // Type the personalised greeting now that we have the name
      _typewriteGreeting(_userName);

      // Check if a new assessment is due (delayed so greeting can show first)
      bool shouldTrigger = lastDateStr == null;
      if (!shouldTrigger && lastDateStr != null) {
        final lastDate = DateTime.parse(lastDateStr);
        shouldTrigger = DateTime.now().difference(lastDate).inDays >= 3;
      }

      if (shouldTrigger) {
        Future.delayed(const Duration(seconds: 4), () {
          if (mounted) _showMandatoryAssessment();
        });
      }
    } catch (e) {
      print('Context load skipped (offline): $e');
      _typewriteGreeting('');
    }
  }

  /// Typewrite the initial greeting with the user's name.
  Future<void> _typewriteGreeting(String name) async {
    final greeting = name.isNotEmpty
        ? 'Hi $name 👋. I\'m Melinda, your virtual therapist — a safe and gentle space '
          'for you to explore your thoughts and feelings. '
          'How has your day been so far?'
        : 'Hi there 👋. I\'m Melinda, your virtual therapist — a safe and gentle space '
          'for you to think things through. How are you feeling today?';

    if (!mounted) return;

    // Step 1: Add empty bubble and show bouncing dots inside it
    setState(() {
      _showGreetingDots = true;
      _messages.add(ChatMessage(role: MessageRole.model, text: ''));
    });
    _scrollToBottom();

    // Step 2: Hold the dots for 1.5s (simulates the AI "reading" and thinking)
    await Future.delayed(const Duration(milliseconds: 1500));

    // Step 3: Hide dots, then typewrite the greeting
    if (!mounted) return;
    setState(() => _showGreetingDots = false);
    final lastIndex = _messages.length - 1;
    if (lastIndex >= 0) {
      await _typewriteMessage(greeting, lastIndex);
    }
  }

  /// Reveals [text] into the message at [index] in batches.
  /// Optimized to avoid BLASTBufferQueue overflow (max frames error) by reducing setState frequency.
  Future<void> _typewriteMessage(String text, int messageIndex) async {
    final runes = text.runes.toList();
    String displayed = '';
    
    // Process in batches of 2 characters to reduce frame pressure while maintaining a gentle speed
    const int batchSize = 2;
    
    for (int i = 0; i < runes.length; i += batchSize) {
      if (!mounted) return;
      if (messageIndex >= _messages.length) return; // Abort if messages were cleared
      
      final end = (i + batchSize < runes.length) ? i + batchSize : runes.length;
      displayed += String.fromCharCodes(runes.sublist(i, end));
      
      setState(() {
        _messages[messageIndex] = ChatMessage(
          role: MessageRole.model,
          text: displayed,
          timestamp: _messages[messageIndex].timestamp,
        );
      });
      
      // Only scroll every few batches to avoid jumping and buffer pressure
      if (i % (batchSize * 2) == 0 || i >= runes.length - batchSize) {
        _scrollToBottom();
      }
      
      await Future.delayed(const Duration(milliseconds: 100)); // Increased delay for a calmer, slower reveal
    }
  }

  void _showMandatoryAssessment() {
    setState(() => _isAssessmentActive = true);
    
    showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return AssessmentOverlay(
          questions: _phqQuestions,
          options: _phqOptions,
          onComplete: (scores) async {
            if (!_isAssessmentActive) return;
            setState(() => _isAssessmentActive = false);
            
            await _finishPHQAds(scores);
            if (mounted) {
              Navigator.of(context).pop();
            }
          },
        );
      },
    );
  }

  void _sendMessage() async {
    if (_isAssessmentActive) return;

    final text = _controller.text.trim();
    if (text.isEmpty || _isTyping) return;

    setState(() {
      _messages.add(ChatMessage(role: MessageRole.user, text: text));
      _isTyping = true;
    });

    _controller.clear();
    _scrollToBottom();

    // Placeholder for the AI response (empty while thinking)
    setState(() {
      _messages.add(ChatMessage(role: MessageRole.model, text: ''));
    });

    final lastIndex = _messages.length - 1;
    String fullResponse = '';

    try {
      final history = _messages.sublist(0, _messages.length - 2);
      bool receivedAnyChunk = false;

      // Phase 1 — Collect the full reply (shows "ELITE AI is thinking...")
      await for (final chunk in _aiService.sendMessageStream(text, history)) {
        if (!mounted || lastIndex >= _messages.length) return;
        receivedAnyChunk = true;
        fullResponse += chunk;
      }

      if (!receivedAnyChunk) {
        fullResponse = "I'm here with you. Could you tell me a bit more about how you're feeling?";
      }

      // Phase 2 — Hide thinking indicator, then typewrite via shared helper
      if (mounted) setState(() => _isTyping = false);
      if (mounted && lastIndex < _messages.length) {
        await _typewriteMessage(fullResponse.trim(), lastIndex);

        if (fullResponse.contains('0800 200 800') || fullResponse.contains('0800200800')) {
          _triggerEscalation();
        }
      }
    } catch (e, stack) {
      print('ChatScreen ERROR: ${e.runtimeType}: $e');
      print('Stack: $stack');
      if (mounted) {
        setState(() {
          if (lastIndex < _messages.length) {
            _messages[lastIndex] = ChatMessage(
              role: MessageRole.model,
              text: "Sorry, I'm having trouble connecting. Our minds are complex sometimes! Let's try again in a moment.",
            );
          }
        });
      }
    } finally {
      if (mounted) setState(() => _isTyping = false);
    }
  }

  Future<void> _finishPHQAds(List<int> scores) async {
    final phqScore = scores.sublist(0, 9).reduce((a, b) => a + b);
    final adsScore = scores.sublist(9).reduce((a, b) => a + b);
    final total = phqScore + adsScore;

    String severity = 'Minimal';
    if (total >= 10) severity = 'Mild';
    if (total >= 20) severity = 'Moderate';
    if (total >= 30) severity = 'Severe';

    setState(() {
      _messages.add(ChatMessage(
        role: MessageRole.model,
        text: "Thank you for sharing that with me — it takes courage. "
            "I'll carry this in mind as we talk together.",
      ));
    });

    final uid = AuthService().currentUid;
    if (uid != null) {
      await DatabaseService().saveAssessment(uid, {
        'type': 'PHQ-ADS',
        'score': total,
        'phqScore': phqScore,
        'adsScore': adsScore,
        'severity': severity,
        'timestamp': DateTime.now().toIso8601String(),
        'details': scores,
      });
      // Cache score on user document for fast reload next session
      await DatabaseService().saveUserProfile(uid, {
        'lastPHQAdsScore': total,
        'lastPHQAdsSeverity': severity,
      });

      // Refresh enriched AI context immediately with the newly saved data
      await _refreshWellbeingContext(uid);

      if (scores.length > 8 && scores[8] > 0) {
        _triggerEscalation();
      }
    }

    _scrollToBottom();
  }

  /// Fetches historical assessments and updates the AI context with trends and alerts.
  Future<void> _refreshWellbeingContext(String uid) async {
    try {
      final assessments = await DatabaseService().getRecentAssessments(uid);
      if (assessments.isEmpty) return;

      final latest = assessments.first;
      final total = latest['score'] as int? ?? 0;
      final severity = latest['severity'] as String? ?? 'Minimal';
      final details = latest['details'] as List<dynamic>? ?? [];
      
      // Check for Red Flag (Self-harm ideation, index 8)
      bool hasSuicideRisk = false;
      if (details.length > 8) {
        final q9Score = details[8] as int? ?? 0;
        if (q9Score > 0) hasSuicideRisk = true;
      }

      // Analyze trend if history exists
      String trend = 'Stable';
      if (assessments.length > 1) {
        final previous = assessments[1];
        final prevTotal = previous['score'] as int? ?? 0;
        final diff = total - prevTotal;
        
        if (diff >= 5) trend = 'Worsening significantly';
        else if (diff > 0) trend = 'Slightly declining';
        else if (diff <= -5) trend = 'Improving significantly';
        else if (diff < 0) trend = 'Slightly improving';
      }

      final date = latest['timestamp'] != null 
          ? DateFormat('MMM d').format(DateTime.parse(latest['timestamp']))
          : 'recent';

      // Build the enriched context string
      String context = 'PRESENT STATE (as of $date): Total PHQ-ADS score is $total ($severity distress). ';
      context += 'TREND: Symptoms are currently $trend. ';
      
      if (hasSuicideRisk) {
        context += 'CRITICAL ALERT: User reported active thoughts of self-harm or death (positive Q9). ACTION: Prioritize safety.';
      } else {
        context += 'No immediate self-harm alert detected.';
      }

      setState(() => _phqContext = context);
      _aiService.updatePhqContext(context);
      
      debugPrint('AI Context Updated: $context');
    } catch (e) {
      debugPrint('Error refreshing wellbeing context: $e');
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _triggerEscalation() async {
    final uid = AuthService().currentUid;
    if (uid == null) return;

    // 1. Notify Next of Kin in background
    _notifyNextOfKinInBackground(uid);

    // 2. Show prompt to connect to human therapist
    if (mounted) {
      _showEscalationPrompt(uid);
    }
  }

  Future<void> _notifyNextOfKinInBackground(String uid) async {
    try {
      final userSnap = await DatabaseService().getUserProfile(uid);
      final userData = userSnap.data() as Map<String, dynamic>?;
      String patientName = 'A user';
      if (userData != null) {
        final profile = userData['profile'] as Map<String, dynamic>?;
        patientName = profile?['name'] ?? profile?['fullName'] ?? 'A user';
      }

      final nokList = await DatabaseService().getNextOfKin(uid);
      for (var nok in nokList) {
        final phone = nok['phone'] as String?;
        final name = nok['fullName'] as String? ?? 'Contact';
        final languages = nok['languages'] as List<dynamic>? ?? ['English'];
        
        if (phone != null && phone.isNotEmpty) {
          final message = _getTranslatedSosMessage(
            language: languages.isNotEmpty ? languages.first.toString() : 'English',
            nokName: name,
            patientName: patientName,
          );
          
          await SmsService().sendEmergencyAlert(
            nokPhoneNumber: phone,
            message: message,
          );
        }
      }
    } catch (e) {
      debugPrint('Background NOK notification failed: $e');
    }
  }

  String _getTranslatedSosMessage({
    required String language,
    required String nokName,
    required String patientName,
  }) {
    switch (language) {
      case 'Luganda':
        return 'OKULABULA OKW’AMAGWIRA: Kano kakubiriza okuva eri ELITE AI ku lwa $patientName. $nokName, mugende mumulabeko mangu ddala.';
      case 'Runyankole':
        return 'OKURABURA KW\'AHIGURU: Eki n\'ekirabura kuruga ELITE AI ahabwa $patientName. $nokName, mureebe ahariwe mangu muno.';
      case 'Lusoga':
        return 'OKULABULA OKW’AMAGWIRA: Kano kakubiriza okuva eri ELITE AI ku lwa $patientName. $nokName, mugende mumulabeko mangu.';
      case 'Lumasaba':
        return 'KUBALAMUSA OKW’AMAGWIRA: Kano kakubiriza khuruga khu ELITE AI khulwa $patientName. $nokName, muche mumulabeko mangu.';
      case 'Ateso':
        return 'AIYARE NA APOLON: Enge kanyenut ELITE AI kanu $patientName. $nokName, kanyenut ngesi atipei.';
      default:
        return 'URGENT: This is an emergency alert from ELITE AI for $patientName. $nokName, please check on them immediately.';
    }
  }

  void _showEscalationPrompt(String uid) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppTheme.error, size: 28),
            SizedBox(width: 8),
            Expanded(child: Text('High Risk Detected', style: TextStyle(color: AppTheme.textLight, fontWeight: FontWeight.bold, fontSize: 18))),
          ],
        ),
        content: const Text(
          'It seems you are going through a very difficult time. For your safety and wellbeing, we strongly recommend speaking with a professional therapist immediately.\n\nWould you like us to connect you with an available therapist now?',
          style: TextStyle(color: AppTheme.secondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Not right now', style: TextStyle(color: AppTheme.secondary)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              _connectToTherapist(uid);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.error,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Connect to Therapist', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _connectToTherapist(String uid) async {
    try {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator(color: AppTheme.primary)),
      );

      final therapistsSnapshot = await DatabaseService().getVerifiedTherapists().first;
      if (therapistsSnapshot.docs.isEmpty) {
        if (mounted) {
          Navigator.pop(context); // hide loading
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No therapists are currently available. Please contact emergency services.')),
          );
        }
        return;
      }

      final therapistDoc = therapistsSnapshot.docs.first;
      final therapistUid = therapistDoc.id;
      final therapistData = therapistDoc.data() as Map<String, dynamic>;
      final profile = therapistData['profile'] as Map<String, dynamic>?;
      final therapistName = profile?['fullName'] ?? profile?['name'] ?? 'Therapist';

      final chatId = await DatabaseService().startConversation(uid, therapistUid);
      await DatabaseService().sendPrivateMessage(chatId, uid, 'Patient needs an urgent attention');

      if (mounted) {
        Navigator.pop(context); // hide loading
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PrivateChatScreen(
              chatId: chatId,
              otherName: therapistName,
              otherUid: therapistUid,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context); // hide loading
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to connect: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: _buildAppBar(),
      body: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                  itemCount: _messages.length,
                  itemBuilder: (context, index) {
                    final isLastBubble = index == _messages.length - 1;
                    return MessageBubble(
                      message: _messages[index],
                      isLast: isLastBubble,
                      // Show bouncing dots inside the last AI bubble while thinking
                      showTypingDots: (_isTyping || _showGreetingDots) &&
                          isLastBubble &&
                          !_messages[index].isUser,
                    );
                  },
                ),
              ),
              _buildMessageInput(),
            ],
          ),
          if (_isAssessmentActive)
            Container(color: Colors.black45),
        ],
      ),
    );
  }

  AppBar _buildAppBar() {
    return AppBar(
      backgroundColor: AppTheme.background,
      leading: widget.showBackButton
          ? IconButton(
              icon: const Icon(
                Icons.arrow_back_ios_new_rounded,
                color: AppTheme.secondary,
                size: 20,
              ),
              onPressed: () {
                final nav = Navigator.of(context);
                if (nav.canPop()) {
                  nav.pop();
                } else {
                  nav.push(
                    MaterialPageRoute(
                      builder: (_) => const WellnessShell(),
                    ),
                  );
                }
              },
            )
          : null,
      centerTitle: true,
      title: Column(
        children: [
          const Text(
            'Melinda',
            style: TextStyle(
              color: AppTheme.textLight,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: Colors.green,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 4),
              const Text(
                'Online',
                style: TextStyle(color: AppTheme.secondary, fontSize: 12),
              ),
            ],
          ),
        ],
      ),
      actions: [
        // Session reset button (replaces video call icon)
        IconButton(
          icon: const Icon(Icons.refresh_rounded, color: AppTheme.secondary),
          tooltip: 'New session',
          onPressed: () {
            _aiService.resetChat();
            setState(() => _messages.clear());
            // Replay the full greeting animation (dots → typewriter)
            _typewriteGreeting(_userName);
          },
        ),
      ],
    );
  }

  Widget _buildTypingIndicator() {
    return Padding(
      padding: const EdgeInsets.only(left: 16.0, bottom: 8.0),
      child: Row(
        children: [
          const Text(
            'Melinda is thinking',
            style: TextStyle(color: AppTheme.secondary, fontSize: 12),
          ),
          const SizedBox(width: 4),
          _DotPulse(),
        ],
      ),
    );
  }

  Widget _buildMessageInput() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _controller,
              enabled: !_isTyping && !_isAssessmentActive,
              style: const TextStyle(color: AppTheme.textLight, fontSize: 16),
              minLines: 1,    // starts as a single line
              maxLines: 5,    // expands up to 5 lines, then scrolls inside
              textInputAction: TextInputAction.newline, // Enter = new line
              keyboardType: TextInputType.multiline,
              decoration: InputDecoration(
                hintText: 'Share your thoughts...',
                hintStyle: const TextStyle(color: AppTheme.secondary),
                filled: true,
                fillColor: AppTheme.background,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              ),
            ),
          ),
          const SizedBox(width: 12),
          GestureDetector(
            onTap: (_isTyping || _isAssessmentActive) ? null : _sendMessage,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: (_isTyping || _isAssessmentActive) ? AppTheme.secondary : AppTheme.primary,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.send_rounded, color: AppTheme.background, size: 24),
            ),
          ),
        ],
      ),
    );
  }
}

class _DotPulse extends StatefulWidget {
  @override
  State<_DotPulse> createState() => _DotPulseState();
}

class _DotPulseState extends State<_DotPulse> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Opacity(
          opacity: _controller.value,
          child: const Text('...', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        );
      },
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
