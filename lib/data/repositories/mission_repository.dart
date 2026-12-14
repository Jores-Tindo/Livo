import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../domain/entities/brouillon_mission.dart';
import '../../domain/entities/mission.dart';
import '../../domain/entities/profil_livreur.dart';
import '../../domain/entities/avis.dart';

/// Missions dans Firestore. Les règles (firestore.rules) vérifient que le
/// livreur est validé, que le client est bien l'auteur, que le montant est
/// dans les bornes et que chaque changement de statut est autorisé.
class MissionRepository {
  final FirebaseFirestore _db;
  MissionRepository(this._db);

  CollectionReference<Map<String, dynamic>> get _missions =>
      _db.collection('missions');

  CollectionReference<Map<String, dynamic>> get _suivis =>
      _db.collection('suivisPublics');

  /// Jetons de suivi public déjà connus (missionId -> jeton).
  final Map<String, String> _jetons = {};

  // ------------------------------------------------------------------
  // Côté client
  // ------------------------------------------------------------------

  /// Livreurs validés ET disponibles, les mieux notés d'abord.
  Stream<List<ProfilLivreur>> livreursDisponibles() {
    return _db
        .collection('profilsLivreurs')
        .where('valide', isEqualTo: true)
        .where('disponible', isEqualTo: true)
        .snapshots()
        .map((snap) {
      final liste = snap.docs
          .map((d) => ProfilLivreur.depuisFirestore(d.id, d.data()))
          .toList();
      liste.sort((a, b) => b.note.compareTo(a.note));
      return liste;
    });
  }

  Map<String, dynamic> _point(String adresse, double lat, double lng,
      [String? repere]) {
    var texte = adresse.trim();
    if (texte.length < 3) texte = 'Position sélectionnée';
    if (texte.length > 200) texte = texte.substring(0, 200);
    final point = <String, dynamic>{'adresse': texte, 'lat': lat, 'lng': lng};
    final r = repere?.trim() ?? '';
    if (r.isNotEmpty) {
      point['repere'] = r.length > 200 ? r.substring(0, 200) : r;
    }
    return point;
  }

  /// Crée la mission au statut « proposee » pour le livreur choisi.
  /// Retourne l'identifiant de la mission.
  Future<String> proposer({
    required String clientId,
    required String livreurId,
    required BrouillonMission brouillon,
  }) async {
    final description = brouillon.description.trim();
    final destinataire = <String, dynamic>{
      'type': brouillon.destinataireAutre ? 'autre' : 'moi'
    };
    if (brouillon.destinataireAutre) {
      destinataire['nom'] = brouillon.nomDestinataire.trim();
      destinataire['telephone'] = brouillon.telephoneDestinataire.trim();
    }

    // Le livreur ne peut pas lire le profil privé du client : on recopie
    // seulement son nom dans la mission.
    String? clientNom;
    try {
      final profil = await _db.collection('utilisateurs').doc(clientId).get();
      clientNom = (profil.data()?['nom'] as String?)?.trim();
    } catch (_) {
      clientNom = null;
    }

    final donnees = <String, dynamic>{
      'clientId': clientId,
      'livreurId': livreurId,
      'statut': 'proposee',
      'depart': _point(
          brouillon.departAdresse,
          brouillon.departPosition.latitude,
          brouillon.departPosition.longitude),
      'arrivee': _point(
          brouillon.arriveeAdresse,
          brouillon.arriveePosition.latitude,
          brouillon.arriveePosition.longitude,
          brouillon.repere),
      'description': description.length > 300
          ? description.substring(0, 300)
          : description,
      'destinataire': destinataire,
      'payeur': brouillon.payeur,
      'montant': brouillon.montant,
      'distanceKm': brouillon.distanceKm,
      'creeLe': FieldValue.serverTimestamp(),
      'majLe': FieldValue.serverTimestamp(),
    };
    if (clientNom != null && clientNom.length >= 2) {
      donnees['clientNom'] =
          clientNom.length > 80 ? clientNom.substring(0, 80) : clientNom;
    }

    // Mission + code de remise secret, écrits en une seule opération.
    final ref = _missions.doc();
    final lot = _db.batch();
    lot.set(ref, donnees);
    lot.set(ref.collection('prive').doc('remise'), {
      'code': _genererCode(),
      'clientId': clientId,
    });
    await lot.commit();
    return ref.id;
  }

  /// Code à 6 chiffres, généré avec un aléatoire sûr.
  String _genererCode() {
    final r = Random.secure();
    return List.generate(6, (_) => r.nextInt(10)).join();
  }

