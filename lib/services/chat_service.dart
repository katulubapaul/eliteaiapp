import 'package:cloud_firestore/cloud_firestore.dart';

class ChatService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Future<void> deleteChatHistory(String chatId) async {
    try {
      // Get all messages in the subcollection
      final messages = await _firestore
          .collection('chats')
          .doc(chatId)
          .collection('messages')
          .get();

      // Batch delete for efficiency
      final batch = _firestore.batch();
      for (var doc in messages.docs) {
        batch.delete(doc.reference);
      }
      
      // Execute the batch
      await batch.commit();

      // Finally, delete the parent chat document or mark it as 'cleared'
      await _firestore.collection('chats').doc(chatId).delete();
    } catch (e) {
      print('Error deleting chat history: $e');
      rethrow;
    }
  }
}
