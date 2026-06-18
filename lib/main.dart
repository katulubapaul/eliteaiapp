import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'theme/app_theme.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/patient_splash_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/wellness/wellness_shell.dart';
import 'screens/expert/verification_pending_screen.dart';
import 'screens/expert/therapist_dashboard.dart';
import 'screens/admin/admin_auth_wrapper.dart';
import 'screens/call/incoming_call_screen.dart';
import 'services/auth_service.dart';
import 'services/database_service.dart';
import 'firebase_options.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
/// Global navigator key — lets the call listener push overlays from anywhere.
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: ".env");
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(const EliteAIApp());
}

class EliteAIApp extends StatelessWidget {
  const EliteAIApp({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: AuthService().user,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const MaterialApp(
            home: Scaffold(backgroundColor: AppTheme.background),
            debugShowCheckedModeBanner: false,
          );
        }

        final user = snapshot.data;
        return MaterialApp(
          key: ValueKey(user?.uid ?? 'unauth'),
          navigatorKey: user == null ? null : navigatorKey,          // ← dynamically supplied to avoid logout routing state retention
          title: 'ELITE AI',
          theme: AppTheme.darkTheme,
          home: user == null
              ? const LoginScreen()
              : (kIsWeb
                  ? AdminAuthWrapper(user: user)
                  : AuthWrapper(user: user)),
          debugShowCheckedModeBanner: false,
        );
      },
    );
  }
}

/// Handles routing specifically for authenticated users (Splash → Destination)
/// and owns the GLOBAL incoming-call listener for the entire session.
class AuthWrapper extends StatefulWidget {
  final User user;
  const AuthWrapper({super.key, required this.user});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  Widget? _resolvedScreen;
  bool _splashDone = false;
  bool _isExpert = false;

  StreamSubscription<DocumentSnapshot>? _profileSub;
  Timer? _profileTimeoutTimer;

  // ─── Global incoming-call listener ───────────────────────────────────────────
  StreamSubscription<QuerySnapshot>? _incomingCallSub;
  final Set<String> _shownCallIds = {};

  @override
  void initState() {
    super.initState();
    _listenToProfile();
    _startGlobalCallListener(widget.user.uid);
  }

  // ─── Global Call Listener ─────────────────────────────────────────────────────
  // Placed here (AuthWrapper) so it persists for the ENTIRE session, no matter
  // which screen the user has navigated to.

  void _startGlobalCallListener(String uid) {
    _incomingCallSub =
        DatabaseService().listenForIncomingCalls(uid).listen((snap) async {
      for (final callDoc in snap.docs) {
        final callId = callDoc.id;
        if (_shownCallIds.contains(callId)) continue;
        _shownCallIds.add(callId); // mark before any await

        final data = callDoc.data() as Map<String, dynamic>;

        // Resolve caller name
        String callerName = 'Unknown';
        try {
          final callerDoc = await FirebaseFirestore.instance
              .collection('users')
              .doc(data['callerId'])
              .get();
          final profile = callerDoc.data()?['profile'] as Map<String, dynamic>?;
          final raw = profile?['fullName'] ?? profile?['name'] ?? '';
          callerName = raw.toString().trim().isEmpty ? 'Unknown' : raw.toString().split(' ').first;
        } catch (_) {}

        // Push IncomingCallScreen on top of whatever is currently showing
        final ctx = navigatorKey.currentContext;
        if (ctx == null) continue;

        await navigatorKey.currentState?.push(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => IncomingCallScreen(
              callId: callId,
              callerName: callerName,
              isVideo: data['type'] == 'video',
              chatId: data['chatId'] ?? '',
            ),
          ),
        );
        break; // handle one at a time
      }
    });
  }

  // ─── Profile / Role listener ─────────────────────────────────────────────────

  void _listenToProfile() {
    _profileTimeoutTimer = Timer(const Duration(seconds: 10), () {
      if (mounted && _resolvedScreen == null) {
        _resolveScreen(_errorScreen(
            message:
                'Profile not found. Please contact support or try logging in again.'));
      }
    });

    _profileSub = DatabaseService().userStream(widget.user.uid).listen(
      _handleProfile,
      onError: (_) {
        _profileTimeoutTimer?.cancel();
        _resolveScreen(_errorScreen());
      },
    );
  }

  void _handleProfile(DocumentSnapshot snap) {
    if (!snap.exists) {
      // Keep waiting for profile document to be created (e.g. during registration)
      return;
    }

    _profileTimeoutTimer?.cancel();

    final data = snap.data() as Map<String, dynamic>;
    final bool complete = data['isProfileComplete'] ?? false;
    final String? role = data['role'] as String?;

    if (!complete && role == null) {
      AuthService().signOut();
      return;
    }

    if (role == 'expert') {
      setState(() {
        _isExpert = true;
        _splashDone = true;
      });
      final profile = data['profile'] as Map<String, dynamic>?;
      final bool isVerified = profile?['isVerified'] ?? false;
      _resolveScreen(
          isVerified ? const TherapistDashboard() : const VerificationPendingScreen());
    } else {
      setState(() => _isExpert = false);
      _resolveScreen(const ChatScreen());
    }
  }

  void _resolveScreen(Widget screen) {
    if (!mounted) return;
    setState(() => _resolvedScreen = screen);
  }

  Widget _errorScreen(
          {String message =
              'Network error. Please check your connection.'}) =>
      Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, color: AppTheme.error, size: 48),
                const SizedBox(height: 16),
                Text(
                  message,
                  style: const TextStyle(color: AppTheme.textLight),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => AuthService().signOut(),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary),
                  child: const Text('Sign Out & Try Again',
                      style: TextStyle(color: AppTheme.background)),
                ),
              ],
            ),
          ),
        ),
      );

  @override
  void dispose() {
    _profileTimeoutTimer?.cancel();
    _profileSub?.cancel();
    _incomingCallSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_resolvedScreen == null) {
      return const Scaffold(
        backgroundColor: AppTheme.background,
        body: Center(
          child: Hero(
            tag: 'app_logo',
            child: Icon(Icons.spa_outlined, color: AppTheme.primary, size: 48),
          ),
        ),
      );
    }

    Widget activeChild;
    if (_isExpert || _splashDone) {
      activeChild = _resolvedScreen!;
    } else {
      activeChild = PatientSplashScreen(
        onMinimumShown: () {
          if (mounted) setState(() => _splashDone = true);
        },
      );
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 600),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: activeChild,
    );
  }
}