  /// Code de remise d'une mission (lisible par le client seulement).
  Stream<String?> codeRemise(String missionId) {
    if (missionId.isEmpty) return Stream.value(null);
    return _missions
        .doc(missionId)
        .collection('prive')
        .doc('remise')
        .snapshots()
        .map((d) => d.data()?['code'] as String?);
  }

  /// Le livreur valide la remise : les règles vérifient le code.
  /// La page publique passe à « livrée » et la position est effacée.
  /// Le livreur valide la remise : les règles vérifient le code.
  /// [encaisse] : le livreur a reçu l'argent du destinataire.
  /// La page publique passe à « livrée » et la position est effacée.
  Future<void> livrerAvecCode(String missionId, String code,
      {bool encaisse = false}) async {
    await _missions.doc(missionId).update({
      'statut': 'livree',
      'codeSaisi': code,
      'majLe': FieldValue.serverTimestamp(),
      if (encaisse) 'paye': true,
      if (encaisse) 'payeLe': FieldValue.serverTimestamp(),
    });
    await _majSuivi(missionId, {
      'statut': 'livree',
      'positionLivreur': FieldValue.delete(),
    });
  }

  /// Le client a payé dans l'app (paiement simulé en phase de test).
  Future<void> marquerPaye(String missionId) {
    return _missions.doc(missionId).update({
      'paye': true,
      'payeLe': FieldValue.serverTimestamp(),
      'majLe': FieldValue.serverTimestamp(),
    });
  }

  // ------------------------------------------------------------------
  // Lecture d'une mission
  // ------------------------------------------------------------------

  Stream<Mission?> surveiller(String missionId) {
    if (missionId.isEmpty) return Stream.value(null);
    return _missions
        .doc(missionId)
        .snapshots()
        .map((d) => d.exists ? Mission.depuisFirestore(d.id, d.data()!) : null);
  }

  /// Toutes les missions d'un livreur ou d'un client, les plus récentes d'abord.
  Stream<List<Mission>> missionsLivreur(String uid) =>
      _missions.where('livreurId', isEqualTo: uid).snapshots().map(_trier);

  Stream<List<Mission>> missionsClient(String uid) =>
      _missions.where('clientId', isEqualTo: uid).snapshots().map(_trier);

  List<Mission> _trier(QuerySnapshot<Map<String, dynamic>> snap) {
    final liste =
        snap.docs.map((d) => Mission.depuisFirestore(d.id, d.data())).toList();
    final futur = DateTime(2100);
    liste.sort((a, b) => (b.creeLe ?? futur).compareTo(a.creeLe ?? futur));
    return liste;
  }

  // ------------------------------------------------------------------
  // Côté livreur
  // ------------------------------------------------------------------

