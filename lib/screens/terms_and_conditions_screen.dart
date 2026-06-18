import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

class TermsAndConditionsScreen extends StatelessWidget {
  const TermsAndConditionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppTheme.textLight),
        title: const Text('Terms & Conditions', style: TextStyle(color: AppTheme.textLight)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Terms and Conditions',
              style: TextStyle(
                color: AppTheme.textLight,
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            _buildSection(
              '1. Acceptance of Terms',
              'By creating an account and using the ELITE AI app, you agree to comply with and be bound by these Terms and Conditions. This agreement applies to all users (Individuals and Expert Therapists) located in or providing services to users in Uganda.',
            ),
            _buildSection(
              '2. Mental Health Disclaimer',
              'ELITE AI is designed as a supplementary tool to support mental wellness and provide access to therapeutic resources. \n\n'
              'CRITICAL NOTICE: The App is NOT a substitute for professional medical advice, diagnosis, or emergency psychiatric care. '
              'If you are experiencing a mental health emergency, having thoughts of self-harm, or are in immediate danger, please contact a local emergency line or proceed to the nearest medical facility such as Butabika National Referral Hospital immediately.',
            ),
            _buildSection(
              '3. Data Protection and Privacy',
              'In accordance with the Data Protection and Privacy Act, 2019 of Uganda:\n\n'
              '• We collect and process your personal and sensitive data (including mental health information) strictly for the purpose of providing and improving our services.\n'
              '• Your data is encrypted and securely stored.\n'
              '• We will not share, sell, or disclose your personal or mental health data to third parties without your explicit consent, except where required by Ugandan law (e.g., in cases of imminent threat to life).\n'
              '• You have the right to access, rectify, or request deletion of your personal data at any time.',
            ),
            _buildSection(
              '4. Therapist Verification and Liability',
              'While we strive to verify the credentials (such as NIN and educational background) of Expert Therapists joining the platform, ELITE AI does not guarantee the outcome of any therapeutic engagement. Users enter into a therapeutic relationship at their own discretion.',
            ),
            _buildSection(
              '5. User Responsibilities',
              'You agree to provide accurate information during registration. You must not use the app to transmit harmful, abusive, or unlawful content.',
            ),
            _buildSection(
              '6. Changes to Terms',
              'We reserve the right to modify these Terms and Conditions at any time. We will notify you of any significant changes. Continued use of the App following such notification constitutes your acceptance of the revised terms.',
            ),
            const SizedBox(height: 32),
            Center(
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('I Understand', style: TextStyle(color: AppTheme.background, fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildSection(String title, String content) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppTheme.primary,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            content,
            style: const TextStyle(
              color: AppTheme.textLight,
              fontSize: 14,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}
