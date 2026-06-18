import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

class DatabaseService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Save/Update user profile
  Future<void> saveUserProfile(String uid, Map<String, dynamic> data) async {
    try {
      await _db.collection('users').doc(uid).set(
        data,
        SetOptions(merge: true),
      );
    } catch (e) {
      debugPrint('Firestore Error: $e');
      rethrow;
    }
  }

  // Get user profile
  Future<DocumentSnapshot> getUserProfile(String uid) async {
    return await _db.collection('users').doc(uid).get();
  }

  // Stream of user profile
  Stream<DocumentSnapshot> userStream(String uid) {
    return _db.collection('users').doc(uid).snapshots();
  }

  // Fetch recent assessments for a user, ordered by timestamp (newest first)
  Future<List<Map<String, dynamic>>> getRecentAssessments(String uid, {int limit = 5}) async {
    try {
      final snapshot = await _db
          .collection('users')
          .doc(uid)
          .collection('assessments')
          .orderBy('serverTimestamp', descending: true)
          .limit(limit)
          .get();
      
      return snapshot.docs.map((doc) => doc.data()).toList();
    } catch (e) {
      debugPrint('Firestore Error (getRecentAssessments): $e');
      return [];
    }
  }

  // Fetch Next of Kin from subcollection
  Future<List<Map<String, dynamic>>> getNextOfKin(String uid) async {
    try {
      final snapshot = await _db.collection('users').doc(uid).collection('nextOfKin').get();
      return snapshot.docs.map((doc) => doc.data()).toList();
    } catch (e) {
      debugPrint('Firestore Error (getNextOfKin): $e');
      return [];
    }
  }

  // Save Next of Kin to subcollection (overwrites existing list for consistency)
  Future<void> saveNextOfKin(String uid, List<Map<String, dynamic>> nokList) async {
    try {
      final nokRef = _db.collection('users').doc(uid).collection('nextOfKin');
      
      // 1. Delete existing contacts in subcollection to ensure sync
      final existing = await nokRef.get();
      final batch = _db.batch();
      for (var doc in existing.docs) {
        batch.delete(doc.reference);
      }
      
      // 2. Add new contacts
      for (var i = 0; i < nokList.length; i++) {
        final docRef = nokRef.doc(i.toString()); // Use index as ID for easy management
        batch.set(docRef, nokList[i]);
      }
      
      await batch.commit();
    } catch (e) {
      debugPrint('Firestore Error (saveNextOfKin): $e');
      rethrow;
    }
  }

  // Update the main user document with the last assessment date
  Future<void> saveAssessment(String uid, Map<String, dynamic> data) async {
    try {
      final now = DateTime.now();
      
      // 1. Save to subcollection: users/{uid}/assessments/
      await _db.collection('users').doc(uid).collection('assessments').add({
        ...data,
        'serverTimestamp': FieldValue.serverTimestamp(),
      });

      // 2. Update the main user document with the last assessment date
      await _db.collection('users').doc(uid).update({
        'lastPHQAdsDate': now.toIso8601String(),
      });
      
    } catch (e) {
      debugPrint('Firestore Error: $e');
      rethrow;
    }
  }

  // Deprecated: Moving to saveAssessment for subcollection structure
  Future<void> saveCheckIn(String uid, Map<String, dynamic> data) async {
    return saveAssessment(uid, data);
  }

  // Wipes all user data from Firestore (Main doc + all subcollections)
  Future<void> deleteUserHistory(String uid) async {
    try {
      final userDoc = _db.collection('users').doc(uid);
      
      // List of subcollections to wipe
      final subcollections = ['assessments', 'checkins', 'nextOfKin'];
      
      for (final sub in subcollections) {
        final collection = await userDoc.collection(sub).get();
        for (final doc in collection.docs) {
          await doc.reference.delete();
        }
      }

      // 3. Delete the main profile document
      await userDoc.delete();
      
      debugPrint('Firestore data wiped absolutely for user: $uid');
    } catch (e) {
      debugPrint('Firestore Wipe Error: $e');
      rethrow;
    }
  }

  // Get all verified experts
  Stream<QuerySnapshot> getVerifiedTherapists() {
    return _db.collection('users')
        .where('role', isEqualTo: 'expert')
        .where('profile.isVerified', isEqualTo: true)
        .snapshots();
  }

  // Get all therapists (Admin only)
  Stream<QuerySnapshot> getAllTherapists() {
    return _db.collection('users')
        .where('role', isEqualTo: 'expert')
        .snapshots();
  }

  // Update therapist status (Admin only)
  Future<void> updateTherapistStatus(String uid, {bool? isVerified, bool? isSuspended}) async {
    final Map<String, dynamic> updates = {};
    if (isVerified != null) updates['profile.isVerified'] = isVerified;
    if (isSuspended != null) updates['isSuspended'] = isSuspended;

    if (updates.isNotEmpty) {
      await _db.collection('users').doc(uid).update(updates);
    }
  }

  // --- Messaging (1-on-1) ---

  // Start or retrieve a conversation
  Future<String> startConversation(String currentUid, String otherUid) async {
    // Check if conversation already exists
    final existing = await _db.collection('conversations')
        .where('participants', arrayContains: currentUid)
        .get();

    for (var doc in existing.docs) {
      final participants = List<String>.from(doc['participants']);
      if (participants.contains(otherUid)) {
        return doc.id;
      }
    }

    // Create new conversation
    final ref = await _db.collection('conversations').add({
      'participants': [currentUid, otherUid],
      'createdAt': FieldValue.serverTimestamp(),
      'lastMessage': '',
      'lastMessageAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  // Get active conversations
  Stream<QuerySnapshot> getConversations(String uid) {
    return _db.collection('conversations')
        .where('participants', arrayContains: uid)
        .snapshots();
  }

  // Get messages for a conversation
  Stream<QuerySnapshot> getMessages(String chatId) {
    return _db.collection('conversations').doc(chatId)
        .collection('messages')
        .orderBy('timestamp', descending: true)
        .snapshots();
  }

  // Send a private message (updated with unread tracking & reply support)
  Future<void> sendPrivateMessage(String chatId, String senderId, String text, {Map<String, dynamic>? replyTo}) async {
    final batch = _db.batch();
    
    final msgRef = _db.collection('conversations').doc(chatId).collection('messages').doc();
    batch.set(msgRef, {
      'senderId': senderId,
      'text': text,
      'timestamp': FieldValue.serverTimestamp(),
      'isEdited': false,
      'isDeleted': false,
      'status': 'sent',
      if (replyTo != null) 'replyTo': replyTo,
    });

    final chatRef = _db.collection('conversations').doc(chatId);
    
    // Increment unread count for the other participant
    final chatDoc = await chatRef.get();
    final participants = List<String>.from(chatDoc['participants']);
    final Map<String, dynamic> chatUpdates = {
      'lastMessage': text,
      'lastMessageAt': FieldValue.serverTimestamp(),
    };
    
    for (String pId in participants) {
      if (pId != senderId) {
        chatUpdates['unreadCount_$pId'] = FieldValue.increment(1);
      }
    }

    batch.update(chatRef, chatUpdates);
    await batch.commit();
  }

  // Send a live PHQ-ADS assessment request
  Future<void> sendPhqRequest(String chatId, String senderId) async {
    final batch = _db.batch();
    
    final msgRef = _db.collection('conversations').doc(chatId).collection('messages').doc();
    batch.set(msgRef, {
      'senderId': senderId,
      'text': 'Please complete this live PHQ-ADS assessment.',
      'type': 'phq_request',
      'status': 'pending',
      'timestamp': FieldValue.serverTimestamp(),
      'isEdited': false,
      'isDeleted': false,
    });

    final chatRef = _db.collection('conversations').doc(chatId);
    
    // Increment unread count for the other participant
    final chatDoc = await chatRef.get();
    final participants = List<String>.from(chatDoc['participants']);
    final Map<String, dynamic> chatUpdates = {
      'lastMessage': 'Sent PHQ-ADS Request',
      'lastMessageAt': FieldValue.serverTimestamp(),
    };
    
    for (String pId in participants) {
      if (pId != senderId) {
        chatUpdates['unreadCount_$pId'] = FieldValue.increment(1);
      }
    }

    batch.update(chatRef, chatUpdates);
    await batch.commit();
  }

  // Complete a live PHQ-ADS assessment request
  Future<void> completePhqRequest(String chatId, String messageId, int score, String severity, List<int> answers) async {
    await _db.collection('conversations').doc(chatId)
        .collection('messages').doc(messageId).update({
      'status': 'completed',
      'score': score,
      'severity': severity,
      'answers': answers,
      'completedAt': FieldValue.serverTimestamp(),
    });
  }

  // Mark all messages in a conversation as read
  Future<void> markAsRead(String chatId, String uid) async {
    final batch = _db.batch();
    
    // 1. Reset unread count
    final chatRef = _db.collection('conversations').doc(chatId);
    batch.update(chatRef, {
      'unreadCount_$uid': 0,
    });

    // 2. Mark incoming messages as read
    final unreadMsgs = await _db.collection('conversations').doc(chatId)
        .collection('messages')
        .where('status', isEqualTo: 'sent')
        .get();

    for (var doc in unreadMsgs.docs) {
      if (doc.data()['senderId'] != uid) {
        batch.update(doc.reference, {'status': 'read'});
      }
    }

    // Also handle old messages that might not have a status field
    final legacyMsgs = await _db.collection('conversations').doc(chatId)
        .collection('messages')
        .where('senderId', isNotEqualTo: uid)
        .get();
        
    for (var doc in legacyMsgs.docs) {
      final data = doc.data();
      if (!data.containsKey('status') || data['status'] == null) {
        batch.update(doc.reference, {'status': 'read'});
      }
    }

    await batch.commit();
  }

  // Edit a message
  Future<void> editPrivateMessage(String chatId, String messageId, String newText) async {
    await _db.collection('conversations').doc(chatId)
        .collection('messages').doc(messageId).update({
      'text': newText,
      'isEdited': true,
      'editedAt': FieldValue.serverTimestamp(),
    });
  }

  // Delete a specific message (for both sides, but show "deleted" label)
  Future<void> deletePrivateMessage(String chatId, String messageId) async {
    await _db.collection('conversations').doc(chatId)
        .collection('messages').doc(messageId).update({
      'text': 'This message was deleted',
      'isDeleted': true,
    });
  }

  // Delete conversation for both ends
  Future<void> deleteConversation(String chatId) async {
    // Delete messages sub-collection
    final messages = await _db.collection('conversations').doc(chatId).collection('messages').get();
    final batch = _db.batch();
    for (var msg in messages.docs) {
      batch.delete(msg.reference);
    }
    // Delete main conversation doc
    batch.delete(_db.collection('conversations').doc(chatId));
    await batch.commit();
  }

  // ─── Call Signaling ─────────────────────────────────────────────────────────

  /// Listen for incoming calls addressed to [uid] with status 'ringing'.
  Stream<QuerySnapshot> listenForIncomingCalls(String uid) {
    return _db.collection('calls')
        .where('calleeId', isEqualTo: uid)
        .where('status', isEqualTo: 'ringing')
        .snapshots();
  }

  /// Stream all call history records for a given chat.
  /// Note: We sort in-memory in the UI to avoid mandatory composite index requirements.
  Stream<QuerySnapshot> streamCallHistory(String chatId) {
    return _db
        .collection('calls')
        .where('chatId', isEqualTo: chatId)
        .snapshots();
  }

  /// Update the status of a call document.
  Future<void> updateCallStatus(String callId, String status) async {
    await _db.collection('calls').doc(callId).update({'status': status});
  }

  /// Get a single call document snapshot.
  Future<DocumentSnapshot> getCallDoc(String callId) async {
    return await _db.collection('calls').doc(callId).get();
  }

  /// Mark a call as 'declined' — used when declining or timing out.
  Future<void> declineCall(String callId) async {
    await _db.collection('calls').doc(callId).update({
      'status': 'declined',
      'historyStatus': 'declined',
      'durationSeconds': 0,
      'endedAt': FieldValue.serverTimestamp(),
    });
  }
}
