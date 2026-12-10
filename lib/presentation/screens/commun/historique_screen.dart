import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatage.dart';
import '../../../data/providers.dart';
import '../../../domain/entities/mission.dart';
import '../../../domain/entities/utilisateur.dart';

enum _TypeGraphique { barres, cercle }

enum _Periode { semaine, mois, annee }

const _moisCourts = [
  'Jan',
  'Fév',
  'Mar',
  'Avr',
  'Mai',
  'Jun',
  'Jul',
  'Aoû',
  'Sep',
  'Oct',
  'Nov',
  'Déc'
];

/// Historique partagé client / livreur, calculé à partir des vraies
/// missions Firestore. Plus tard, une Cloud Function pourra pré-calculer
/// ces chiffres si le volume devient important.
class HistoriqueScreen extends ConsumerStatefulWidget {
  final RoleUtilisateur role;
  const HistoriqueScreen({super.key, required this.role});

  @override
  ConsumerState<HistoriqueScreen> createState() => _HistoriqueScreenState();
}

class _HistoriqueScreenState extends ConsumerState<HistoriqueScreen> {
  _TypeGraphique _typeGraphique = _TypeGraphique.barres;
  _Periode _periode = _Periode.mois;

  bool get _estLivreur => widget.role == RoleUtilisateur.livreur;

  static DateTime? _date(Mission m) => m.creeLe ?? m.majLe;
  static bool _annulee(Mission m) =>
      const ['annulee', 'refusee', 'expiree'].contains(m.statut);
  static bool _enCours(Mission m) =>
      const ['proposee', 'acceptee', 'colis_recupere'].contains(m.statut);

