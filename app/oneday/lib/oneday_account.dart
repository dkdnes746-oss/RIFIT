import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'firebase_options.dart';

enum OnedayRole {
  worker('구직자'),
  employer('사장님');

  const OnedayRole(this.label);
  final String label;
}

class OnedayAccount {
  const OnedayAccount(this.uid, {this.role});

  final String uid;
  final OnedayRole? role;
}

abstract interface class OnedayAccountGateway {
  Future<OnedayAccount?> restore();
  Future<OnedayAccount> signIn(String email, String password);
  Future<OnedayAccount> register(String email, String password);
  Future<OnedayAccount> chooseRole(OnedayRole role);
  Future<void> signOut();
}

class FirebaseAccountGateway implements OnedayAccountGateway {
  FirebaseAccountGateway._(this._auth, this._store);

  final FirebaseAuth _auth;
  final FirebaseFirestore _store;

  static Future<OnedayAccountGateway> connectProduction() async {
    final app = await initializeOnedayFirebaseApp();
    return FirebaseAccountGateway._(
      FirebaseAuth.instanceFor(app: app),
      FirebaseFirestore.instanceFor(app: app),
    );
  }

  static Future<OnedayAccountGateway> connectEmulator() async {
    const appName = 'oneday-auth-emulator';
    final existing = Firebase.apps.where((app) => app.name == appName);
    final app = existing.isNotEmpty
        ? existing.first
        : await Firebase.initializeApp(
            name: appName,
            options: const FirebaseOptions(
              apiKey: 'demo-oneday-local-key',
              appId: '1:123456789000:web:706e65646179',
              messagingSenderId: '123456789000',
              projectId: 'demo-oneday',
            ),
          );

    final auth = FirebaseAuth.instanceFor(app: app);
    await auth.useAuthEmulator('127.0.0.1', 19099);
    // A restored web session can make an Auth request before the emulator is
    // attached. Keep demo credentials in memory and restore only the role.
    if (kIsWeb) await auth.setPersistence(Persistence.NONE);

    final store = FirebaseFirestore.instanceFor(app: app)
      ..settings = const Settings(persistenceEnabled: false)
      ..useFirestoreEmulator('127.0.0.1', 18089);
    return FirebaseAccountGateway._(auth, store);
  }

  DocumentReference<Map<String, dynamic>> _profile(String uid) =>
      _store.collection('accountProfiles').doc(uid);

  OnedayRole? _savedRole(Map<String, dynamic>? data) => switch (data?['role']) {
    'worker' => OnedayRole.worker,
    'employer' => OnedayRole.employer,
    _ => null,
  };

  Future<OnedayAccount> _load(User user) async {
    final profile = await _profile(user.uid)
        .get(const GetOptions(source: Source.server));
    return OnedayAccount(user.uid, role: _savedRole(profile.data()));
  }

  @override
  Future<OnedayAccount?> restore() async {
    final user = await _auth.authStateChanges().first;
    return user == null ? null : _load(user);
  }

  @override
  Future<OnedayAccount> signIn(String email, String password) async {
    final result = await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
    return _load(result.user!);
  }

  @override
  Future<OnedayAccount> register(String email, String password) async {
    final result = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    return OnedayAccount(result.user!.uid);
  }

  @override
  Future<OnedayAccount> chooseRole(OnedayRole role) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('An account must be signed in.');

    final profile = _profile(uid);
    final saved = await _store.runTransaction((transaction) async {
      final current = await transaction.get(profile);
      if (current.exists) {
        final existingRole = _savedRole(current.data());
        if (existingRole == null) throw StateError('Invalid account profile.');
        return existingRole;
      }
      transaction.set(profile, {'role': role.name});
      return role;
    });
    return OnedayAccount(uid, role: saved);
  }

  @override
  Future<void> signOut() => _auth.signOut();
}
