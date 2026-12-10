import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatage.dart';
import '../../../core/utils/statut_mission.dart';
import '../../../core/widgets/signalement.dart';
import '../../../data/providers.dart';
import '../../../domain/entities/mission.dart';

/// Détail d'une mission du client, suivi en temps réel.
class DetailMissionScreen extends ConsumerWidget {
  final String missionId;
  const DetailMissionScreen({super.key, required this.missionId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(missionProvider(missionId));

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Détail de la mission'),
        backgroundColor: AppColors.background,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
      ),
      body: SafeArea(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) =>
              const Center(child: Text('Impossible de charger la mission.')),
          data: (m) => m == null
              ? const Center(child: Text('Mission introuvable.'))
              : _contenu(context, ref, m),
        ),
      ),
    );
  }

  Widget _contenu(BuildContext context, WidgetRef ref, Mission m) {
    final (couleur, libelle, icone) = configStatutMission(m.statut);
    final fiche = ref
        .watch(ficheLivreurParIdProvider(m.livreurId))
        .maybeWhen(data: (f) => f, orElse: () => null);

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
              color: couleur, borderRadius: BorderRadius.circular(22)),
          child: Column(
            children: [
              Icon(icone, color: Colors.white, size: 36),
              const SizedBox(height: 10),
              Text(libelle,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(m.creeLe == null ? '' : dateHeure(m.creeLe!),
                  style:
                      TextStyle(color: Colors.white.withValues(alpha: 0.85))),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // --- Trajet ---
        _Carte(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                children: [
                  Container(
                      width: 12,
                      height: 12,
                      decoration: const BoxDecoration(
                          color: AppColors.primary, shape: BoxShape.circle)),
                  Container(width: 2, height: 36, color: AppColors.border),
                  const Icon(Icons.location_on_rounded,
                      color: AppColors.danger, size: 18),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Collecte',
                        style: Theme.of(context).textTheme.bodySmall),
                    Text(m.departAdresse,
                        style: Theme.of(context).textTheme.bodyLarge),
                    const SizedBox(height: 26),
                    Text('Livraison',
                        style: Theme.of(context).textTheme.bodySmall),
                    Text(m.arriveeAdresse,
                        style: Theme.of(context).textTheme.bodyLarge),
                    if (m.repere != null)
                      Text('Repère : ${m.repere}',
                          style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // --- Colis et destinataire ---
        _Carte(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.inventory_2_outlined,
                      color: AppColors.textSecondary, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text(m.description.isEmpty
                          ? 'Aucune description'
                          : m.description)),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(Icons.person_pin_circle_outlined,
                      color: AppColors.textSecondary, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(m.destinataireAutre
                        ? 'Pour ${m.destinataireNom ?? ''} (${telephoneLisible(m.destinataireTelephone ?? '')})'
                        : 'Pour moi-même'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // --- Livreur ---
        _Carte(
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    shape: BoxShape.circle),
                child: const Icon(Icons.two_wheeler_rounded,
                    color: AppColors.primary, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(fiche?.nom ?? 'Livreur',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(
                        fiche == null
                            ? 'Livreur'
                            : '${fiche.libelleVehicule} • ${fiche.note == 0 ? 'Nouveau' : 'Note ${fiche.note.toStringAsFixed(1)} / 5'}',
                        style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        _Carte(
          child: Row(
            children: [
              const Icon(Icons.payments_outlined,
                  color: AppColors.primary, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Montant de la course'),
                    Text(
                        '${m.payeParDestinataire ? 'Par le destinataire' : 'Par toi'} · '
                        '${m.paye ? 'Payé' : 'En attente de paiement'}',
                        style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
              Text(fcfa(m.montant),
                  style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // --- Actions selon le statut ---
        if (m.statut == 'proposee')
          _Action('Voir la proposition', Icons.hourglass_top_rounded,
              () => context.push('/client/proposition-envoyee', extra: m.id)),
        if (m.estActive)
          _Action('Suivre la livraison', Icons.map_outlined,
              () => context.push('/client/suivi', extra: m.id)),
        if (m.statut == 'refusee' || m.statut == 'expiree')
          _Action('Proposer à un autre livreur', Icons.person_search_rounded,
              () => context.push('/client/liste-livreurs', extra: m.id)),
        if (m.statut == 'livree') ...[
          if (m.clientNote) ...[
            _Action('Noter le livreur', Icons.star_outline_rounded,
                () => context.push('/client/notation', extra: m.id)),
            const SizedBox(height: 10),
          ],
          SizedBox(
            height: 54,
            child: OutlinedButton.icon(
              onPressed: () => afficherSignalement(context, missionId: m.id),
              icon: const Icon(Icons.flag_outlined, size: 18),
              label: const Text('Signaler un problème'),
            ),
          ),
        ],
      ],
    );
  }
}

class _Carte extends StatelessWidget {
  final Widget child;
  const _Carte({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }
}

class _Action extends StatelessWidget {
  final String libelle;
  final IconData icone;
  final VoidCallback onTap;
  const _Action(this.libelle, this.icone, this.onTap);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 54,
      child: ElevatedButton.icon(
        onPressed: onTap,
        icon: Icon(icone, size: 18),
        label: Text(libelle),
      ),
    );
  }
}
