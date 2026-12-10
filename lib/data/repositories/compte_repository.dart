import 'package:cloud_firestore/cloud_firestore.dart';

/// Données personnelles rangées sous utilisateurs/{uid} (lisibles et
/// modifiables par le propriétaire seulement, voir firestore.rules),
/// notifications et signalements.

class AdresseEnregistree {
  final String id;
  final String libelle;
  final String details;
  const AdresseEnregistree(this.id, this.libelle, this.details);
}

class DestinataireFavori {
  final String id;
  final String nom;
  final String telephone;
  const DestinataireFavori(this.id, this.nom, this.telephone);
}

/// Jamais de numéro de carte, de PIN ni d'OTP : opérateur + numéro seulement.
class MoyenPaiementMm {
  final String id;
  final String operateur;
  final String numero;
  final bool parDefaut;
  const MoyenPaiementMm(this.id, this.operateur, this.numero, this.parDefaut);
}

class NotificationLivo {
  final String id;
  final String titre;
  final String message;
  final String type;
  final bool lu;
  final DateTime? creeLe;
  const NotificationLivo(
      this.id, this.titre, this.message, this.type, this.lu, this.creeLe);
}

class CompteRepository {
  final FirebaseFirestore _db;
  CompteRepository(this._db);

  CollectionReference<Map<String, dynamic>> _sous(String uid, String nom) =>
      _db.collection('utilisateurs').doc(uid).collection(nom);

  static String _txt(dynamic v) => v is String ? v : '';

  // ---------------- Adresses ----------------
  Stream<List<AdresseEnregistree>> adresses(String uid) =>
      _sous(uid, 'adresses').orderBy('creeLe').snapshots().map((s) => s.docs
          .map((d) => AdresseEnregistree(
              d.id, _txt(d.data()['libelle']), _txt(d.data()['details'])))
          .toList());

  Future<void> ajouterAdresse(String uid, String libelle, String details) =>
      _sous(uid, 'adresses').add({
        'libelle': libelle.trim(),
        'details': details.trim(),
        'creeLe': FieldValue.serverTimestamp(),
      });

  Future<void> modifierAdresse(
          String uid, String id, String libelle, String details) =>
      _sous(uid, 'adresses')
          .doc(id)
          .update({'libelle': libelle.trim(), 'details': details.trim()});

  Future<void> supprimerAdresse(String uid, String id) =>
      _sous(uid, 'adresses').doc(id).delete();

  // ---------------- Destinataires favoris ----------------
  Stream<List<DestinataireFavori>> destinataires(String uid) =>
      _sous(uid, 'destinatairesFavoris').orderBy('creeLe').snapshots().map(
          (s) => s.docs
              .map((d) => DestinataireFavori(
                  d.id, _txt(d.data()['nom']), _txt(d.data()['telephone'])))
              .toList());

  Future<void> ajouterDestinataire(String uid, String nom, String telephone) =>
      _sous(uid, 'destinatairesFavoris').add({
        'nom': nom.trim(),
        'telephone': telephone.trim(),
        'creeLe': FieldValue.serverTimestamp(),
      });

  Future<void> modifierDestinataire(
          String uid, String id, String nom, String telephone) =>
      _sous(uid, 'destinatairesFavoris')
          .doc(id)
          .update({'nom': nom.trim(), 'telephone': telephone.trim()});

  Future<void> supprimerDestinataire(String uid, String id) =>
      _sous(uid, 'destinatairesFavoris').doc(id).delete();

  // ---------------- Moyens de paiement ----------------
  Stream<List<MoyenPaiementMm>> moyensPaiement(String uid) =>
      _sous(uid, 'moyensPaiement').orderBy('creeLe').snapshots().map((s) => s
          .docs
          .map((d) => MoyenPaiementMm(d.id, _txt(d.data()['operateur']),
              _txt(d.data()['numero']), d.data()['parDefaut'] == true))
          .toList());

  Future<void> ajouterMoyen(String uid, String operateur, String numero,
          {required bool parDefaut}) =>
      _sous(uid, 'moyensPaiement').add({
        'operateur': operateur,
        'numero': numero.trim(),
        'parDefaut': parDefaut,
        'creeLe': FieldValue.serverTimestamp(),
      });

  /// Un seul moyen par défaut : on met tous les autres à false.
  Future<void> definirParDefaut(
      String uid, String id, List<String> tousLesIds) async {
    final lot = _db.batch();
    for (final autre in tousLesIds) {
      lot.update(
          _sous(uid, 'moyensPaiement').doc(autre), {'parDefaut': autre == id});
    }
    await lot.commit();
  }

  Future<void> supprimerMoyen(String uid, String id) =>
      _sous(uid, 'moyensPaiement').doc(id).delete();

  // ---------------- Notifications ----------------
  /// Créées par les Cloud Functions (plan Blaze). L'app ne fait que lire
  /// et marquer « lu ».
  Stream<List<NotificationLivo>> notifications(String uid) =>
      _sous(uid, 'notifications')
          .orderBy('creeLe', descending: true)
          .limit(50)
          .snapshots()
          .map((s) => s.docs.map((d) {
                final x = d.data();
                final date = x['creeLe'];
                return NotificationLivo(
                  d.id,
                  _txt(x['titre']),
                  _txt(x['message']),
                  _txt(x['type']),
                  x['lu'] == true,
                  date is Timestamp ? date.toDate() : null,
                );
              }).toList());

  Future<void> marquerLue(String uid, String id) =>
      _sous(uid, 'notifications').doc(id).update({'lu': true});

  Future<void> toutMarquerLu(String uid, List<String> ids) async {
    if (ids.isEmpty) return;
    final lot = _db.batch();
    for (final id in ids) {
      lot.update(_sous(uid, 'notifications').doc(id), {'lu': true});
    }
    await lot.commit();
  }

  // ---------------- Signalements ----------------
  Future<void> signaler({
    required String uid,
    String? missionId,
    required String motif,
    String? details,
  }) {
    final donnees = <String, dynamic>{
      'uid': uid,
      'motif': motif,
      'statut': 'ouvert',
      'creeLe': FieldValue.serverTimestamp(),
    };
    if (missionId != null && missionId.isNotEmpty) {
      donnees['missionId'] = missionId;
    }
    final d = details?.trim() ?? '';
    if (d.isNotEmpty) {
      donnees['details'] = d.length > 300 ? d.substring(0, 300) : d;
    }
    return _db.collection('signalements').add(donnees);
  }
}
