import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Erreur déjà traduite en français, prête à être affichée à l'utilisateur.
class ErreurAuth implements Exception {
  final String message;
  const ErreurAuth(this.message);

  @override
  String toString() => message;
}

/// Gère les comptes (Firebase Auth) et la création du profil (Firestore).
///
/// Sur le plan Spark, l'identifiant est l'e-mail. Le téléphone est stocké
/// dans le profil. La connexion par code SMS viendra avec le plan Blaze.
class AuthRepository {
  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  AuthRepository(this._auth, this._db);

  Future<void> inscrire({
    required String nom,
    required String telephone,
    required String email,
    required String motDePasse,
  }) async {
    // Firebase met l'e-mail en minuscules dans le jeton : on fait pareil,
    // sinon la règle "email == token.email" refuserait le profil.
    final emailPropre = email.trim().toLowerCase();

    UserCredential compte;
    try {
      compte = await _auth.createUserWithEmailAndPassword(
          email: emailPropre, password: motDePasse);
    } on FirebaseAuthException catch (e) {
      throw ErreurAuth(_message(e.code));
    }

    try {
      await _db.collection('utilisateurs').doc(compte.user!.uid).set({
        'nom': nom.trim(),
        'telephone': telephone.trim(),
        'email': emailPropre,
        'creeLe': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // Pas de compte sans profil : on annule la création du compte.
      await compte.user?.delete();
      throw const ErreurAuth(
          'Inscription impossible pour le moment. Réessaie dans un instant.');
    }
  }

  Future<void> connecter(
      {required String email, required String motDePasse}) async {
    try {
      await _auth.signInWithEmailAndPassword(
          email: email.trim().toLowerCase(), password: motDePasse);
    } on FirebaseAuthException catch (e) {
      throw ErreurAuth(_message(e.code));
    }
  }

  Future<void> deconnecter() => _auth.signOut();

  /// Envoie un lien de réinitialisation par e-mail (gratuit sur Spark).
  /// On ne révèle jamais si l'e-mail a un compte ou non.
  Future<void> envoyerLienReinitialisation(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim().toLowerCase());
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') return;
      throw ErreurAuth(_message(e.code));
    }
  }

  String _message(String code) {
    switch (code) {
      case 'invalid-email':
        return 'Cette adresse e-mail n\'est pas valide.';
      case 'user-disabled':
        return 'Ce compte a été désactivé. Contacte le support.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'E-mail ou mot de passe incorrect.';
      case 'email-already-in-use':
        return 'Un compte existe déjà avec cet e-mail.';
      case 'password-does-not-meet-requirements':
        return 'Mot de passe trop faible : 8 caractères minimum avec une majuscule, une minuscule, un chiffre et un caractère spécial.';
      case 'weak-password':
        return 'Mot de passe trop faible (8 caractères minimum).';
      case 'network-request-failed':
        return 'Pas de connexion internet. Vérifie ton réseau.';
      case 'too-many-requests':
        return 'Trop de tentatives. Réessaie dans quelques minutes.';
      default:
        return 'Une erreur est survenue. Réessaie.';
    }
  }
}
