import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../theme/app_theme.dart';
import '../../services/auth_service.dart';
import 'admin_dashboard.dart';

class AdminAuthWrapper extends StatelessWidget {
  final User user;
  const AdminAuthWrapper({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    if (user.email == 'eliteaiappug@gmail.com') {
      return const AdminDashboard();
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.phonelink_lock_rounded, color: AppTheme.primary, size: 64),
              const SizedBox(height: 32),
              const Text(
                'Mobile Access Only',
                style: TextStyle(color: AppTheme.textLight, fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              const Text(
                'The web version of ELITE AI is reserved for medical administration. Please use our mobile app to access therapy services.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.secondary, fontSize: 16),
              ),
              const SizedBox(height: 48),
              ElevatedButton(
                onPressed: () => AuthService().signOut(),
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary),
                child: const Text('Sign Out', style: TextStyle(color: AppTheme.background)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
