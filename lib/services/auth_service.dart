import 'package:cloud_firestore/cloud_firestore.dart'; 
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

class AuthService {
  final FirebaseAuth _firebaseAuth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance; 
  final GoogleSignIn _googleSignIn = GoogleSignIn(); 


  Stream<User?> get authStateChanges => _firebaseAuth.authStateChanges();

  User? get currentUser => _firebaseAuth.currentUser;

  Future<User?> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _firebaseAuth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      return credential.user;
    } on FirebaseAuthException catch (error) {
      throw _mapAuthError(error);
    }
  }

  Future<User?> signUp({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _firebaseAuth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      final user = credential.user;
      if (user != null) {
        await _firestore.collection('users').doc(user.uid).set({
          'uid': user.uid,
          'email': user.email,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      return user;
    } on FirebaseAuthException catch (error) {
      throw _mapAuthError(error);
    }
  }

Future<User?> signInWithGoogle() async {
  try {
    final googleUser = await _googleSignIn.signIn();
    if (googleUser == null) {
      // L'utilisateur a annulé la sélection de compte
      return null;
    }

    final googleAuth = await googleUser.authentication;

    final credential = GoogleAuthProvider.credential(
      accessToken: googleAuth.accessToken,
      idToken: googleAuth.idToken,
    );

    final userCredential = await _firebaseAuth.signInWithCredential(credential);
    final user = userCredential.user;

    if (user != null) {
      await _firestore.collection('users').doc(user.uid).set({
        'uid': user.uid,
        'email': user.email,
        'displayName': user.displayName,
        'photoUrl': user.photoURL,
        'createdAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }

    return user;
  } on FirebaseAuthException catch (error) {
    throw _mapAuthError(error);
  }
}

Future<void> updateProfile({
  required String displayName,
  String? phone,
}) async {
  final user = _firebaseAuth.currentUser;
  if (user == null) throw 'Aucun utilisateur connecté.';

  try {
    await user.updateDisplayName(displayName);
    await user.reload();

    await _firestore.collection('users').doc(user.uid).set({
      'displayName': displayName,
      if (phone != null) 'phone': phone,
    }, SetOptions(merge: true));
  } catch (e) {
    throw 'Impossible de mettre à jour le profil.';
  }
}

Future<void> changePassword({
  required String currentPassword,
  required String newPassword,
}) async {
  final user = _firebaseAuth.currentUser;
  if (user == null || user.email == null) {
    throw 'Aucun utilisateur connecté.';
  }

  try {
    // Ré-authentification obligatoire avant un changement de mot de passe
    final credential = EmailAuthProvider.credential(
      email: user.email!,
      password: currentPassword,
    );
    await user.reauthenticateWithCredential(credential);
    await user.updatePassword(newPassword);
  } on FirebaseAuthException catch (error) {
    throw _mapAuthError(error);
  }
}

Future<Map<String, dynamic>?> getUserProfile() async {
  final user = _firebaseAuth.currentUser;
  if (user == null) return null;
  final doc = await _firestore.collection('users').doc(user.uid).get();
  return doc.data();
}

Future<void> signOut() async {
  await _googleSignIn.signOut();
  await _firebaseAuth.signOut();
}


  String _mapAuthError(FirebaseAuthException error) {
    switch (error.code) {
      case 'user-not-found':
        return 'Aucun compte ne correspond à cet email.';
      case 'wrong-password':
        return 'Mot de passe incorrect.';
      case 'invalid-email':
        return 'Adresse email invalide.';
      case 'email-already-in-use':
        return 'Un compte existe déjà avec cet email.';
      case 'weak-password':
        return 'Le mot de passe doit contenir au moins 6 caractères.';
      case 'invalid-credential':
        return 'Identifiants incorrects.';
      case 'requires-recent-login':
        return 'Merci de vous reconnecter avant de refaire cette action.';
      case 'wrong-password':
        return 'Le mot de passe actuel est incorrect.';
      default:
        return 'Une erreur est survenue : ${error.message ?? 'inconnue'}';
    }
  }
}
