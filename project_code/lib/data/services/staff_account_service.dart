import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// M29 — creates the LOGIN of a new staff account (free Spark plan, no
/// Admin SDK / Cloud Functions).
///
/// Firebase signs in whoever `createUserWithEmailAndPassword` creates, so
/// it runs on a second, private Firebase app: the Admin stays signed in
/// on the main app and the new user is signed in only on the helper app,
/// then signed out again.
class StaffAccountService {
  StaffAccountService();

  static const String _appName = 'staff-accounts';

  Future<FirebaseAuth> _auth() async {
    final existing = Firebase.apps.where((a) => a.name == _appName);
    final app = existing.isNotEmpty
        ? existing.first
        : await Firebase.initializeApp(
            name: _appName,
            options: Firebase.app().options,
          );
    final auth = FirebaseAuth.instanceFor(app: app);
    // Web: never keep this helper session in browser storage.
    if (kIsWeb) await auth.setPersistence(Persistence.NONE);
    return auth;
  }

  /// Creates the login and returns its uid.
  Future<String> createLogin({
    required String email,
    required String password,
    required String name,
  }) async {
    final auth = await _auth();
    final cred = await auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    final user = cred.user;
    if (user == null) throw StateError('No user after sign-up');
    await user.updateDisplayName(name);
    return user.uid;
  }

  /// Profile could not be saved → remove the half-created login.
  Future<void> discard() async {
    final auth = await _auth();
    await auth.currentUser?.delete();
    await auth.signOut();
  }

  /// Done → sign the helper app out.
  Future<void> finish() async => (await _auth()).signOut();
}
