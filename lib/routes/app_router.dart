import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../presentation/screens/auth/register_screen.dart';
import '../presentation/screens/auth/role_selection_screen.dart';
import '../presentation/screens/auth/login_screen.dart';
import '../presentation/screens/auth/candidature_livreur_screen.dart';
import '../presentation/screens/auth/candidature_envoyee_screen.dart';
import '../presentation/screens/auth/candidature_en_attente_screen.dart';
import '../presentation/screens/client/client_shell_screen.dart';
import '../presentation/screens/client/nouvelle_mission_screen.dart';
import '../presentation/screens/client/liste_livreurs_screen.dart';
import '../presentation/screens/client/proposition_envoyee_screen.dart';
import '../presentation/screens/livreur/livreur_shell_screen.dart';
import '../presentation/screens/livreur/mission_proposee_screen.dart';
import '../presentation/screens/livreur/mission_en_cours_screen.dart';
import '../presentation/screens/livreur/mon_vehicule_screen.dart';
import '../presentation/screens/livreur/mes_documents_screen.dart';
import '../presentation/screens/livreur/zone_couverture_screen.dart';
import '../presentation/screens/client/mes_adresses_screen.dart';
import '../presentation/screens/client/moyens_paiement_screen.dart';
import '../presentation/screens/client/destinataires_favoris_screen.dart';
import '../presentation/screens/client/detail_mission_screen.dart';
import '../presentation/screens/client/suivi_livraison_screen.dart';
import '../presentation/screens/client/paiement_screen.dart';
import '../presentation/screens/client/notation_screen.dart';
import '../presentation/screens/commun/modifier_profil_screen.dart';
import '../presentation/screens/commun/aide_support_screen.dart';
import '../presentation/screens/commun/notifications_screen.dart';
import '../presentation/screens/commun/parametres_screen.dart';
import '../presentation/screens/onboarding/splash_screen.dart';
import '../presentation/screens/onboarding/onboarding_screen.dart';
import '../domain/entities/utilisateur.dart';
import '../data/providers.dart';
import '../domain/entities/brouillon_mission.dart';
import 'auth_redirect.dart';
import '../presentation/screens/livreur/confirmation_livraison_screen.dart';
import '../presentation/screens/livreur/retrait_screen.dart';
import '../presentation/screens/auth/mot_de_passe_oublie_screen.dart';
import '../presentation/screens/livreur/mes_avis_screen.dart';

