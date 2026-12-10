import 'package:cloud_firestore/cloud_firestore.dart';
import '../../domain/entities/fiche_livreur.dart';

/// Profil public du livreur et lecture de son portefeuille.
/// Les règles n'autorisent le livreur à modifier que nom, photo,
/// véhicule, zones et disponibilité. Le portefeuille est en lecture seule.
class LivreurRepository {
  final FirebaseFirestore _db;
  LivreurRepository(this._db);

  DocumentReference<Map<String, dynamic>> _profil(String uid) =>
      _db.collection('profilsLivreurs').doc(uid);

  Stream<FicheLivreur?> surveillerFiche(String uid) {
    return _profil(uid).snapshots().map(
        (d) => d.exists ? FicheLivreur.depuisFirestore(d.id, d.data()!) : null);
  }

  Future<void> enregistrerVehicule(String uid,
      {required String type, String? immatriculation}) {
    final vehicule = <String, dynamic>{'type': type};
    final imm = immatriculation?.trim() ?? '';
    if (imm.isNotEmpty) vehicule['immatriculation'] = imm.toUpperCase();
    return _profil(uid).update({'vehicule': vehicule});
  }

  Future<void> enregistrerZones(String uid, List<String> zones) {
    return _profil(uid).update({'zones': zones});
  }

  /// Solde crédité par le serveur (0 tant que rien n'est versé).
  Stream<int> solde(String uid) {
    return _db
        .collection('portefeuilles')
        .doc(uid)
        .snapshots()
        .map((d) => (d.data()?['solde'] as num?)?.toInt() ?? 0);
  }
}