  DateTime _debutPeriode() {
    final n = DateTime.now();
    final jour = DateTime(n.year, n.month, n.day);
    switch (_periode) {
      case _Periode.semaine:
        return jour.subtract(Duration(days: n.weekday - 1));
      case _Periode.mois:
        return DateTime(n.year, n.month, 1);
      case _Periode.annee:
        return DateTime(n.year, 1, 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(
        _estLivreur ? mesMissionsLivreurProvider : mesMissionsClientProvider);
    final fiche = _estLivreur
        ? ref
            .watch(ficheLivreurProvider)
            .maybeWhen(data: (f) => f, orElse: () => null)
        : null;
    final toutes =
        async.maybeWhen(data: (l) => l, orElse: () => const <Mission>[]);

    final debut = _debutPeriode();
    final periode = toutes.where((m) {
      final d = _date(m);
      return d == null || !d.isBefore(debut);
    }).toList();

    final livrees = periode.where((m) => m.statut == 'livree').toList();
    final nbAnnulees = periode.where(_annulee).length;
    final nbEnCours = periode.where(_enCours).length;
    final total = livrees.fold<int>(0, (s, m) => s + m.montant);

    final stats = _estLivreur
        ? [
            _Stat('Missions reçues', '${periode.length}',
                Icons.list_alt_rounded, AppColors.primary),
            _Stat('Livrées', '${livrees.length}',
                Icons.check_circle_outline_rounded, AppColors.success),
            _Stat('Non abouties', '$nbAnnulees', Icons.cancel_outlined,
                AppColors.danger),
            _Stat(
                'Clients servis',
                '${livrees.map((m) => m.clientId).toSet().length}',
                Icons.people_outline_rounded,
                AppColors.info),
            _Stat(
                'Distance totale',
                '${livrees.fold<double>(0, (s, m) => s + (m.distanceKm ?? 0)).toStringAsFixed(1)} km',
                Icons.alt_route_rounded,
                AppColors.accent),
            _Stat(
                'Note moyenne',
                (fiche == null || fiche.note == 0)
                    ? '—'
                    : fiche.note.toStringAsFixed(1),
                Icons.star_outline_rounded,
                AppColors.primaryLight),
          ]
        : [
            _Stat('Missions créées', '${periode.length}',
                Icons.list_alt_rounded, AppColors.primary),
            _Stat('Livrées', '${livrees.length}',
                Icons.check_circle_outline_rounded, AppColors.success),
            _Stat('Non abouties', '$nbAnnulees', Icons.cancel_outlined,
                AppColors.danger),
            _Stat(
                'Envois à un proche',
                '${periode.where((m) => m.destinataireAutre).length}',
                Icons.card_giftcard_rounded,
                AppColors.info),
            _Stat(
                'Livreurs contactés',
                '${periode.map((m) => m.livreurId).toSet().length}',
                Icons.people_outline_rounded,
                AppColors.accent),
            _Stat('En cours', '$nbEnCours', Icons.local_shipping_outlined,
                AppColors.primaryLight),
          ];

    // 6 derniers mois (toutes périodes confondues) pour les barres.
    final n = DateTime.now();
    final labels = <String>[];
    final effectuees = <double>[];
    final annulees = <double>[];
    for (var i = 5; i >= 0; i--) {
      final mois = DateTime(n.year, n.month - i, 1);
      final suivant = DateTime(mois.year, mois.month + 1, 1);
      final duMois = toutes.where((m) {
        final d = _date(m);
        return d != null && !d.isBefore(mois) && d.isBefore(suivant);
      });
      labels.add(_moisCourts[mois.month - 1]);
      effectuees
          .add(duMois.where((m) => m.statut == 'livree').length.toDouble());
      annulees.add(duMois.where(_annulee).length.toDouble());
    }

    return Container(
      color: AppColors.background,
      child: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 4),
                child: Text('Historique',
                    style: Theme.of(context).textTheme.headlineMedium),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
                child: Text('Ton activité en un coup d\'œil',
                    style: Theme.of(context).textTheme.bodyMedium),
              ),
            ),

            // --- Filtres ---
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  children: [
                    _ChipPeriode(
                      label: 'Semaine',
                      selectionne: _periode == _Periode.semaine,
                      onTap: () => setState(() => _periode = _Periode.semaine),
                    ),
                    const SizedBox(width: 8),
                    _ChipPeriode(
                      label: 'Mois',
                      selectionne: _periode == _Periode.mois,
                      onTap: () => setState(() => _periode = _Periode.mois),
                    ),
                    const SizedBox(width: 8),
                    _ChipPeriode(
                      label: 'Année',
                      selectionne: _periode == _Periode.annee,
                      onTap: () => setState(() => _periode = _Periode.annee),
                    ),
                  ],
                ),
              ),
            ),

            if (async.isLoading && !async.hasValue)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                ),
              )
            else if (async.hasError && !async.hasValue)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(
                      child:
                          Text('Chargement impossible. Vérifie ta connexion.')),
                ),
              )
            else ...[
              // --- Statistiques ---
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    mainAxisExtent: 136 *
                        MediaQuery.textScalerOf(context)
                            .scale(1)
                            .clamp(1.0, 1.6),
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, i) => _CarteStat(stat: stats[i]),
                    childCount: stats.length,
                  ),
                ),
              ),

              // --- Montant ---
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [AppColors.primaryDark, AppColors.primary],
                      ),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${_estLivreur ? 'Montant des courses' : 'Total dépensé'} (${_libellePeriode(_periode)})',
                                style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontSize: 13),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                fcfa(total, cfa: true),
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 24,
                                    fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Icon(
                              _estLivreur
                                  ? Icons.savings_outlined
                                  : Icons.payments_outlined,
                              color: Colors.white,
                              size: 26),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // --- Bascule graphique ---
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text('Répartition des missions',
                            style: Theme.of(context).textTheme.titleLarge),
                      ),
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            _BoutonTypeGraphique(
                              icone: Icons.bar_chart_rounded,
                              actif: _typeGraphique == _TypeGraphique.barres,
                              onTap: () => setState(
                                  () => _typeGraphique = _TypeGraphique.barres),
                            ),
                            _BoutonTypeGraphique(
                              icone: Icons.donut_large_rounded,
                              actif: _typeGraphique == _TypeGraphique.cercle,
                              onTap: () => setState(
                                  () => _typeGraphique = _TypeGraphique.cercle),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // --- Graphique ---
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    height: 280,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      child: _typeGraphique == _TypeGraphique.barres
                          ? _GraphiqueBarres(
                              key: const ValueKey('barres'),
                              labels: labels,
                              effectuees: effectuees,
                              annulees: annulees,
                            )
                          : _GraphiqueCercle(
                              key: const ValueKey('cercle'),
                              livrees: livrees.length,
                              annulees: nbAnnulees,
                              enCours: nbEnCours,
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _libellePeriode(_Periode p) {
    switch (p) {
      case _Periode.semaine:
        return 'cette semaine';
      case _Periode.mois:
        return 'ce mois';
      case _Periode.annee:
        return 'cette année';
    }
  }
}

class _Stat {
  final String label;
  final String valeur;
  final IconData icone;
  final Color couleur;
  const _Stat(this.label, this.valeur, this.icone, this.couleur);
}

class _CarteStat extends StatelessWidget {
  final _Stat stat;
  const _CarteStat({required this.stat});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: stat.couleur.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(stat.icone, color: stat.couleur, size: 20),
          ),
          const Spacer(),
          Text(stat.valeur,
              style: Theme.of(context).textTheme.headlineMedium,
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
          Text(stat.label,
              style: Theme.of(context).textTheme.bodyMedium,
              overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}

class _ChipPeriode extends StatelessWidget {
  final String label;
  final bool selectionne;
  final VoidCallback onTap;
  const _ChipPeriode(
      {required this.label, required this.selectionne, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: BoxDecoration(
          color: selectionne ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: selectionne ? AppColors.primary : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selectionne ? Colors.white : AppColors.textPrimary,
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

class _BoutonTypeGraphique extends StatelessWidget {
  final IconData icone;
  final bool actif;
  final VoidCallback onTap;
  const _BoutonTypeGraphique(
      {required this.icone, required this.actif, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: actif ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icone,
            size: 20, color: actif ? Colors.white : AppColors.textSecondary),
      ),
    );
  }
}

/// Barres : livrées vs non abouties, sur les 6 derniers mois.
class _GraphiqueBarres extends StatelessWidget {
  final List<String> labels;
  final List<double> effectuees;
  final List<double> annulees;
  const _GraphiqueBarres(
      {super.key,
      required this.labels,
      required this.effectuees,
      required this.annulees});

  @override
  Widget build(BuildContext context) {
    final maxValeur = [...effectuees, ...annulees].fold<double>(0, math.max);
    return BarChart(
      BarChartData(
        alignment: BarChartAlignment.spaceAround,
        maxY: math.max(4, maxValeur + 1),
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          leftTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (valeur, meta) {
                final i = valeur.toInt();
                if (i < 0 || i >= labels.length) return const SizedBox();
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(labels[i],
                      style: const TextStyle(
                          color: AppColors.textSecondary, fontSize: 12)),
                );
              },
            ),
          ),
        ),
        barGroups: List.generate(labels.length, (i) {
          return BarChartGroupData(
            x: i,
            barRods: [
              BarChartRodData(
                toY: effectuees[i],
                color: AppColors.primary,
                width: 8,
                borderRadius: BorderRadius.circular(4),
              ),
              BarChartRodData(
                toY: annulees[i],
                color: AppColors.danger.withValues(alpha: 0.6),
                width: 8,
                borderRadius: BorderRadius.circular(4),
              ),
            ],
            barsSpace: 4,
          );
        }),
      ),
    );
  }
}