/// Centraliser la navigation ici évite deux problèmes fréquents :
/// 1. Un utilisateur qui accède à un écran livreur alors qu'il est client
///    (ou pire, un compte livreur non validé qui accède aux missions)
/// 2. Des routes dupliquées/incohérentes éparpillées dans les widgets
final appRouterProvider = Provider<GoRouter>((ref) {
  // Chaque changement de compte ou de profil relance la redirection.
  final rafraichir = ValueNotifier<int>(0);
  ref.listen(etatAuthProvider, (_, __) => rafraichir.value++);
  ref.listen(profilUtilisateurProvider, (_, __) => rafraichir.value++);
  ref.onDispose(rafraichir.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: rafraichir,
    redirect: (context, state) {
      final auth = ref.read(etatAuthProvider);
      // Tant que Firebase n'a pas répondu, on ne décide rien.
      if (auth.isLoading) return null;

      final profil = ref.read(profilUtilisateurProvider);
      return redirectionAuth(
        connecte: auth.maybeWhen(data: (u) => u != null, orElse: () => false),
        profilCharge: profil.hasValue,
        profil: profil.maybeWhen(data: (p) => p, orElse: () => null),
        chemin: state.uri.path,
      );
    },
    routes: [
      GoRoute(
        path: '/inscription',
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/choix-profil',
        builder: (context, state) => const RoleSelectionScreen(),
      ),
      GoRoute(
        path: '/connexion',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/candidature-livreur',
        builder: (context, state) => const CandidatureLivreurScreen(),
      ),
      GoRoute(
        path: '/candidature-envoyee',
        builder: (context, state) => const CandidatureEnvoyeeScreen(),
      ),
      GoRoute(
        path: '/client/accueil',
        builder: (context, state) => const ClientShellScreen(),
      ),
      GoRoute(
        path: '/client/nouvelle-mission',
        builder: (context, state) => const NouvelleMissionScreen(),
      ),
      GoRoute(
        path: '/client/liste-livreurs',
        builder: (context, state) {
          final e = state.extra;
          return ListeLivreursScreen(
            brouillon: e is BrouillonMission ? e : null,
            missionId: e is String ? e : null,
          );
        },
      ),
      GoRoute(
        path: '/client/livreurs-disponibles',
        builder: (context, state) =>
            const ListeLivreursScreen(consultation: true),
      ),
      GoRoute(
        path: '/client/proposition-envoyee',
        builder: (context, state) =>
            PropositionEnvoyeeScreen(missionId: (state.extra as String?) ?? ''),
      ),
      GoRoute(
        path: '/livreur/accueil',
        builder: (context, state) => const LivreurShellScreen(),
      ),
      GoRoute(
        path: '/livreur/mission-proposee',
        builder: (context, state) =>
            MissionProposeeScreen(missionId: (state.extra as String?) ?? ''),
      ),
      GoRoute(
        path: '/livreur/mission-en-cours',
        builder: (context, state) =>
            MissionEnCoursScreen(missionId: (state.extra as String?) ?? ''),
      ),
      GoRoute(
        path: '/livreur/mes-avis',
        builder: (context, state) => const MesAvisScreen(),
      ),
      GoRoute(
        path: '/candidature-en-attente',
        builder: (context, state) {
          final statut =
              state.extra as StatutAffichage? ?? StatutAffichage.enAttente;
          return CandidatureEnAttenteScreen(statut: statut);
        },
      ),
      GoRoute(
        path: '/profil/modifier',
        builder: (context, state) => const ModifierProfilScreen(),
      ),
      GoRoute(
        path: '/profil/aide',
        builder: (context, state) => const AideSupportScreen(),
      ),
      GoRoute(
        path: '/livreur/mon-vehicule',
        builder: (context, state) => const MonVehiculeScreen(),
      ),
      GoRoute(
        path: '/livreur/mes-documents',
        builder: (context, state) => const MesDocumentsScreen(),
      ),
      GoRoute(
        path: '/livreur/zone-couverture',
        builder: (context, state) => const ZoneCouvertureScreen(),
      ),
      GoRoute(
        path: '/client/mes-adresses',
        builder: (context, state) => const MesAdressesScreen(),
      ),
      GoRoute(
        path: '/client/moyens-paiement',
        builder: (context, state) => const MoyensPaiementScreen(),
      ),
      GoRoute(
        path: '/client/destinataires-favoris',
        builder: (context, state) => const DestinatairesFavorisScreen(),
      ),
      GoRoute(
        path: '/client/suivi',
        builder: (context, state) =>
            SuiviLivraisonScreen(missionId: (state.extra as String?) ?? ''),
      ),
      GoRoute(
        path: '/client/paiement',
        builder: (context, state) =>
            PaiementScreen(missionId: (state.extra as String?) ?? ''),
      ),
      GoRoute(
        path: '/client/notation',
        builder: (context, state) =>
            NotationScreen(missionId: (state.extra as String?) ?? ''),
      ),
      GoRoute(
        path: '/client/detail-mission',
        builder: (context, state) =>
            DetailMissionScreen(missionId: (state.extra as String?) ?? ''),
      ),
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/parametres',
        builder: (context, state) => const ParametresScreen(),
      ),
      GoRoute(
        path: '/notifications',
        builder: (context, state) {
          final role =
              state.extra as RoleUtilisateur? ?? RoleUtilisateur.client;
          return NotificationsScreen(role: role);
        },
      ),
      GoRoute(
        path: '/livreur/confirmation-livraison',
        builder: (context, state) => ConfirmationLivraisonScreen(
            missionId: (state.extra as String?) ?? ''),
      ),
      GoRoute(
        path: '/livreur/retrait',
        builder: (context, state) =>
            RetraitScreen(solde: state.extra as int? ?? 0),
      ),
      GoRoute(
        path: '/mot-de-passe-oublie',
        builder: (context, state) => const MotDePasseOublieScreen(),
      ),
    ],
  );
});
