import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:async';
import '../../theme/app_theme.dart';
import '../../services/database_service.dart';
import '../chat_screen.dart';
import 'daily_tasks_screen.dart';
import 'conversations_list_screen.dart';
import 'therapists_screen.dart';
import 'profile_screen.dart';

/// Main wellness shell — shown when the user presses back from the chat.
/// Has its own bottom nav (Home | Therapists | Chats | Profile), a Wysa-style floating Talk
/// button, and an emergency Crisis button.
class WellnessShell extends StatefulWidget {
  const WellnessShell({super.key});

  @override
  State<WellnessShell> createState() => _WellnessShellState();
}

class _WellnessShellState extends State<WellnessShell> {
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    super.dispose();
  }

  void _openChat() {
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => const ChatScreen(showBackButton: true),
        transitionsBuilder: (_, anim, __, child) =>
            FadeTransition(opacity: anim, child: child),
        transitionDuration: const Duration(milliseconds: 400),
      ),
    );
  }

  void _showCrisisDialog() {
    showDialog(
      context: context,
      builder: (_) => _CrisisDialog(),
    );
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: IndexedStack(
        index: _tabIndex,
        children: const [
          DailyTasksScreen(),
          TherapistsScreen(),
          ConversationsListScreen(),
          ProfileScreen(),
        ],
      ),
      // ── Bottom area: nav + Talk FAB ────────────────────────────────────────
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: _TalkButton(onTap: _openChat),
      bottomNavigationBar: _buildBottomBar(),
    );
  }

  Widget _buildBottomBar() {
    final String currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';

    return StreamBuilder<QuerySnapshot>(
      stream: DatabaseService().getConversations(currentUid),
      builder: (context, snapshot) {
        int totalUnread = 0;
        if (snapshot.hasData) {
          for (var doc in snapshot.data!.docs) {
            final data = doc.data() as Map<String, dynamic>;
            totalUnread += (data['unreadCount_$currentUid'] ?? 0) as int;
          }
        }

        return BottomAppBar(
          color: AppTheme.surface,
          shape: const CircularNotchedRectangle(),
          notchMargin: 8,
          child: SizedBox(
            height: 60,
            child: Row(
              children: [
                // Home tab
                Expanded(
                  child: _NavItem(
                    icon: Icons.spa_outlined,
                    activeIcon: Icons.spa,
                    label: 'Home',
                    selected: _tabIndex == 0,
                    onTap: () => setState(() => _tabIndex = 0),
                  ),
                ),
                // Therapists tab
                Expanded(
                  child: _NavItem(
                    icon: Icons.people_outline_rounded,
                    activeIcon: Icons.people_rounded,
                    label: 'Therapists',
                    selected: _tabIndex == 1,
                    onTap: () => setState(() => _tabIndex = 1),
                  ),
                ),
                // Space for the FAB notch
                const SizedBox(width: 80),
                // Chats tab
                Expanded(
                  child: _NavItem(
                    icon: Icons.chat_bubble_outline_rounded,
                    activeIcon: Icons.chat_bubble_rounded,
                    label: 'Chats',
                    selected: _tabIndex == 2,
                    badgeCount: totalUnread,
                    onTap: () => setState(() => _tabIndex = 2),
                  ),
                ),
                // Profile tab
                Expanded(
                  child: _NavItem(
                    icon: Icons.person_outline_rounded,
                    activeIcon: Icons.person_rounded,
                    label: 'Profile',
                    selected: _tabIndex == 3,
                    onTap: () => setState(() => _tabIndex = 3),
                  ),
                ),
              ],
            ),
          ),
        );
      }
    );
  }
}

// ── Wysa-style Talk FAB ────────────────────────────────────────────────────
class _TalkButton extends StatelessWidget {
  final VoidCallback onTap;
  const _TalkButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    // RepaintBoundary ensures this widget's repaints are isolated from the
    // rest of the tree, preventing cascading GPU buffer usage.
    return RepaintBoundary(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 68,
          height: 68,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              colors: [AppTheme.primary, Color(0xFF22C55E)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primary.withOpacity(0.45),
                blurRadius: 20,
                spreadRadius: 2,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: const [
              Icon(Icons.chat_bubble_rounded,
                  color: AppTheme.background, size: 26),
              SizedBox(height: 2),
              Text(
                'Talk',
                style: TextStyle(
                  color: AppTheme.background,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Bottom nav item ────────────────────────────────────────────────────────
class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badgeCount;

  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(
                selected ? activeIcon : icon,
                color: selected ? AppTheme.primary : AppTheme.secondary,
                size: 24,
              ),
              if (badgeCount > 0)
                Positioned(
                  right: -6,
                  top: -6,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: AppTheme.error,
                      shape: BoxShape.circle,
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 16,
                      minHeight: 16,
                    ),
                    child: Text(
                      badgeCount > 9 ? '9+' : '$badgeCount',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              color: selected ? AppTheme.primary : AppTheme.secondary,
              fontSize: 11,
              fontWeight:
                  selected ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Crisis Dialog ─────────────────────────────────────────────────────────
class _CrisisDialog extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppTheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.error.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.emergency_rounded,
                  color: AppTheme.error, size: 32),
            ),
            const SizedBox(height: 16),
            const Text(
              'Need Immediate Help?',
              style: TextStyle(
                color: AppTheme.textLight,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'If you or someone you know is in crisis, please reach out immediately.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppTheme.secondary,
                fontSize: 14,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 20),
            _HelplineTile(
              icon: Icons.phone_rounded,
              title: 'Uganda Mental Health Helpline',
              subtitle: '0800 200 800  •  Free  •  24/7',
            ),
            const SizedBox(height: 8),
            _HelplineTile(
              icon: Icons.local_hospital_rounded,
              title: 'Nearest Emergency Room',
              subtitle: 'Walk in or ask someone to take you',
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  'I am safe for now',
                  style: TextStyle(
                    color: AppTheme.background,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HelplineTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  const _HelplineTile(
      {required this.icon, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.error.withOpacity(0.07),
        borderRadius: BorderRadius.circular(12),
        border:
            Border.all(color: AppTheme.error.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppTheme.error, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        color: AppTheme.textLight,
                        fontSize: 13,
                        fontWeight: FontWeight.w600)),
                Text(subtitle,
                    style: const TextStyle(
                        color: AppTheme.secondary, fontSize: 11)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
