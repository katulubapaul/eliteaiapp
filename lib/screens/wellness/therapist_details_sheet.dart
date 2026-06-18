import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../theme/app_theme.dart';
import '../../services/database_service.dart';
import 'private_chat_screen.dart';

class TherapistDetailsSheet extends StatelessWidget {
  final String therapistUid;
  final Map<String, dynamic> profile;

  const TherapistDetailsSheet({
    super.key,
    required this.therapistUid,
    required this.profile,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      decoration: const BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ────────────────────────────────────────────────────────
          Row(
            children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: AppTheme.primary.withOpacity(0.12),
                child: Text(
                  profile['fullName']?[0]?.toUpperCase() ?? 'T',
                  style: const TextStyle(color: AppTheme.primary, fontSize: 24, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile['fullName'] ?? 'Therapist',
                      style: const TextStyle(color: AppTheme.textLight, fontSize: 22, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      (profile['specialisations'] as List?)?.join(', ') ?? 'Expert Counselor',
                      style: const TextStyle(color: AppTheme.secondary, fontSize: 14),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 32),

          // ── Details ────────────────────────────────────────────────────────
          _buildInfoSection('About', profile['bio'] ?? 'Dedicated mental health professional focused on providing compassionate care and support to those in need.'),
          const SizedBox(height: 20),
          _buildInfoSection('Education', profile['education'] ?? 'Verified educational background in Clinical Psychology/Counseling.'),
          const SizedBox(height: 20),
          _buildInfoSection('Experience', '${profile['experience'] ?? 'N/A'} of practice'),
          const SizedBox(height: 20),
          _buildInfoSection('Languages', (profile['languages'] as List?)?.join(', ') ?? 'English'),

          const SizedBox(height: 40),

          // ── Action Button ──────────────────────────────────────────────────
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton(
              onPressed: () => _startSession(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 0,
              ),
              child: const Text(
                'Start Session',
                style: TextStyle(color: AppTheme.background, fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildInfoSection(String label, String content) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(color: AppTheme.primary, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.2),
        ),
        const SizedBox(height: 6),
        Text(
          content,
          style: const TextStyle(color: AppTheme.textLight, fontSize: 15, height: 1.5),
        ),
      ],
    );
  }

  Future<void> _startSession(BuildContext context) async {
    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    if (currentUid == null) return;

    // Show loading
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator(color: AppTheme.primary)),
    );

    try {
      final chatId = await DatabaseService().startConversation(currentUid, therapistUid);
      
      if (context.mounted) {
        Navigator.pop(context); // Pop loading
        Navigator.pop(context); // Pop sheet
        
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PrivateChatScreen(
              chatId: chatId,
              otherName: profile['fullName'] ?? 'Therapist',
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.pop(context); // Pop loading
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error starting session: $e')),
        );
      }
    }
  }
}
