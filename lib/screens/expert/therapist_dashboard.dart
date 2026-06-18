import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../theme/app_theme.dart';
import '../../services/auth_service.dart';
import '../../services/database_service.dart';
import '../wellness/private_chat_screen.dart';

class TherapistDashboard extends StatefulWidget {
  const TherapistDashboard({super.key});

  @override
  State<TherapistDashboard> createState() => _TherapistDashboardState();
}

class _TherapistDashboardState extends State<TherapistDashboard> {
  final String _currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String currentUid = _currentUid;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text('Expert Dashboard', style: TextStyle(color: AppTheme.textLight, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout_rounded, color: AppTheme.textLight),
            onPressed: () => AuthService().signOut(),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Welcome back, Expert!',
              style: TextStyle(color: AppTheme.textLight, fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Your profile is verified and active on the platform.',
              style: TextStyle(color: AppTheme.secondary, fontSize: 14),
            ),
            const SizedBox(height: 32),
            
            // ── Stats Section ────────────────────────────────────────────────
            StreamBuilder<QuerySnapshot>(
              stream: DatabaseService().getConversations(currentUid),
              builder: (context, snapshot) {
                final count = snapshot.hasData ? snapshot.data!.docs.length : 0;
                return Row(
                  children: [
                    _buildStatCard('Active Chats', '$count', Icons.chat_bubble_outline_rounded, Colors.green),
                    const SizedBox(width: 16),
                    _buildStatCard('Verified Status', 'Active', Icons.verified_user_rounded, AppTheme.primary),
                  ],
                );
              }
            ),
            const SizedBox(height: 32),
            
            // ── Patient Messages Section ─────────────────────────────────────
            const Text(
              'Patient Conversations',
              style: TextStyle(color: AppTheme.textLight, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            
            StreamBuilder<QuerySnapshot>(
              stream: DatabaseService().getConversations(currentUid),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text('Error loading chats: ${snapshot.error}', style: const TextStyle(color: AppTheme.error)));
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
                }

                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: AppTheme.surface, 
                      borderRadius: BorderRadius.circular(16)
                    ),
                    child: const Center(
                      child: Text('No active conversations yet.', style: TextStyle(color: AppTheme.secondary)),
                    ),
                  );
                }

                final docs = List.from(snapshot.data!.docs);
                docs.sort((a, b) {
                  final aTime = (a.data() as Map<String, dynamic>)['lastMessageAt'] as Timestamp?;
                  final bTime = (b.data() as Map<String, dynamic>)['lastMessageAt'] as Timestamp?;
                  return (bTime?.millisecondsSinceEpoch ?? 0).compareTo(aTime?.millisecondsSinceEpoch ?? 0);
                });

                return Column(
                  children: docs.map((doc) {
                    final chat = doc.data() as Map<String, dynamic>;
                    final participants = List<String>.from(chat['participants']);
                    final patientUid = participants.firstWhere((id) => id != currentUid);

                    return _ConsultationTile(
                      chatId: doc.id,
                      patientUid: patientUid,
                      lastMessage: chat['lastMessage'] ?? 'New conversation started',
                      unreadCount: (chat['unreadCount_$currentUid'] ?? 0) as int,
                    );
                  }).toList(),
                );
              },
            ),
            
            const SizedBox(height: 40),
            Center(
              child: Text(
                'Professional practice dashboard v1.0',
                style: TextStyle(color: AppTheme.secondary.withOpacity(0.5), fontSize: 12, fontStyle: FontStyle.italic),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard(String label, String value, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withOpacity(0.2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 16),
            Text(value, style: const TextStyle(color: AppTheme.textLight, fontSize: 20, fontWeight: FontWeight.bold)),
            Text(label, style: const TextStyle(color: AppTheme.secondary, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class _ConsultationTile extends StatelessWidget {
  final String chatId;
  final String patientUid;
  final String lastMessage;
  final int unreadCount;

  const _ConsultationTile({
    required this.chatId,
    required this.patientUid,
    required this.lastMessage,
    this.unreadCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance.collection('users').doc(patientUid).get(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();

        final userData = snapshot.data!.data() as Map<String, dynamic>?;
        final profile = userData?['profile'] as Map<String, dynamic>?;
        final String fullName = profile?['name'] ?? profile?['fullName'] ?? 'User';
        final firstName = fullName.split(' ').first;

        return GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PrivateChatScreen(
                  chatId: chatId,
                  otherName: firstName,
                ),
              ),
            );
          },
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Container(
                  width: 40, height: 40,
                  decoration: BoxDecoration(color: AppTheme.primary.withOpacity(0.1), shape: BoxShape.circle),
                  child: Center(
                    child: Text(firstName[0].toUpperCase(), style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(firstName, style: const TextStyle(color: AppTheme.textLight, fontWeight: FontWeight.bold)),
                      Text(
                        lastMessage,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: unreadCount > 0 ? AppTheme.textLight : AppTheme.secondary, 
                          fontSize: 12,
                          fontWeight: unreadCount > 0 ? FontWeight.w600 : FontWeight.normal,
                        ),
                      ),
                    ],
                  ),
                ),
                if (unreadCount > 0)
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: const BoxDecoration(
                      color: AppTheme.primary,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '$unreadCount',
                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  )
                else
                  const Icon(Icons.chevron_right_rounded, color: AppTheme.secondary),
              ],
            ),
          ),
        );
      },
    );
  }
}
