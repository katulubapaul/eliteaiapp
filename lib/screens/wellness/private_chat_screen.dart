import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../theme/app_theme.dart';
import '../../services/database_service.dart';
import '../call/call_screen.dart';

class PrivateChatScreen extends StatefulWidget {
  final String chatId;
  final String otherName;
  final String? otherUid;

  const PrivateChatScreen({
    super.key,
    required this.chatId,
    required this.otherName,
    this.otherUid,
  });

  @override
  State<PrivateChatScreen> createState() => _PrivateChatScreenState();
}

class _PrivateChatScreenState extends State<PrivateChatScreen> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final String _currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';

  Map<String, dynamic>? _replyingTo;
  String? _editingMessageId;
  String? _resolvedOtherUid;

  bool _isTherapist = false;
  StreamSubscription<QuerySnapshot>? _msgSub;

  @override
  void initState() {
    super.initState();
    DatabaseService().markAsRead(widget.chatId, _currentUid);
    _msgSub = DatabaseService().getMessages(widget.chatId).listen((snap) {
      bool hasUnread = snap.docs.any((doc) {
        final data = doc.data() as Map<String, dynamic>;
        return data['senderId'] != _currentUid && data['status'] != 'read';
      });
      if (hasUnread) {
        DatabaseService().markAsRead(widget.chatId, _currentUid);
      }
    });
    _resolveOtherUid();
    _checkIfTherapist();
  }

  Future<void> _checkIfTherapist() async {
    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(_currentUid).get();
      if (doc.exists && mounted) {
        final data = doc.data() as Map<String, dynamic>;
        setState(() {
          _isTherapist = data['role'] == 'expert';
        });
      }
    } catch (_) {}
  }

  Future<void> _resolveOtherUid() async {
    if (widget.otherUid != null) {
      _resolvedOtherUid = widget.otherUid;
      return;
    }
    // Derive from conversation doc
    final doc = await FirebaseFirestore.instance.collection('conversations').doc(widget.chatId).get();
    if (doc.exists && mounted) {
      final data = doc.data() as Map<String, dynamic>;
      final participants = List<String>.from(data['participants'] ?? []);
      setState(() {
        _resolvedOtherUid = participants.firstWhere((id) => id != _currentUid, orElse: () => '');
      });
    }
  }

  Future<void> _startCall({required bool isVideo}) async {
    if (_resolvedOtherUid == null || _resolvedOtherUid!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to initiate call. Please try again.')),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CallScreen(
          callId: '', // Caller: empty, CallScreen will create the call doc
          otherName: widget.otherName,
          isVideo: isVideo,
          isCaller: true,
          chatId: widget.chatId,
          callerId: _currentUid,
          calleeId: _resolvedOtherUid!,
        ),
      ),
    );
  }

  void _showFollowUpNotesSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _ClinicalNotesSheet(
        chatId: widget.chatId,
        currentUid: _currentUid,
        otherName: widget.otherName,
      ),
    );
  }

  void _sendPhqAssessmentRequest() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Send Live PHQ-ADS?', style: TextStyle(color: AppTheme.textLight, fontWeight: FontWeight.bold)),
        content: const Text(
          'This will send an interactive, live PHQ-ADS clinical assessment request to the patient. They will be able to fill it out and share their clinical score and severity with you instantly.',
          style: TextStyle(color: AppTheme.secondary),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primary,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Send Request', style: TextStyle(color: AppTheme.background, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await DatabaseService().sendPhqRequest(widget.chatId, _currentUid);
    }
  }

  @override
  void dispose() {
    _msgSub?.cancel();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _sendMessage() {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;
    
    if (_editingMessageId != null) {
      DatabaseService().editPrivateMessage(widget.chatId, _editingMessageId!, text);
      setState(() => _editingMessageId = null);
    } else {
      DatabaseService().sendPrivateMessage(
        widget.chatId,
        _currentUid,
        text,
        replyTo: _replyingTo,
      );
      setState(() => _replyingTo = null);
    }
    _messageController.clear();
  }

  void _onReply(Map<String, dynamic> message) {
    setState(() {
      _replyingTo = message;
      _editingMessageId = null;
    });
  }

  void _onEdit(String id, String text) {
    setState(() {
      _editingMessageId = id;
      _replyingTo = null;
      _messageController.text = text;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.surface,
        title: Text(widget.otherName, style: const TextStyle(color: AppTheme.textLight, fontSize: 18, fontWeight: FontWeight.bold)),
        actions: [
          // Audio call button
          IconButton(
            icon: const Icon(Icons.call_rounded, color: AppTheme.primary),
            tooltip: 'Audio Call',
            onPressed: () => _startCall(isVideo: false),
          ),
          // Video call button
          IconButton(
            icon: const Icon(Icons.videocam_rounded, color: AppTheme.primary),
            tooltip: 'Video Call',
            onPressed: () => _startCall(isVideo: true),
          ),
          if (_isTherapist)
            IconButton(
              icon: const Icon(Icons.assignment_outlined, color: AppTheme.primary),
              tooltip: 'Follow-up Clinical Notes',
              onPressed: _showFollowUpNotesSheet,
            ),
          IconButton(
            icon: const Icon(Icons.delete_outline, color: AppTheme.error),
            onPressed: () => _confirmDelete(context),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(child: _buildMessagesList()),
          if (_replyingTo != null) _buildReplyPreview(),
          if (_editingMessageId != null) _buildEditPreview(),
          _buildInputArea(),
        ],
      ),
    );
  }

  Widget _buildReplyPreview() {
    return Container(
      padding: const EdgeInsets.all(12),
      color: AppTheme.surface,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppTheme.background,
          borderRadius: BorderRadius.circular(8),
          border: const Border(left: BorderSide(color: AppTheme.primary, width: 4)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Replying to', style: TextStyle(color: AppTheme.primary, fontSize: 12, fontWeight: FontWeight.bold)),
                  Text(_replyingTo!['text'], maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppTheme.secondary, fontSize: 13)),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close, size: 18, color: AppTheme.secondary),
              onPressed: () => setState(() => _replyingTo = null),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEditPreview() {
    return Container(
      padding: const EdgeInsets.all(12),
      color: AppTheme.surface,
      child: Row(
        children: [
          const Icon(Icons.edit_rounded, size: 16, color: AppTheme.primary),
          const SizedBox(width: 8),
          const Text('Editing message', style: TextStyle(color: AppTheme.primary, fontSize: 12, fontWeight: FontWeight.bold)),
          const Spacer(),
          IconButton(
            icon: const Icon(Icons.close, size: 18, color: AppTheme.secondary),
            onPressed: () {
              setState(() => _editingMessageId = null);
              _messageController.clear();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildMessagesList() {
    return StreamBuilder<QuerySnapshot>(
      stream: DatabaseService().getMessages(widget.chatId),
      builder: (context, msgSnap) {
        return StreamBuilder<QuerySnapshot>(
          stream: DatabaseService().streamCallHistory(widget.chatId),
          builder: (context, callSnap) {
            if (msgSnap.hasError) {
              return Center(child: Text('Error: ${msgSnap.error}', style: const TextStyle(color: AppTheme.error)));
            }
            if (!msgSnap.hasData) {
              return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
            }

            // Build a merged, sorted list of {type, data, timestamp}
            final List<_ChatItem> items = [];

            for (final doc in msgSnap.data!.docs) {
              final data = doc.data() as Map<String, dynamic>;
              final ts = (data['timestamp'] as Timestamp?)?.millisecondsSinceEpoch ?? DateTime.now().millisecondsSinceEpoch;
              items.add(_ChatItem(type: 'message', id: doc.id, data: data, ts: ts));
            }

            if (callSnap.hasData) {
              for (final doc in callSnap.data!.docs) {
                final data = doc.data() as Map<String, dynamic>;
                // Only show calls that have a historyStatus (i.e. they are finished)
                if (data['historyStatus'] == null) continue;
                final ts = (data['createdAt'] as Timestamp?)?.millisecondsSinceEpoch ?? DateTime.now().millisecondsSinceEpoch;
                items.add(_ChatItem(type: 'call', id: doc.id, data: data, ts: ts));
              }
            }

            // Sort ascending by timestamp (oldest first), list is reversed in ListView
            items.sort((a, b) => a.ts.compareTo(b.ts));

            if (items.isEmpty) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.chat_bubble_outline_rounded, color: AppTheme.secondary.withOpacity(0.3), size: 48),
                    const SizedBox(height: 12),
                    const Text('No messages yet', style: TextStyle(color: AppTheme.secondary)),
                  ],
                ),
              );
            }

            return ListView.builder(
              reverse: true,
              controller: _scrollController,
              padding: const EdgeInsets.all(20),
              itemCount: items.length,
              itemBuilder: (context, index) {
                // reversed: index 0 = newest
                final item = items[items.length - 1 - index];

                if (item.type == 'call') {
                  return _CallHistoryTile(
                    data: item.data,
                    isMe: item.data['callerId'] == _currentUid,
                  );
                }

                final isMe = item.data['senderId'] == _currentUid;
                return _MessageBubble(
                  chatId: widget.chatId,
                  messageId: item.id,
                  data: item.data,
                  isMe: isMe,
                  onReply: () => _onReply(item.data),
                  onEdit: () => _onEdit(item.id, item.data['text']),
                  onDelete: () => DatabaseService().deletePrivateMessage(widget.chatId, item.id),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildInputArea() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      color: AppTheme.surface,
      child: Row(
        children: [
          if (_isTherapist) ...[
            IconButton(
              icon: const Icon(Icons.assignment_turned_in_rounded, color: AppTheme.primary),
              tooltip: 'Send PHQ-ADS Request',
              onPressed: _sendPhqAssessmentRequest,
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: TextField(
              controller: _messageController,
              style: const TextStyle(color: AppTheme.textLight),
              decoration: InputDecoration(
                hintText: _editingMessageId != null ? 'Edit message...' : 'Type your message...',
                hintStyle: const TextStyle(color: AppTheme.secondary),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                fillColor: AppTheme.background,
                filled: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
            ),
          ),
          const SizedBox(width: 12),
          CircleAvatar(
            backgroundColor: AppTheme.primary,
            child: IconButton(
              icon: Icon(_editingMessageId != null ? Icons.check_rounded : Icons.send_rounded, color: AppTheme.background, size: 20),
              onPressed: _sendMessage,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Delete Conversation?', style: TextStyle(color: AppTheme.textLight)),
        content: const Text('This will permanently delete the chat for both you and the therapist.', style: TextStyle(color: AppTheme.secondary)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: AppTheme.error)),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await DatabaseService().deleteConversation(widget.chatId);
      if (context.mounted) Navigator.pop(context);
    }
  }
}

/// Simple data holder for merged chat items (messages + call history)
class _ChatItem {
  final String type; // 'message' or 'call'
  final String id;
  final Map<String, dynamic> data;
  final int ts; // milliseconds since epoch for sorting
  const _ChatItem({required this.type, required this.id, required this.data, required this.ts});
}

// ─── Call History Tile ────────────────────────────────────────────────────────

class _CallHistoryTile extends StatelessWidget {
  final Map<String, dynamic> data;
  final bool isMe; // true if the current user was the CALLER

  const _CallHistoryTile({required this.data, required this.isMe});

  @override
  Widget build(BuildContext context) {
    final String historyStatus = data['historyStatus'] ?? 'missed';
    final bool isVideo = data['type'] == 'video';
    final int durationSec = (data['durationSeconds'] as int?) ?? 0;
    final Timestamp? createdAt = data['createdAt'] as Timestamp?;

    // Time string
    String timeStr = '';
    if (createdAt != null) {
      final d = createdAt.toDate();
      timeStr = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    }

    // Duration string
    String durationStr = '';
    if (historyStatus == 'answered' && durationSec > 0) {
      final m = durationSec ~/ 60;
      final s = durationSec % 60;
      durationStr = m > 0 ? '${m}m ${s}s' : '${s}s';
    }

    // Colors & labels based on outcome
    Color statusColor;
    String label;
    IconData callIcon = isVideo ? Icons.videocam_rounded : Icons.call_rounded;

    switch (historyStatus) {
      case 'answered':
        statusColor = Colors.green;
        label = isMe ? 'Outgoing ${isVideo ? "Video" : "Audio"} Call' : 'Incoming ${isVideo ? "Video" : "Audio"} Call';
      case 'declined':
        statusColor = Colors.orange;
        label = isMe ? 'Declined' : 'Call Declined';
        callIcon = Icons.call_end_rounded;
      default: // missed
        statusColor = Colors.red;
        label = isMe ? 'No Answer' : 'Missed Call';
        callIcon = Icons.call_missed_rounded;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: statusColor.withOpacity(0.25)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: statusColor.withOpacity(0.12),
                ),
                child: Icon(callIcon, color: statusColor, size: 18),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: statusColor,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  if (durationStr.isNotEmpty)
                    Text(durationStr, style: const TextStyle(color: AppTheme.secondary, fontSize: 11)),
                ],
              ),
              const SizedBox(width: 16),
              Text(timeStr, style: const TextStyle(color: AppTheme.secondary, fontSize: 11)),
            ],
          ),
        ),
      ),
    );
  }
}
class _MessageBubble extends StatelessWidget {
  final String chatId;
  final String messageId;
  final Map<String, dynamic> data;
  final bool isMe;
  final VoidCallback onReply;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _MessageBubble({
    required this.chatId,
    required this.messageId,
    required this.data,
    required this.isMe,
    required this.onReply,
    required this.onEdit,
    required this.onDelete,
  });

  Color _getSeverityColor(String severity) {
    switch (severity.toLowerCase()) {
      case 'minimal':
      case 'none':
        return Colors.green;
      case 'mild':
        return Colors.teal;
      case 'moderate':
        return Colors.orange;
      case 'moderately severe':
        return Colors.deepOrange;
      default: // severe
        return Colors.red;
    }
  }

  void _startLiveAssessment(BuildContext context) async {
    final completed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _LivePhqQuestionnaireSheet(
        chatId: chatId,
        messageId: messageId,
      ),
    );

    if (completed == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Assessment completed. Score shared with therapist in chat!'),
          backgroundColor: AppTheme.primary,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = data['type'] as String?;
    if (type == 'phq_request') {
      final status = data['status'] ?? 'pending';
      final score = data['score'] as int?;
      final severity = data['severity'] as String?;

      if (status == 'completed') {
        final severityColor = _getSeverityColor(severity ?? '');
        return Align(
          alignment: Alignment.center,
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: severityColor.withOpacity(0.3)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: severityColor.withOpacity(0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.assignment_turned_in_rounded, color: severityColor, size: 18),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'PHQ-ADS Assessment',
                        style: TextStyle(color: AppTheme.textLight, fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: severityColor.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'Completed',
                        style: TextStyle(color: severityColor, fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Column(
                      children: [
                        Text(
                          '$score',
                          style: TextStyle(color: severityColor, fontSize: 28, fontWeight: FontWeight.bold),
                        ),
                        const Text(
                          'Total Score (0-48)',
                          style: TextStyle(color: AppTheme.secondary, fontSize: 11),
                        ),
                      ],
                    ),
                    Container(height: 30, width: 1, color: AppTheme.secondary.withOpacity(0.2)),
                    Column(
                      children: [
                        Text(
                          severity ?? 'Minimal',
                          style: TextStyle(color: severityColor, fontSize: 14, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Clinical Distress Level',
                          style: TextStyle(color: AppTheme.secondary, fontSize: 11),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  isMe ? 'Shared directly with you to help personalize services.' : 'Score and severity shared with therapist.',
                  style: TextStyle(color: AppTheme.secondary.withOpacity(0.8), fontSize: 11, fontStyle: FontStyle.italic),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        );
      } else {
        // Pending status
        return Align(
          alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
            decoration: BoxDecoration(
              color: isMe ? AppTheme.primary : AppTheme.surface,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(20),
                topRight: const Radius.circular(20),
                bottomLeft: Radius.circular(isMe ? 20 : 0),
                bottomRight: Radius.circular(isMe ? 0 : 20),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.assignment_turned_in_rounded,
                      color: isMe ? AppTheme.background : AppTheme.primary,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Live Clinical Assessment',
                      style: TextStyle(
                        color: isMe ? AppTheme.background : AppTheme.textLight,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  isMe
                      ? 'Live PHQ-ADS assessment request sent to patient. Waiting for response...'
                      : 'Your therapist requested a live PHQ-ADS wellness check-in.',
                  style: TextStyle(
                    color: isMe ? AppTheme.background.withOpacity(0.8) : AppTheme.secondary,
                    fontSize: 13,
                  ),
                ),
                if (!isMe) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => _startLiveAssessment(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      child: const Text(
                        'Start Assessment',
                        style: TextStyle(color: AppTheme.background, fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      }
    }

    final text = data['text'] ?? '';
    final isDeleted = data['isDeleted'] ?? false;
    final isEdited = data['isEdited'] ?? false;
    final replyTo = data['replyTo'] as Map<String, dynamic>?;
    final timestamp = data['timestamp'] as Timestamp?;
    
    String timeStr = '';
    if (timestamp != null) {
      final date = timestamp.toDate();
      timeStr = "${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}";
    }

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: isDeleted ? null : () => _showMessageActions(context),
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
          decoration: BoxDecoration(
            color: isMe ? AppTheme.primary : AppTheme.surface,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(20),
              topRight: const Radius.circular(20),
              bottomLeft: Radius.circular(isMe ? 20 : 0),
              bottomRight: Radius.circular(isMe ? 0 : 20),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (replyTo != null) ...[
                Container(
                  padding: const EdgeInsets.all(8),
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: (isMe ? Colors.white : AppTheme.primary).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border(left: BorderSide(color: isMe ? Colors.white70 : AppTheme.primary, width: 3)),
                  ),
                  child: Text(
                    replyTo['text'],
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: isMe ? Colors.white70 : AppTheme.secondary, fontSize: 12),
                  ),
                ),
              ],
              Text(
                text,
                style: TextStyle(
                  color: isMe ? AppTheme.background : AppTheme.textLight, 
                  fontSize: 15,
                  fontStyle: isDeleted ? FontStyle.italic : FontStyle.normal,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isEdited && !isDeleted)
                    Text('Edited  ', style: TextStyle(color: (isMe ? AppTheme.background : AppTheme.secondary).withOpacity(0.5), fontSize: 10)),
                  Text(
                    timeStr,
                    style: TextStyle(color: (isMe ? AppTheme.background : AppTheme.secondary).withOpacity(0.5), fontSize: 10),
                  ),
                  if (isMe && !isDeleted) ...[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.done_all_rounded,
                      size: 14,
                      color: data['status'] == 'read'
                          ? const Color(0xFF34B7F1) // WhatsApp-style blue tick
                          : AppTheme.background.withOpacity(0.5), // Grey-ish tick
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showMessageActions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.reply_rounded, color: AppTheme.primary),
              title: const Text('Reply', style: TextStyle(color: AppTheme.textLight)),
              onTap: () { Navigator.pop(ctx); onReply(); },
            ),
            if (isMe) ...[
              ListTile(
                leading: const Icon(Icons.edit_rounded, color: AppTheme.primary),
                title: const Text('Edit', style: TextStyle(color: AppTheme.textLight)),
                onTap: () { Navigator.pop(ctx); onEdit(); },
              ),
              ListTile(
                leading: const Icon(Icons.delete_rounded, color: AppTheme.error),
                title: const Text('Delete for everyone', style: TextStyle(color: AppTheme.error)),
                onTap: () { Navigator.pop(ctx); onDelete(); },
              ),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _LivePhqQuestionnaireSheet extends StatefulWidget {
  final String chatId;
  final String messageId;

  const _LivePhqQuestionnaireSheet({
    required this.chatId,
    required this.messageId,
  });

  @override
  State<_LivePhqQuestionnaireSheet> createState() => _LivePhqQuestionnaireSheetState();
}

class _LivePhqQuestionnaireSheetState extends State<_LivePhqQuestionnaireSheet> {
  int _currentIndex = 0;
  final List<int> _answers = List.filled(16, -1);
  bool _isSubmitting = false;

  final List<String> _questions = [
    "Over the last 2 weeks, how often have you had little interest or pleasure in doing things?",
    "Feeling down, depressed, or hopeless?",
    "Trouble falling or staying asleep, or sleeping too much?",
    "Feeling tired or having little energy?",
    "Poor appetite or overeating?",
    "Feeling bad about yourself—or that you are a failure?",
    "Trouble concentrating on things, such as reading?",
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

  final List<String> _options = [
    "Not at all",
    "Several days",
    "More than half the days",
    "Nearly every day"
  ];

  void _onOptionSelected(int index) {
    setState(() {
      _answers[_currentIndex] = index;
    });

    if (_currentIndex < 15) {
      Future.delayed(const Duration(milliseconds: 250), () {
        if (mounted) {
          setState(() {
            _currentIndex++;
          });
        }
      });
    } else {
      _submitAssessment();
    }
  }

  void _previousQuestion() {
    if (_currentIndex > 0) {
      setState(() {
        _currentIndex--;
      });
    }
  }

  void _submitAssessment() async {
    setState(() => _isSubmitting = true);
    
    final totalScore = _answers.fold<int>(0, (sum, val) => sum + (val >= 0 ? val : 0));
    
    String severity;
    if (totalScore <= 4) {
      severity = 'Minimal';
    } else if (totalScore <= 9) {
      severity = 'Mild';
    } else if (totalScore <= 14) {
      severity = 'Moderate';
    } else if (totalScore <= 19) {
      severity = 'Moderately Severe';
    } else {
      severity = 'Severe';
    }

    try {
      final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
      
      // 1. Complete the phq message request in the chat conversation
      await DatabaseService().completePhqRequest(
        widget.chatId,
        widget.messageId,
        totalScore,
        severity,
        _answers,
      );

      // 2. Also register this clinical assessment in patient history
      await DatabaseService().saveAssessment(uid, {
        'score': totalScore,
        'severity': severity,
        'answers': _answers,
        'source': 'Therapist Request',
        'timestamp': DateTime.now().toIso8601String(),
      });

      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error submitting assessment: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isSubmitting) {
      return const SizedBox(
        height: 350,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: AppTheme.primary),
              SizedBox(height: 20),
              Text('Submitting diagnostics to therapist...', style: TextStyle(color: AppTheme.textLight, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      );
    }

    final double progress = (_currentIndex + 1) / 16.0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (_currentIndex > 0)
                IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, color: AppTheme.secondary, size: 20),
                  onPressed: _previousQuestion,
                ),
              const Expanded(
                child: Center(
                  child: Text(
                    'Clinical Assessment',
                    style: TextStyle(color: AppTheme.textLight, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: AppTheme.secondary),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              backgroundColor: AppTheme.surface,
              valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.primary),
              minHeight: 6,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Question ${_currentIndex + 1} of 16',
                style: const TextStyle(color: AppTheme.secondary, fontSize: 12, fontWeight: FontWeight.bold),
              ),
              Text(
                '${(progress * 100).toInt()}% completed',
                style: const TextStyle(color: AppTheme.secondary, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 28),
          Container(
            constraints: const BoxConstraints(minHeight: 80),
            child: Text(
              _questions[_currentIndex],
              style: const TextStyle(color: AppTheme.textLight, fontSize: 16, fontWeight: FontWeight.w600, height: 1.4),
            ),
          ),
          const SizedBox(height: 20),
          Column(
            children: List.generate(4, (i) {
              final isSelected = _answers[_currentIndex] == i;
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => _onOptionSelected(i),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: isSelected ? AppTheme.primary.withOpacity(0.12) : AppTheme.surface,
                    side: BorderSide(
                      color: isSelected ? AppTheme.primary : AppTheme.secondary.withOpacity(0.2),
                      width: isSelected ? 1.5 : 1,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _options[i],
                      style: TextStyle(
                        color: isSelected ? AppTheme.primary : AppTheme.textLight,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

class _ClinicalNotesSheet extends StatefulWidget {
  final String chatId;
  final String currentUid;
  final String otherName;

  const _ClinicalNotesSheet({
    required this.chatId,
    required this.currentUid,
    required this.otherName,
  });

  @override
  State<_ClinicalNotesSheet> createState() => _ClinicalNotesSheetState();
}

class _ClinicalNotesSheetState extends State<_ClinicalNotesSheet> {
  final TextEditingController _notesController = TextEditingController();
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadNotes();
  }

  Future<void> _loadNotes() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('conversations')
          .doc(widget.chatId)
          .collection('notes')
          .doc('clinical_note')
          .get();

      if (doc.exists && mounted) {
        final data = doc.data();
        if (data != null) {
          _notesController.text = data['text'] ?? '';
        }
      }
    } catch (_) {}
    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _saveNotes() async {
    setState(() => _isSaving = true);
    try {
      await FirebaseFirestore.instance
          .collection('conversations')
          .doc(widget.chatId)
          .collection('notes')
          .doc('clinical_note')
          .set({
        'text': _notesController.text.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
        'therapistId': widget.currentUid,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Clinical notes updated successfully.')),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving notes: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: 24,
        right: 24,
        top: 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.assignment_rounded, color: AppTheme.primary),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Clinical Follow-up Notes',
                        style: TextStyle(
                          color: AppTheme.textLight,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Patient: ${widget.otherName}',
                        style: const TextStyle(
                          color: AppTheme.secondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: AppTheme.secondary),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Text(
              'Use this space to document clinical assessments, therapeutic notes, and follow-up plans. These notes are secure and private.',
              style: TextStyle(color: AppTheme.secondary, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 16),
            if (_isLoading)
              const SizedBox(
                height: 150,
                child: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
              )
            else ...[
              Container(
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: TextField(
                  controller: _notesController,
                  maxLines: 8,
                  autofocus: true,
                  style: const TextStyle(color: AppTheme.textLight, fontSize: 14),
                  decoration: const InputDecoration(
                    hintText: 'Enter clinical observations and follow-up notes here...',
                    hintStyle: TextStyle(color: AppTheme.secondary),
                    border: OutlineInputBorder(borderSide: BorderSide.none),
                    contentPadding: EdgeInsets.all(16),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _saveNotes,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: _isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(color: AppTheme.background, strokeWidth: 2),
                        )
                      : const Text(
                          'Save Note',
                          style: TextStyle(
                            color: AppTheme.background,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                ),
              ),
            ],
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}
