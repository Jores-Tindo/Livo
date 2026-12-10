import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatage.dart';
import '../../../data/providers.dart';
import '../../../domain/entities/mission.dart';

/// Onglet Portefeuille du livreur (dans LivreurShellScreen, pas de Scaffold).
///
/// Le solde vient de portefeuilles/{uid}, écrit uniquement par le serveur
/// (Cloud Functions, plan Blaze) : il reste à 0 en attendant. Les gains
/// affichés sont le montant brut des courses livrées, avant commission.
class LivreurPortefeuilleScreen extends ConsumerWidget {
  const LivreurPortefeuilleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final solde = ref
        .watch(soldeLivreurProvider)
        .maybeWhen(data: (v) => v, orElse: () => 0);
    final async = ref.watch(mesMissionsLivreurProvider);
    final missions =
        async.maybeWhen(data: (l) => l, orElse: () => const <Mission>[]);

    final livrees = missions.where((m) => m.statut == 'livree').toList()
      ..sort((a, b) =>
          (b.majLe ?? DateTime(2100)).compareTo(a.majLe ?? DateTime(2100)));

    final n = DateTime.now();
    final aujourdhui = DateTime(n.year, n.month, n.day);
    final debutSemaine = aujourdhui.subtract(Duration(days: n.weekday - 1));
    final debutMois = DateTime(n.year, n.month, 1);

    int somme(DateTime depuis) => livrees
        .where((m) => m.majLe != null && !m.majLe!.isBefore(depuis))
        .fold<int>(0, (s, m) => s + m.montant);

    return Container(
      color: AppColors.background,
      child: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                child: Text('Portefeuille',
                    style: Theme.of(context).textTheme.headlineMedium),
              ),
            ),

            // --- Solde ---
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppColors.primaryDark, AppColors.primary],
                    ),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.3),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Solde disponible',
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85))),
                      const SizedBox(height: 6),
                      Text(
                        fcfa(solde, cfa: true),
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Ton solde sera crédité automatiquement dès l\'activation du paiement Mobile Money.',
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.8),
                            fontSize: 12),
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton.icon(
                          onPressed: () =>
                              context.push('/livreur/retrait', extra: solde),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: AppColors.primaryDark,
                          ),
                          icon: const Icon(
                              Icons.account_balance_wallet_outlined,
                              size: 18),
                          label: const Text('Retirer via Mobile Money'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // --- Mini-stats ---
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: _CarteStat(
                          label: 'Courses cette semaine',
                          valeur: fcfa(somme(debutSemaine)),
                          icone: Icons.calendar_view_week_rounded),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _CarteStat(
                          label: 'Courses ce mois-ci',
                          valeur: fcfa(somme(debutMois)),
                          icone: Icons.calendar_month_rounded),
                    ),
                  ],
                ),
              ),
            ),

            // --- Historique ---
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
                child: Text('Courses livrées',
                    style: Theme.of(context).textTheme.titleLarge),
              ),
            ),
            if (async.isLoading && !async.hasValue)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
              )
            else if (livrees.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
                  child: Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      'Aucune course livrée pour l\'instant. Tes gains apparaîtront ici.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
                sliver: SliverList.separated(
                  itemCount: livrees.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) =>
                      _CarteTransaction(mission: livrees[i]),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CarteStat extends StatelessWidget {
  final String label;
  final String valeur;
  final IconData icone;

  const _CarteStat(
      {required this.label, required this.valeur, required this.icone});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icone, color: AppColors.textSecondary, size: 18),
          const SizedBox(height: 10),
          Text(valeur, style: Theme.of(context).textTheme.titleMedium),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _CarteTransaction extends StatelessWidget {
  final Mission mission;
  const _CarteTransaction({required this.mission});

  @override
  Widget build(BuildContext context) {
    final date = mission.majLe ?? mission.creeLe;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.arrow_downward_rounded,
                color: AppColors.success, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Livraison - ${mission.clientNom}',
                    style: Theme.of(context).textTheme.bodyLarge,
                    overflow: TextOverflow.ellipsis),
                Text(date == null ? '—' : dateHeure(date),
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          Text(
            '+${fcfa(mission.montant)}',
            style: const TextStyle(
                fontWeight: FontWeight.w700, color: AppColors.success),
          ),
        ],
      ),
    );
  }
}
