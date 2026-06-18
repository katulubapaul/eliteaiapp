import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'database_service.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // Track the current user via a stream
  Stream<User?> get user => _auth.authStateChanges();

  // Sign in with email and password
  Future<UserCredential?> signInWithEmail(String email, String password) async {
    try {
      return await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
    } catch (e) {
      debugPrint('Sign-in Error: $e');
      rethrow;
    }
  }

  // Register with email and password
  Future<UserCredential?> signUpWithEmail(String email, String password) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      return credential;
    } catch (e) {
      debugPrint('Sign-up Error: $e');
      rethrow;
    }
  }

  // Send password reset email
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } catch (e) {
      debugPrint('Password Reset Error: $e');
      rethrow;
    }
  }

  // Sign out
  Future<void> signOut() async {
    await _auth.signOut();
  }

  // Get current user UID
  String? get currentUid => _auth.currentUser?.uid;

  // Permanently delete the user account
  Future<void> deleteAuthUser() async {
    try {
      final user = _auth.currentUser;
      if (user != null) {
        await user.delete();
      }
    } on FirebaseAuthException catch (e) {
      if (e.code == 'requires-recent-login') {
        throw 'reauthentication-required';
      }
      rethrow;
    } catch (e) {
      debugPrint('Auth Deletion Error: $e');
      rethrow;
    }
  }

  // Check if the current session is fresh enough for sensitive operations (e.g., account deletion)
  bool isSessionRecent() {
    final user = _auth.currentUser;
    if (user == null) return false;
    
    final lastSignIn = user.metadata.lastSignInTime;
    if (lastSignIn == null) return false;
    
    // Firebase usually requires re-authentication if the session is older than 5 minutes.
    // We check for 4 minutes to be safe.
    final diff = DateTime.now().difference(lastSignIn);
    return diff.inMinutes < 4;
  }
}
