import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../theme/app_theme.dart';
import '../../services/database_service.dart';
import 'private_chat_screen.dart';

class ConversationsListScreen extends StatelessWidget {
  const ConversationsListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final String currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: const Text('Consultations', style: TextStyle(color: AppTheme.textLight, fontSize: 24, fontWeight: FontWeight.bold)),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: DatabaseService().getConversations(currentUid),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error loading chats: ${snapshot.error}', style: const TextStyle(color: AppTheme.error)));
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.chat_bubble_outline_rounded, color: AppTheme.secondary.withOpacity(0.5), size: 64),
                  const SizedBox(height: 16),
                  const Text('No active consultations.', style: TextStyle(color: AppTheme.secondary, fontSize: 16)),
                  const SizedBox(height: 8),
                  const Text('Reach out to a therapist to start.', style: TextStyle(color: AppTheme.secondary, fontSize: 13)),
                ],
              ),
            );
          }

          final docs = List.from(snapshot.data!.docs);
          docs.sort((a, b) {
            final aTime = (a.data() as Map<String, dynamic>)['lastMessageAt'] as Timestamp?;
            final bTime = (b.data() as Map<String, dynamic>)['lastMessageAt'] as Timestamp?;
            return (bTime?.millisecondsSinceEpoch ?? 0).compareTo(aTime?.millisecondsSinceEpoch ?? 0);
          });

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final chat = docs[index].data() as Map<String, dynamic>;
              final chatId = docs[index].id;
              final participants = List<String>.from(chat['participants']);
              final otherUid = participants.firstWhere((id) => id != currentUid);

              return _ConversationTile(
                chatId: chatId,
                otherUid: otherUid,
                lastMessage: chat['lastMessage'] ?? '',
                lastMessageAt: chat['lastMessageAt'] as Timestamp?,
                unreadCount: (chat['unreadCount_$currentUid'] ?? 0) as int,
              );
            },
          );
        },
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  final String chatId;
  final String otherUid;
  final String lastMessage;
  final Timestamp? lastMessageAt;
  final int unreadCount;

  const _ConversationTile({
    required this.chatId,
    required this.otherUid,
    required this.lastMessage,
    this.lastMessageAt,
    this.unreadCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance.collection('users').doc(otherUid).get(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();

        final userData = snapshot.data!.data() as Map<String, dynamic>?;
        final profile = userData?['profile'] as Map<String, dynamic>?;
        final name = profile?['name'] ?? profile?['fullName'] ?? 'User';

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(20),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: CircleAvatar(
              backgroundColor: AppTheme.primary.withOpacity(0.12),
              child: Text(name[0].toUpperCase(), style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
            ),
            title: Text(name, style: const TextStyle(color: AppTheme.textLight, fontWeight: FontWeight.bold)),
            subtitle: Text(
              lastMessage.isEmpty ? 'Tap to start chatting' : lastMessage,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: unreadCount > 0 ? AppTheme.textLight : AppTheme.secondary,
                fontSize: 13,
                fontWeight: unreadCount > 0 ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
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
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PrivateChatScreen(
                    chatId: chatId,
                    otherName: name,
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
