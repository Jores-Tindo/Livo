import 'package:cloud_firestore/cloud_firestore.dart';
import '../../domain/entities/profil_utilisateur.dart';
import '../../domain/entities/utilisateur.dart';

/// Lecture et mise à jour du profil dans Firestore (utilisateurs/{uid}).
/// Les règles de sécurité restent la vraie barrière.
class UtilisateurRepository {
  final FirebaseFirestore _db;
  UtilisateurRepository(this._db);

  DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      _db.collection('utilisateurs').doc(uid);

  Stream<ProfilUtilisateur?> surveiller(String uid) {
    return _doc(uid).snapshots().map((snap) {
      final donnees = snap.data();
      if (!snap.exists || donnees == null) return null;
      return ProfilUtilisateur.depuisFirestore(uid, donnees);
    });
  }

  /// Le rôle se choisit une seule fois : les règles refusent tout changement ensuite.
  Future<void> choisirRole(String uid, RoleUtilisateur role) {
    return _doc(uid).update({'role': role.name});
  }

  /// Met à jour nom et téléphone. Pour un livreur, le nom public
  /// (profilsLivreurs/{uid}) suit dans la même opération.
  Future<void> mettreAJourProfil(String uid,
      {required String nom,
      required String telephone,
      bool estLivreur = false}) async {
    final lot = _db.batch();
    lot.update(_doc(uid), {'nom': nom.trim(), 'telephone': telephone.trim()});
    if (estLivreur) {
      final profilPublic = _db.collection('profilsLivreurs').doc(uid);
      if ((await profilPublic.get()).exists) {
        lot.update(profilPublic, {'nom': nom.trim()});
      }
    }
    await lot.commit();
  }
}
