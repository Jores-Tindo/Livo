import '../domain/entities/profil_utilisateur.dart';
import '../domain/entities/utilisateur.dart';

/// Écrans accessibles sans être connecté.
const _routesPubliques = {
  '/splash',
  '/onboarding',
  '/inscription',
  '/connexion',
  '/mot-de-passe-oublie',
};

/// Écrans qu'un livreur non validé peut ouvrir (candidature).
const _routesCandidature = {
  '/choix-profil',
  '/candidature-livreur',
  '/candidature-envoyee',
  '/candidature-en-attente',
};

/// Écrans communs, ouverts à tout compte connecté.
bool _estCommune(String chemin) =>
    chemin.startsWith('/profil') ||
    chemin == '/notifications' ||
    chemin == '/parametres';

/// Décide où envoyer l'utilisateur selon son état. Retourne null si le
/// chemin demandé est autorisé.
///
/// IMPORTANT : cette redirection améliore l'expérience, elle ne protège
/// pas les données. La vraie protection est dans firestore.rules.
String? redirectionAuth({
  required bool connecte,
  required bool profilCharge,
  required ProfilUtilisateur? profil,
  required String chemin,
}) {
  if (!connecte) {
    return _routesPubliques.contains(chemin) ? null : '/connexion';
  }

  // Compte connecté : on attend que le profil soit chargé avant de décider.
  if (!profilCharge || profil == null) return null;

  final accueilClient = '/client/accueil';
  final accueilLivreur = '/livreur/accueil';

  // Rôle pas encore choisi.
  if (profil.role == null) {
    return (chemin == '/choix-profil' || _estCommune(chemin))
        ? null
        : '/choix-profil';
  }

  if (profil.role == RoleUtilisateur.client) {
    if (_routesPubliques.contains(chemin) ||
        chemin == '/choix-profil' ||
        chemin.startsWith('/livreur')) {
      return accueilClient;
    }
    return null;
  }

  // Livreur validé.
  if (profil.estLivreurValide) {
    if (_routesPubliques.contains(chemin) ||
        _routesCandidature.contains(chemin) ||
        chemin.startsWith('/client')) {
      return accueilLivreur;
    }
    return null;
  }

  // Livreur en cours de candidature (non validé).
  if (_routesCandidature.contains(chemin) || _estCommune(chemin)) return null;
  return profil.statutCandidature == 'aucune'
      ? '/candidature-livreur'
      : '/candidature-en-attente';
}
