import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/statut_mission.dart';
import '../../../core/widgets/carte_mission.dart';
import '../../../data/providers.dart';
import '../../../domain/entities/mission.dart';
import '../../../domain/entities/profil_livreur.dart';
import '../../../domain/entities/utilisateur.dart';

/// Onglet Accueil du client (dans ClientShellScreen, pas de Scaffold).
class ClientAccueilScreen extends ConsumerWidget {
  const ClientAccueilScreen({super.key});

  String get _salutation {
    final heure = DateTime.now().hour;
    if (heure < 12) return 'Bonjour';
    if (heure < 18) return 'Bon après-midi';
    return 'Bonsoir';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prenom = ref.watch(profilUtilisateurProvider).maybeWhen(
        data: (p) => (p?.nom ?? '').trim().split(' ').first, orElse: () => '');
    final livreurs = ref.watch(livreursDisponiblesProvider);
    final missions = ref
        .watch(mesMissionsClientProvider)
        .maybeWhen(data: (l) => l, orElse: () => const <Mission>[]);
    final enCours = missions.where((m) => missionEnCours(m.statut)).toList();
    final recentes = missions.take(3).toList();
    final nonLues = ref
        .watch(notificationsProvider)
        .maybeWhen(data: (l) => l.where((n) => !n.lu).length, orElse: () => 0);

    return Container(
      color: AppColors.background,
      child: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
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
                      child: const Icon(Icons.bolt_rounded,
                          color: Colors.white, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              prenom.isEmpty
                                  ? '$_salutation '
                                  : '$_salutation $prenom ',
                              style: Theme.of(context).textTheme.bodyMedium),
                          Text('Où veux-tu envoyer un colis ?',
                              style: Theme.of(context).textTheme.titleLarge),
                        ],
                      ),
                    ),
                    _BoutonIcone(
                      icone: Icons.notifications_none_rounded,
                      badge: nonLues > 0,
                      onTap: () => context.push('/notifications',
                          extra: RoleUtilisateur.client),
                    ),
                  ],
                ),
              ),
            ),

            // --- Mission en cours ---
            if (enCours.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                  child: _BanniereEnCours(
                    mission: enCours.first,
                    onTap: () => ouvrirMission(context, enCours.first),
                  ),
                ),
              ),

            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                child: _CarteCTA(
                    onTap: () => context.push('/client/nouvelle-mission')),
              ),
            ),

            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Livreurs disponibles',
                        style: Theme.of(context).textTheme.titleLarge),
                    TextButton(
                      onPressed: () =>
                          context.push('/client/livreurs-disponibles'),
                      child: const Text('Voir tout'),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: livreurs.when(
                loading: () => const SizedBox(
                    height: 120,
                    child: Center(child: CircularProgressIndicator())),
                error: (_, __) => const _Vide(
                    icone: Icons.wifi_off_rounded,
                    titre: 'Chargement impossible',
                    texte: 'Vérifie ta connexion internet.'),
                data: (liste) => liste.isEmpty
                    ? const _Vide(
                        icone: Icons.two_wheeler_outlined,
                        titre: 'Aucun livreur en ligne',
                        texte: 'Réessaie dans quelques minutes.')
                    : SizedBox(
                        height: 178,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          itemCount: liste.length > 10 ? 10 : liste.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 12),
                          itemBuilder: (context, i) => _CarteLivreur(
                            livreur: liste[i],
                            onTap: () =>
                                context.push('/client/nouvelle-mission'),
                          ),
                        ),
                      ),
              ),
            ),

            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 32, 24, 12),
                child: Text('Missions récentes',
                    style: Theme.of(context).textTheme.titleLarge),
              ),
            ),
            if (recentes.isEmpty)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(bottom: 32),
                  child: _Vide(
                      icone: Icons.inbox_outlined,
                      titre: 'Aucune mission pour l\'instant',
                      texte: 'Tes livraisons récentes apparaîtront ici'),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
                sliver: SliverList.separated(
                  itemCount: recentes.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, i) => CarteMission(
                    mission: recentes[i],
                    onTap: () => ouvrirMission(context, recentes[i]),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BanniereEnCours extends StatelessWidget {
  final Mission mission;
  final VoidCallback onTap;
  const _BanniereEnCours({required this.mission, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final (couleur, libelle, icone) = configStatutMission(mission.statut);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: couleur.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: couleur.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Icon(icone, color: couleur, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Mission en cours • $libelle',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(mission.arriveeAdresse,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: onTap,
            style: ElevatedButton.styleFrom(minimumSize: const Size(0, 44)),
            child: const Text('Suivre'),
          ),
        ],
      ),
    );
  }
}

class _Vide extends StatelessWidget {
  final IconData icone;
  final String titre;
  final String texte;
  const _Vide({required this.icone, required this.titre, required this.texte});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Container(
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
                color: AppColors.primary.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(icone, size: 26, color: AppColors.primary),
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

class _CarteCTA extends StatefulWidget {
  final VoidCallback onTap;
  const _CarteCTA({required this.onTap});

  @override
  State<_CarteCTA> createState() => _CarteCTAState();
}

class _CarteCTAState extends State<_CarteCTA> {
  bool _pressee = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressee = true),
      onTapUp: (_) => setState(() => _pressee = false),
      onTapCancel: () => setState(() => _pressee = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressee ? 0.98 : 1.0,
        duration: const Duration(milliseconds: 100),
        child: Container(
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
                color: AppColors.primary.withValues(alpha: 0.35),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Envoyer un colis',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Text('Trouve un livreur en quelques secondes',
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 14)),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Commencer',
                              style: TextStyle(
                                  color: AppColors.primaryDark,
                                  fontWeight: FontWeight.w600)),
                          SizedBox(width: 6),
                          Icon(Icons.arrow_forward_rounded,
                              size: 16, color: AppColors.primaryDark),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(Icons.local_shipping_outlined,
                    color: Colors.white, size: 34),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CarteLivreur extends StatelessWidget {
  final ProfilLivreur livreur;
  final VoidCallback onTap;
  const _CarteLivreur({required this.livreur, required this.onTap});

  IconData get _icone {
    switch (livreur.vehicule) {
      case 'Vélo':
        return Icons.pedal_bike_outlined;
      case 'Voiture':
        return Icons.directions_car_outlined;
      case 'À pied':
        return Icons.directions_walk_outlined;
      default:
        return Icons.two_wheeler_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 148,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(_icone, color: AppColors.primary, size: 22),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    width: 13,
                    height: 13,
                    decoration: BoxDecoration(
                      color: AppColors.success,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.surface, width: 2),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(livreur.nom,
                style: Theme.of(context).textTheme.labelLarge,
                overflow: TextOverflow.ellipsis),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.star_rounded,
                    color: AppColors.accent, size: 14),
                const SizedBox(width: 2),
                Text(
                    livreur.note == 0
                        ? 'Nouveau'
                        : livreur.note.toStringAsFixed(1),
                    style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              livreur.zones.isEmpty ? livreur.vehicule : livreur.zones.first,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
