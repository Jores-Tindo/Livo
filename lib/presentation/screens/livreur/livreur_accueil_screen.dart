import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/providers.dart';
import '../../../domain/entities/mission.dart';
import '../../../domain/entities/utilisateur.dart';

String _fcfa(int valeur) {
  final s = valeur.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
    b.write(s[i]);
  }
  return '$b F';
}

/// Onglet Accueil du livreur (affiché dans LivreurShellScreen, pas de
/// Scaffold propre). Disponibilité, missions proposées et résumé du jour
/// viennent de Firestore en temps réel.
class LivreurAccueilScreen extends ConsumerStatefulWidget {
  const LivreurAccueilScreen({super.key});

  @override
  ConsumerState<LivreurAccueilScreen> createState() =>
      _LivreurAccueilScreenState();
}

class _LivreurAccueilScreenState extends ConsumerState<LivreurAccueilScreen> {
  /// Propositions déjà ouvertes automatiquement (pour ne pas les rouvrir).
  final _dejaOuvertes = <String>{};
  bool _majDisponibilite = false;

  String get _salutation {
    final heure = DateTime.now().hour;
    if (heure < 12) return 'Bonjour';
    if (heure < 18) return 'Bon après-midi';
    return 'Bonsoir';
  }

  Future<void> _changerDisponibilite(bool valeur) async {
    final uid = ref.read(uidConnecteProvider);
    if (uid == null || _majDisponibilite) return;
    setState(() => _majDisponibilite = true);
    try {
      await ref
          .read(missionRepositoryProvider)
          .definirDisponibilite(uid, valeur);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Impossible de changer ta disponibilité. Vérifie ta connexion.')));
      }
    } finally {
      if (mounted) setState(() => _majDisponibilite = false);
    }
  }

  void _ouvrirProposition(String missionId) {
    context.push('/livreur/mission-proposee', extra: missionId);
  }

  @override
  Widget build(BuildContext context) {
    // Ouvre automatiquement l'écran dès qu'une nouvelle mission arrive.
    ref.listen<AsyncValue<List<Mission>>>(missionsProposeesProvider,
        (_, suivant) {
      final liste =
          suivant.maybeWhen(data: (l) => l, orElse: () => const <Mission>[]);
      for (final m in liste) {
        if (_dejaOuvertes.add(m.id)) {
          if (ModalRoute.of(context)?.isCurrent ?? false) {
            _ouvrirProposition(m.id);
          }
          break;
        }
      }
    });

    final disponible = ref
        .watch(disponibiliteLivreurProvider)
        .maybeWhen(data: (v) => v, orElse: () => false);
    final proposees = ref.watch(missionsProposeesProvider);
    final active = ref
        .watch(missionActiveLivreurProvider)
        .maybeWhen(data: (m) => m, orElse: () => null);
    final livrees = ref
        .watch(livreesDuJourProvider)
        .maybeWhen(data: (l) => l, orElse: () => const <Mission>[]);
    final gains = livrees.fold<int>(0, (s, m) => s + m.montant);
    final nonLues = ref
        .watch(notificationsProvider)
        .maybeWhen(data: (l) => l.where((n) => !n.lu).length, orElse: () => 0);

    return Container(
      color: AppColors.background,
      child: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            // --- En-tête ---
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [AppColors.primaryDark, AppColors.primary],
                        ),
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.3),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Icon(Icons.two_wheeler_rounded,
                          color: Colors.white, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('$_salutation ',
                              style: Theme.of(context).textTheme.bodyMedium),
                          Text('Prêt à livrer ?',
                              style: Theme.of(context).textTheme.titleLarge),
                        ],
                      ),
                    ),
                    _BoutonIcone(
                      icone: Icons.notifications_none_rounded,
                      badge: nonLues > 0,
                      onTap: () => context.push('/notifications',
                          extra: RoleUtilisateur.livreur),
                    ),
                  ],
                ),
              ),
            ),

            // --- Disponibilité ---
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                child: _CarteDisponibilite(
                  disponible: disponible,
                  enCours: _majDisponibilite,
                  onChanged: _changerDisponibilite,
                ),
              ),
            ),

            // --- Mission en cours ---
            if (active != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                  child: _CarteMissionActive(
                    mission: active,
                    onTap: () => context.push('/livreur/mission-en-cours',
                        extra: active.id),
                  ),
                ),
              ),

            // --- Résumé du jour ---
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
                child: Text('Résumé du jour',
                    style: Theme.of(context).textTheme.titleLarge),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  children: [
                    Expanded(
                      child: _CarteStat(
                        icone: Icons.payments_outlined,
                        valeur: _fcfa(gains),
                        label: 'Montant des courses',
                        couleur: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _CarteStat(
                        icone: Icons.local_shipping_outlined,
                        valeur: '${livrees.length}',
                        label: 'Livraisons',
                        couleur: AppColors.info,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // --- Missions proposées ---
            if (disponible) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
                  child: Text('Missions proposées',
                      style: Theme.of(context).textTheme.titleLarge),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
                  child: proposees.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (_, __) => const _CarteInfo(
                      icone: Icons.wifi_off_rounded,
                      titre: 'Chargement impossible',
                      texte: 'Vérifie ta connexion internet.',
                    ),
                    data: (liste) => liste.isEmpty
                        ? const _CarteInfo(
                            icone: Icons.hourglass_empty_rounded,
                            titre: 'En attente de missions',
                            texte:
                                'Reste en ligne : une demande s\'ouvrira ici dès qu\'un client te choisit.',
                          )
                        : Column(
                            children: [
                              for (final m in liste) ...[
                                _CarteMissionProposee(
                                  mission: m,
                                  onTap: () => _ouvrirProposition(m.id),
                                ),
                                const SizedBox(height: 12),
                              ],
                            ],
                          ),
                  ),
                ),
              ),
            ] else
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(24, 32, 24, 32),
                  child: _CarteInfo(
                    icone: Icons.bedtime_outlined,
                    titre: 'Tu es hors ligne',
                    texte: 'Active ta disponibilité pour recevoir des missions',
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BoutonIcone extends StatelessWidget {
  final IconData icone;
  final bool badge;
  final VoidCallback onTap;

  const _BoutonIcone(
      {required this.icone, required this.onTap, this.badge = false});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Icon(icone, color: AppColors.textPrimary, size: 22),
          ),
          if (badge)
            Positioned(
              right: 8,
              top: 8,
              child: Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                    color: AppColors.danger, shape: BoxShape.circle),
              ),
            ),
        ],
      ),
    );
  }
}

