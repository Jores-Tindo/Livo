import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Couleur, libellé et icône d'un statut de mission.
(Color, String, IconData) configStatutMission(String statut) {
  switch (statut) {
    case 'proposee':
      return (
        AppColors.statutProposee,
        'En attente',
        Icons.hourglass_top_rounded
      );
    case 'acceptee':
      return (
        AppColors.statutEnCours,
        'Acceptée',
        Icons.directions_bike_rounded
      );
    case 'colis_recupere':
      return (
        AppColors.statutEnCours,
        'En livraison',
        Icons.local_shipping_rounded
      );
    case 'livree':
      return (AppColors.success, 'Livrée', Icons.check_circle_rounded);
    case 'refusee':
      return (AppColors.danger, 'Refusée', Icons.block_rounded);
    case 'expiree':
      return (
        AppColors.statutEnAttente,
        'Sans réponse',
        Icons.timer_off_rounded
      );
    default:
      return (AppColors.danger, 'Annulée', Icons.cancel_rounded);
  }
}

bool missionEnCours(String statut) =>
    statut == 'proposee' || statut == 'acceptee' || statut == 'colis_recupere';

bool missionNonAboutie(String statut) =>
    statut == 'annulee' || statut == 'refusee' || statut == 'expiree';

String ilYa(DateTime? date) {
  if (date == null) return 'À l\'instant';
  final diff = DateTime.now().difference(date);
  if (diff.inMinutes < 1) return 'À l\'instant';
  if (diff.inMinutes < 60) return 'Il y a ${diff.inMinutes} min';
  if (diff.inHours < 24) return 'Il y a ${diff.inHours} h';
  if (diff.inDays == 1) return 'Hier';
  return 'Il y a ${diff.inDays} jours';
}