/// Donut : livrées / non abouties / en cours, sur la période choisie.
class _GraphiqueCercle extends StatelessWidget {
  final int livrees;
  final int annulees;
  final int enCours;
  const _GraphiqueCercle(
      {super.key,
      required this.livrees,
      required this.annulees,
      required this.enCours});

  @override
  Widget build(BuildContext context) {
    if (livrees + annulees + enCours == 0) {
      return Center(
        child: Text('Aucune mission sur la période',
            style: Theme.of(context).textTheme.bodyMedium),
      );
    }
    return Row(
      children: [
        Expanded(
          child: PieChart(
            PieChartData(
              sectionsSpace: 3,
              centerSpaceRadius: 50,
              sections: [
                if (livrees > 0)
                  PieChartSectionData(
                      value: livrees.toDouble(),
                      color: AppColors.primary,
                      title: '',
                      radius: 26),
                if (annulees > 0)
                  PieChartSectionData(
                      value: annulees.toDouble(),
                      color: AppColors.danger,
                      title: '',
                      radius: 26),
                if (enCours > 0)
                  PieChartSectionData(
                      value: enCours.toDouble(),
                      color: AppColors.accent,
                      title: '',
                      radius: 26),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _LegendeGraphique(
                couleur: AppColors.primary,
                label: 'Livrées',
                valeur: '$livrees'),
            const SizedBox(height: 12),
            _LegendeGraphique(
                couleur: AppColors.danger,
                label: 'Non abouties',
                valeur: '$annulees'),
            const SizedBox(height: 12),
            _LegendeGraphique(
                couleur: AppColors.accent,
                label: 'En cours',
                valeur: '$enCours'),
          ],
        ),
      ],
    );
  }
}

class _LegendeGraphique extends StatelessWidget {
  final Color couleur;
  final String label;
  final String valeur;
  const _LegendeGraphique(
      {required this.couleur, required this.label, required this.valeur});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: couleur, shape: BoxShape.circle)),
        const SizedBox(width: 8),
        Text('$label ',
            style:
                const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
        Text(valeur,
            style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w700)),
      ],
    );
  }
}