class _CarteDisponibilite extends StatelessWidget {
  final bool disponible;
  final bool enCours;
  final ValueChanged<bool> onChanged;

  const _CarteDisponibilite(
      {required this.disponible,
      required this.enCours,
      required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: disponible
              ? [AppColors.primaryDark, AppColors.primary]
              : [
                  AppColors.textSecondary,
                  AppColors.textSecondary.withValues(alpha: 0.7)
                ],
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: (disponible ? AppColors.primary : AppColors.textSecondary)
                .withValues(alpha: 0.3),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              shape: BoxShape.circle,
            ),
            child: Icon(
              disponible
                  ? Icons.bolt_rounded
                  : Icons.power_settings_new_rounded,
              color: Colors.white,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  disponible ? 'Tu es en ligne' : 'Tu es hors ligne',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  disponible
                      ? 'Tu peux recevoir des missions'
                      : 'Active-toi pour recevoir des missions',
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 13),
                ),
              ],
            ),
          ),
          if (enCours)
            const Padding(
              padding: EdgeInsets.all(12),
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                    strokeWidth: 2.5, color: Colors.white),
              ),
            )
          else
            Switch(
              value: disponible,
              onChanged: onChanged,
              activeThumbColor: Colors.white,
              activeTrackColor: Colors.white.withValues(alpha: 0.4),
            ),
        ],
      ),
    );
  }
}

class _CarteMissionActive extends StatelessWidget {
  final Mission mission;
  final VoidCallback onTap;
  const _CarteMissionActive({required this.mission, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final etape = mission.statut == 'acceptee'
        ? 'En route vers la collecte'
        : 'En route vers la livraison';
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.navigation_rounded,
              color: AppColors.accent, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Mission en cours',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text('$etape • ${mission.clientNom}',
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: onTap,
            style: ElevatedButton.styleFrom(minimumSize: const Size(0, 44)),
            child: const Text('Reprendre'),
          ),
        ],
      ),
    );
  }
}

class _CarteStat extends StatelessWidget {
  final IconData icone;
  final String valeur;
  final String label;
  final Color couleur;

  const _CarteStat(
      {required this.icone,
      required this.valeur,
      required this.label,
      required this.couleur});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
                color: couleur.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12)),
            child: Icon(icone, color: couleur, size: 20),
          ),
          const SizedBox(height: 12),
          Text(valeur, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 2),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _CarteInfo extends StatelessWidget {
  final IconData icone;
  final String titre;
  final String texte;
  const _CarteInfo(
      {required this.icone, required this.titre, required this.texte});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: AppColors.textSecondary.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(icone, size: 26, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 14),
          Text(titre,
              style: Theme.of(context).textTheme.bodyLarge,
              textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text(texte,
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

class _CarteMissionProposee extends StatefulWidget {
  final Mission mission;
  final VoidCallback onTap;
  const _CarteMissionProposee({required this.mission, required this.onTap});

  @override
  State<_CarteMissionProposee> createState() => _CarteMissionProposeeState();
}

class _CarteMissionProposeeState extends State<_CarteMissionProposee> {
  bool _pressee = false;

  @override
  Widget build(BuildContext context) {
    final m = widget.mission;
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressee = true),
      onTapUp: (_) => setState(() => _pressee = false),
      onTapCancel: () => setState(() => _pressee = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressee ? 0.98 : 1.0,
        duration: const Duration(milliseconds: 100),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
                color: AppColors.statutProposee.withValues(alpha: 0.4),
                width: 1.5),
            boxShadow: [
              BoxShadow(
                color: AppColors.statutProposee.withValues(alpha: 0.15),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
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
                      color: AppColors.statutProposee.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'Nouvelle demande',
                      style: TextStyle(
                          color: AppColors.statutProposee,
                          fontSize: 12,
                          fontWeight: FontWeight.w700),
                    ),
                  ),
                  const Spacer(),
                  Text(_fcfa(m.montant),
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 16)),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    children: [
                      Container(
                          width: 10,
                          height: 10,
                          decoration: const BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle)),
                      Container(width: 2, height: 28, color: AppColors.border),
                      const Icon(Icons.location_on_rounded,
                          color: AppColors.danger, size: 14),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.departAdresse,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13)),
                        const SizedBox(height: 22),
                        Text(m.arriveeAdresse,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  onPressed: widget.onTap,
                  child: const Text('Voir la proposition'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
