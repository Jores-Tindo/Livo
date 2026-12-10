import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/entities/fiche_livreur.dart';
import '../domain/entities/mission.dart';
import '../domain/entities/profil_livreur.dart';
import '../domain/entities/profil_utilisateur.dart';
import 'repositories/auth_repository.dart';
import 'repositories/candidature_repository.dart';
import 'repositories/livreur_repository.dart';
import 'repositories/mission_repository.dart';
import 'repositories/utilisateur_repository.dart';
import 'repositories/compte_repository.dart';
import '../domain/entities/avis.dart';
import '../domain/entities/tarifs.dart';

final firebaseAuthProvider =
    Provider<FirebaseAuth>((ref) => FirebaseAuth.instance);
final firestoreProvider =
    Provider<FirebaseFirestore>((ref) => FirebaseFirestore.instance);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(
      ref.watch(firebaseAuthProvider), ref.watch(firestoreProvider)),
);

final utilisateurRepositoryProvider = Provider<UtilisateurRepository>(
  (ref) => UtilisateurRepository(ref.watch(firestoreProvider)),
);

/// Compte connecté (null = déconnecté). Se met à jour tout seul.
final etatAuthProvider = StreamProvider<User?>(
  (ref) => ref.watch(firebaseAuthProvider).authStateChanges(),
);

/// uid du compte connecté, ou null.
final uidConnecteProvider = Provider<String?>(
  (ref) => ref
      .watch(etatAuthProvider)
      .maybeWhen(data: (u) => u?.uid, orElse: () => null),
);

/// Profil Firestore du compte connecté, suivi en temps réel.
final profilUtilisateurProvider = StreamProvider<ProfilUtilisateur?>((ref) {
  final uid = ref.watch(uidConnecteProvider);
  if (uid == null) return Stream.value(null);
  return ref.watch(utilisateurRepositoryProvider).surveiller(uid);
});

final candidatureRepositoryProvider = Provider<CandidatureRepository>(
  (ref) => CandidatureRepository(ref.watch(firestoreProvider)),
);

final missionRepositoryProvider = Provider<MissionRepository>(
  (ref) => MissionRepository(ref.watch(firestoreProvider)),
);

final livreurRepositoryProvider = Provider<LivreurRepository>(
  (ref) => LivreurRepository(ref.watch(firestoreProvider)),
);

/// Livreurs validés et disponibles, en temps réel.
final livreursDisponiblesProvider = StreamProvider<List<ProfilLivreur>>(
  (ref) => ref.watch(missionRepositoryProvider).livreursDisponibles(),
);

/// Une mission précise, suivie en temps réel.
final missionProvider = StreamProvider.autoDispose.family<Mission?, String>(
  (ref, id) => ref.watch(missionRepositoryProvider).surveiller(id),
);

/// Toutes les missions du client connecté.
final mesMissionsClientProvider = StreamProvider<List<Mission>>((ref) {
  final uid = ref.watch(uidConnecteProvider);
  if (uid == null) return Stream.value(const <Mission>[]);
  return ref.watch(missionRepositoryProvider).missionsClient(uid);
});

// ---------------- Côté livreur ----------------

final ficheLivreurProvider = StreamProvider<FicheLivreur?>((ref) {
  final uid = ref.watch(uidConnecteProvider);
  if (uid == null) return Stream.value(null);
  return ref.watch(livreurRepositoryProvider).surveillerFiche(uid);
});

final soldeLivreurProvider = StreamProvider<int>((ref) {
  final uid = ref.watch(uidConnecteProvider);
  if (uid == null) return Stream.value(0);
  return ref.watch(livreurRepositoryProvider).solde(uid);
});

final candidatureProvider = StreamProvider<Map<String, dynamic>?>((ref) {
  final uid = ref.watch(uidConnecteProvider);
  if (uid == null) return Stream.value(null);
  return ref.watch(candidatureRepositoryProvider).surveiller(uid);
});

final mesMissionsLivreurProvider = StreamProvider<List<Mission>>((ref) {
  final uid = ref.watch(uidConnecteProvider);
  if (uid == null) return Stream.value(const <Mission>[]);
  return ref.watch(missionRepositoryProvider).missionsLivreur(uid);
});

final disponibiliteLivreurProvider = StreamProvider<bool>((ref) {
  final uid = ref.watch(uidConnecteProvider);
  if (uid == null) return Stream.value(false);
  return ref.watch(missionRepositoryProvider).disponibilite(uid);
});

final missionsProposeesProvider = StreamProvider<List<Mission>>((ref) {
  final uid = ref.watch(uidConnecteProvider);
  if (uid == null) return Stream.value(const <Mission>[]);
  return ref.watch(missionRepositoryProvider).missionsProposees(uid);
});

final missionActiveLivreurProvider = StreamProvider<Mission?>((ref) {
  final uid = ref.watch(uidConnecteProvider);
  if (uid == null) return Stream.value(null);
  return ref.watch(missionRepositoryProvider).missionActiveLivreur(uid);
});

final livreesDuJourProvider = StreamProvider<List<Mission>>((ref) {
  final uid = ref.watch(uidConnecteProvider);
  if (uid == null) return Stream.value(const <Mission>[]);
  return ref.watch(missionRepositoryProvider).livreesDuJour(uid);
});

/// Profil public d'un livreur précis (nom, note, véhicule).
final ficheLivreurParIdProvider =
    StreamProvider.autoDispose.family<FicheLivreur?, String>((ref, id) {
  if (id.isEmpty) return Stream.value(null);
  return ref.watch(livreurRepositoryProvider).surveillerFiche(id);
});

// ---------------- Compte (adresses, favoris, paiement, notifications) ----

final compteRepositoryProvider = Provider<CompteRepository>(
  (ref) => CompteRepository(ref.watch(firestoreProvider)),
);

final adressesProvider = StreamProvider<List<AdresseEnregistree>>((ref) {
  final uid = ref.watch(uidConnecteProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(compteRepositoryProvider).adresses(uid);
});

final destinatairesFavorisProvider =
    StreamProvider<List<DestinataireFavori>>((ref) {
  final uid = ref.watch(uidConnecteProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(compteRepositoryProvider).destinataires(uid);
});

final moyensPaiementProvider = StreamProvider<List<MoyenPaiementMm>>((ref) {
  final uid = ref.watch(uidConnecteProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(compteRepositoryProvider).moyensPaiement(uid);
});

final notificationsProvider = StreamProvider<List<NotificationLivo>>((ref) {
  final uid = ref.watch(uidConnecteProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(compteRepositoryProvider).notifications(uid);
});

/// Code de remise d'une mission, pour le client.
final codeRemiseProvider = StreamProvider.autoDispose.family<String?, String>(
  (ref, id) => ref.watch(missionRepositoryProvider).codeRemise(id),
);

/// Avis reçus par le livreur connecté.
final mesAvisProvider = StreamProvider.autoDispose<List<Avis>>((ref) {
  final uid = ref.watch(uidConnecteProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(missionRepositoryProvider).avisLivreur(uid);
});

/// Tarifs en direct depuis config/tarifs (valeurs par défaut sinon).
final tarifsProvider = StreamProvider<Tarifs>((ref) {
  return FirebaseFirestore.instance
      .collection('config')
      .doc('tarifs')
      .snapshots()
      .map((d) => Tarifs.depuisFirestore(d.data()));
});