  /// Missions qui attendent la réponse de ce livreur.
  Stream<List<Mission>> missionsProposees(String livreurId) {
    return _missions
        .where('livreurId', isEqualTo: livreurId)
        .where('statut', isEqualTo: 'proposee')
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => Mission.depuisFirestore(d.id, d.data()))
            .toList());
  }

  /// Mission acceptée ou colis récupéré (au plus une à la fois).
  Stream<Mission?> missionActiveLivreur(String livreurId) {
    return _missions
        .where('livreurId', isEqualTo: livreurId)
        .where('statut', whereIn: ['acceptee', 'colis_recupere'])
        .limit(1)
        .snapshots()
        .map((snap) => snap.docs.isEmpty
            ? null
            : Mission.depuisFirestore(
                snap.docs.first.id, snap.docs.first.data()));
  }

  /// Missions livrées aujourd'hui par ce livreur (pour le résumé du jour).
  Stream<List<Mission>> livreesDuJour(String livreurId) {
    return _missions
        .where('livreurId', isEqualTo: livreurId)
        .where('statut', isEqualTo: 'livree')
        .snapshots()
        .map((snap) {
      final maintenant = DateTime.now();
      final debutJour =
          DateTime(maintenant.year, maintenant.month, maintenant.day);
      return snap.docs
          .map((d) => Mission.depuisFirestore(d.id, d.data()))
          .where((m) => m.majLe != null && !m.majLe!.isBefore(debutJour))
          .toList();
    });
  }

  /// Change le statut (les règles refusent tout passage non autorisé).
  /// La page publique suit, si un lien de suivi existe.
  Future<void> changerStatut(String missionId, String statut) async {
    await _missions.doc(missionId).update({
      'statut': statut,
      'majLe': FieldValue.serverTimestamp(),
    });
    await _majSuivi(missionId, {'statut': statut});
  }

  /// Position du livreur, visible par le client et sur la page publique.
  Future<void> publierPosition(String missionId, double lat, double lng) async {
    await _missions.doc(missionId).update({
      'positionLivreur': {'lat': lat, 'lng': lng},
      'majLe': FieldValue.serverTimestamp(),
    });
    await _majSuivi(missionId, {
      'positionLivreur': {'lat': lat, 'lng': lng},
    });
  }

  /// Disponibilité du livreur (profil public).
  Stream<bool> disponibilite(String uid) {
    return _db
        .collection('profilsLivreurs')
        .doc(uid)
        .snapshots()
        .map((d) => d.data()?['disponible'] == true);
  }

  Future<void> definirDisponibilite(String uid, bool disponible) {
    return _db
        .collection('profilsLivreurs')
        .doc(uid)
        .update({'disponible': disponible});
  }

  // ---------------- Actions du client ----------------

  /// Possible tant que la mission est proposée ou acceptée (règles).
  Future<void> annuler(String missionId) => changerStatut(missionId, 'annulee');

  /// Le client marque la proposition sans réponse comme expirée.
  Future<void> expirer(String missionId) => changerStatut(missionId, 'expiree');

  /// Repropose une mission refusée ou expirée à un autre livreur.
  Future<void> reproposer(String missionId, String livreurId) {
    return _missions.doc(missionId).update({
      'livreurId': livreurId,
      'statut': 'proposee',
      'majLe': FieldValue.serverTimestamp(),
    });
  }

  /// Un seul avis par mission (les règles refusent une deuxième écriture).
  Future<void> noter({
    required String missionId,
    required String clientId,
    required String livreurId,
    required int note,
    String? commentaire,
  }) {
    final donnees = <String, dynamic>{
      'clientId': clientId,
      'livreurId': livreurId,
      'note': note,
      'creeLe': FieldValue.serverTimestamp(),
    };
    final c = commentaire?.trim() ?? '';
    if (c.isNotEmpty) {
      donnees['commentaire'] = c.length > 300 ? c.substring(0, 300) : c;
    }
    return _db.collection('avis').doc(missionId).set(donnees);
  }

  /// Avis reçus par un livreur, les plus récents d'abord.
  Stream<List<Avis>> avisLivreur(String livreurId) {
    return _db
        .collection('avis')
        .where('livreurId', isEqualTo: livreurId)
        .snapshots()
        .map((snap) {
      final liste =
          snap.docs.map((d) => Avis.depuisFirestore(d.id, d.data())).toList();
      final ancien = DateTime(2000);
      liste.sort((a, b) => (b.creeLe ?? ancien).compareTo(a.creeLe ?? ancien));
      return liste;
    });
  }

  // ------------------------------------------------------------------
  // Suivi public (page web du destinataire)
  // ------------------------------------------------------------------

  /// Jeton aléatoire de 24 caractères pour le lien public.
  String _genererJeton() {
    const c = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final r = Random.secure();
    return List.generate(24, (_) => c[r.nextInt(c.length)]).join();
  }

  /// Clé du lien : 12 chiffres, générée avec un aléatoire sûr.
  /// Les 6 premiers chiffres chiffrent le code de remise (masque jetable) ;
  /// la clé entière prouve que l'avis vient du destinataire.
  String _genererCle() {
    final r = Random.secure();
    return List.generate(12, (_) => r.nextInt(10)).join();
  }

  /// Chiffre le code de remise : chaque chiffre + le chiffre de la clé, modulo 10.
  /// Sans la clé (jamais lisible par le livreur), le résultat ne dit rien du
  /// code. La page web fait l'opération inverse (suivi.html).
  String _chiffrerCode(String code, String cle) {
    final chiffres =
        List.generate(6, (i) => (int.parse(code[i]) + int.parse(cle[i])) % 10);
    return chiffres.join();
  }

  /// Retourne « jeton#cle » (le crée au premier appel). À placer après
  /// /suivi/ dans le lien envoyé au destinataire : le jeton ouvre la page,
  /// la clé (après le #) permet d'y lire le code de remise. La partie après
  /// le # n'est jamais envoyée au serveur.
  Future<String> lienSuivi(String missionId) async {
    final ref = _missions.doc(missionId);
    final snap = await ref.get();
    final d = snap.data();
    if (d == null) throw StateError('Mission introuvable');

    final priveSuivi = ref.collection('prive').doc('suivi');
    final remise = await ref.collection('prive').doc('remise').get();
    final code = remise.data()?['code'] as String?;
    if (code == null || !RegExp(r'^\d{6}$').hasMatch(code)) {
      throw StateError('Code de remise introuvable');
    }

    final existant = d['suiviToken'] as String?;
    final cleExistante = (await priveSuivi.get()).data()?['cle'] as String?;

    if (existant != null && cleExistante != null) {
      _jetons[missionId] = existant;
      return '$existant#$cleExistante';
    }

    // Lien créé avant le chiffrement : on ajoute la clé et le code chiffré.
    if (existant != null) {
      final cle = _genererCle();
      final lot = _db.batch();
      lot.set(priveSuivi, {'cle': cle, 'clientId': d['clientId']});
      lot.update(_suivis.doc(existant), {
        'codeChiffre': _chiffrerCode(code, cle),
      });
      await lot.commit();
      _jetons[missionId] = existant;
      return '$existant#$cle';
    }

    final depart = (d['depart'] as Map?) ?? {};
    final arrivee = (d['arrivee'] as Map?) ?? {};

    String livreurNom = 'Votre livreur';
    try {
      final p = await _db
          .collection('profilsLivreurs')
          .doc(d['livreurId'] as String)
          .get();
      livreurNom = (p.data()?['nom'] as String?) ?? livreurNom;
    } catch (_) {}

    final jeton = _genererJeton();
    final cle = _genererCle();
    final lot = _db.batch();
    lot.set(priveSuivi, {'cle': cle, 'clientId': d['clientId']});
    lot.set(_suivis.doc(jeton), {
      'codeChiffre': _chiffrerCode(code, cle),
      'missionId': missionId,
      'clientId': d['clientId'],
      'livreurId': d['livreurId'],
      'livreurNom': livreurNom,
      'statut': d['statut'],
      'payeur': d['payeur'] ?? 'expediteur',
      'montant': d['montant'] ?? 0,
      'departAdresse': depart['adresse'] ?? '',
      'arriveeAdresse': arrivee['adresse'] ?? '',
      'arriveeLat': arrivee['lat'],
      'arriveeLng': arrivee['lng'],
      if (d['positionLivreur'] != null) 'positionLivreur': d['positionLivreur'],
      'creeLe': FieldValue.serverTimestamp(),
      'majLe': FieldValue.serverTimestamp(),
    });
    lot.update(_missions.doc(missionId), {'suiviToken': jeton});
    await lot.commit();
    _jetons[missionId] = jeton;
    return '$jeton#$cle';
  }

  /// Vrai dès que le destinataire a « payé » depuis la page web de suivi.
  /// DÉMO : ce drapeau n'est pas une preuve de paiement (n'importe qui ayant
  /// le lien peut l'écrire). Il sert à prévenir le livreur. Avec Blaze, il
  /// sera remplacé par la confirmation du webhook de l'agrégateur.
  Stream<bool> paiementWebDemo(String missionId) {
    if (missionId.isEmpty) return Stream.value(false);
    return _missions
        .doc(missionId)
        .snapshots()
        .map((d) => d.data()?['suiviToken'] as String?)
        .distinct()
        .asyncExpand((jeton) => jeton == null
            ? Stream.value(false)
            : _suivis
                .doc(jeton)
                .snapshots()
                .map((s) => s.data()?['paiementDemoLe'] != null));
  }

  /// Jeton de suivi d'une mission, s'il existe. Lit d'abord le cache local
  /// (l'écran de la mission l'écoute déjà), donc pas de lecture en plus.
  /// On ne mémorise pas « pas de jeton » : le client peut le créer plus tard.
  Future<String?> _jetonSuivi(String missionId) async {
    final connu = _jetons[missionId];
    if (connu != null) return connu;

    DocumentSnapshot<Map<String, dynamic>> snap;
    try {
      snap = await _missions
          .doc(missionId)
          .get(const GetOptions(source: Source.cache));
    } catch (_) {
      snap = await _missions.doc(missionId).get();
    }
    final jeton = snap.data()?['suiviToken'] as String?;
    if (jeton != null) _jetons[missionId] = jeton;
    return jeton;
  }

  /// Met à jour la page publique. Ne bloque jamais la mission en cas d'échec.
  Future<void> _majSuivi(String missionId, Map<String, dynamic> champs) async {
    try {
      final jeton = await _jetonSuivi(missionId);
      if (jeton == null) return;
      await _suivis.doc(jeton).update({
        ...champs,
        'majLe': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // Page publique non mise à jour : sans conséquence pour la mission.
    }
  }
}
