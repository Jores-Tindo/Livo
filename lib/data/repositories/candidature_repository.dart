import 'package:cloud_firestore/cloud_firestore.dart';

/// Envoi et suivi de la candidature d'un livreur.
///
/// LIMITE SPARK : Firebase Storage n'est pas disponible sans carte, donc les
/// photos (profil, pièce d'identité) ne sont PAS téléversées pour l'instant.
/// On enregistre seulement qu'elles ont été fournies.
class CandidatureRepository {
  final FirebaseFirestore _db;
  CandidatureRepository(this._db);

  /// Candidature du livreur (null s'il n'en a pas).
  Stream<Map<String, dynamic>?> surveiller(String uid) {
    return _db
        .collection('candidatures')
        .doc(uid)
        .snapshots()
        .map((d) => d.data());
  }

  /// Trois écritures atomiques : candidatures/{uid}, profilsLivreurs/{uid}
  /// (valide = false) et utilisateurs/{uid}.statutCandidature = 'en_attente'.
  Future<void> soumettre({
    required String uid,
    required String nom,
    required String moyenTransport,
    required List<String> zones,
    required String references,
  }) async {
    final profilRef = _db.collection('profilsLivreurs').doc(uid);
    // En cas de nouvelle soumission après un refus, le profil existe déjà.
    final profilExiste = (await profilRef.get()).exists;

    final lot = _db.batch();

    lot.set(_db.collection('candidatures').doc(uid), {
      'vehicule': {'type': moyenTransport},
      'documents': {'photoProfilFournie': true, 'pieceIdentiteFournie': true},
      'zones': zones,
      'soumisLe': FieldValue.serverTimestamp(),
    });

    if (!profilExiste) {
      lot.set(profilRef, {
        'nom': nom.trim(),
        'vehicule': {'type': moyenTransport},
        'zones': zones,
        'disponible': false,
        'note': 0,
        'nombreLivraisons': 0,
        'valide': false,
      });
    }

    lot.update(_db.collection('utilisateurs').doc(uid),
        {'statutCandidature': 'en_attente'});

    await lot.commit();
  }
}
