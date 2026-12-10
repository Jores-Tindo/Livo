import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../data/providers.dart';
import '../../domain/entities/mission.dart';
import '../theme/app_colors.dart';
import '../utils/formatage.dart';
import '../utils/statut_mission.dart';

/// Ouvre le bon écran selon l'état de la mission.
void ouvrirMission(BuildContext context, Mission m) {
  if (m.statut == 'proposee') {
    context.push('/client/proposition-envoyee', extra: m.id);
  } else if (m.estActive) {
    context.push('/client/suivi', extra: m.id);
  } else {
    context.push('/client/detail-mission', extra: m.id);
  }
}

/// Carte résumée d'une mission (accueil, mes missions).
class CarteMission extends ConsumerWidget {
  final Mission mission;
  final VoidCallback onTap;
  const CarteMission({super.key, required this.mission, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (couleur, libelle, icone) = configStatutMission(mission.statut);
    final nomLivreur = ref
        .watch(ficheLivreurParIdProvider(mission.livreurId))
        .maybeWhen(data: (f) => f?.nom, orElse: () => null);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                      color: couleur.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icone, color: couleur, size: 13),
                      const SizedBox(width: 4),
                      Text(libelle,
                          style: TextStyle(
                              color: couleur,
                              fontSize: 12,
                              fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                const Spacer(),
                Text(ilYa(mission.creeLe),
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  children: [
                    Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                            color: AppColors.primary, shape: BoxShape.circle)),
                    Container(width: 2, height: 24, color: AppColors.border),
                    const Icon(Icons.location_on_rounded,
                        color: AppColors.danger, size: 12),
                  ],
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(mission.departAdresse,
                          style: const TextStyle(fontSize: 13),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 18),
                      Text(mission.arriveeAdresse,
                          style: const TextStyle(fontSize: 13),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 24, color: AppColors.border),
            Row(
              children: [
                const Icon(Icons.person_outline_rounded,
                    color: AppColors.textSecondary, size: 16),
                const SizedBox(width: 6),
                Expanded(
                    child: Text(nomLivreur ?? 'Livreur',
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall)),
                Text(fcfa(mission.montant),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
