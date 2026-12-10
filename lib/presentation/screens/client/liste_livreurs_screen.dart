import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/providers.dart';
import '../../../domain/entities/brouillon_mission.dart';
import '../../../domain/entities/profil_livreur.dart';

/// Livreurs disponibles. Trois modes :
///  - consultation (depuis « Voir tout ») : le bouton crée une mission ;
///  - nouvelle mission (brouillon) : « Choisir » crée la mission ;
///  - reproposition (missionId) : la mission refusée/expirée est proposée à
///    un autre livreur (l'ancien est exclu de la liste).
class ListeLivreursScreen extends ConsumerStatefulWidget {
  final bool consultation;
  final BrouillonMission? brouillon;
  final String? missionId;

  const ListeLivreursScreen(
      {super.key, this.consultation = false, this.brouillon, this.missionId});

  @override
  ConsumerState<ListeLivreursScreen> createState() =>
      _ListeLivreursScreenState();
}

class _ListeLivreursScreenState extends ConsumerState<ListeLivreursScreen> {
  String? _livreurEnCours;

  Future<void> _choisir(ProfilLivreur livreur) async {
    final brouillon = widget.brouillon;
    final missionId = widget.missionId;
    if (widget.consultation || (brouillon == null && missionId == null)) {
      context.push('/client/nouvelle-mission');
      return;
    }
    final uid = ref.read(uidConnecteProvider);
    if (uid == null || _livreurEnCours != null) return;

    setState(() => _livreurEnCours = livreur.uid);
    try {
      final repo = ref.read(missionRepositoryProvider);
      String id;
      if (missionId != null) {
        await repo.reproposer(missionId, livreur.uid);
        id = missionId;
      } else {
        id = await repo.proposer(
            clientId: uid, livreurId: livreur.uid, brouillon: brouillon!);
      }
      if (mounted) context.go('/client/proposition-envoyee', extra: id);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Envoi impossible. Ce livreur n\'est peut-être plus disponible, réessaie.'),
          backgroundColor: AppColors.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _livreurEnCours = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final livreurs = ref.watch(livreursDisponiblesProvider);
    final exclu = widget.missionId == null
        ? null
        : ref
            .watch(missionProvider(widget.missionId!))
            .maybeWhen(data: (m) => m?.livreurId, orElse: () => null);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(widget.missionId != null
            ? 'Choisir un autre livreur'
            : 'Livreurs disponibles'),
        backgroundColor: AppColors.background,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
      ),
      body: livreurs.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
                'Impossible de charger les livreurs. Vérifie ta connexion.',
                textAlign: TextAlign.center),
          ),
        ),
        data: (tous) {
          final liste = tous.where((l) => l.uid != exclu).toList();
          if (liste.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Aucun livreur disponible pour le moment. Réessaie dans quelques minutes.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Row(
                  children: [
                    const Icon(Icons.location_on_rounded,
                        color: AppColors.primary, size: 18),
                    const SizedBox(width: 6),
                    Text(
                      '${liste.length} livreur${liste.length > 1 ? 's' : ''} disponible${liste.length > 1 ? 's' : ''}',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  itemCount: liste.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 14),
                  itemBuilder: (context, index) {
                    final livreur = liste[index];
                    return _CarteLivreurDispo(
                      livreur: livreur,
                      libelleBouton:
                          widget.consultation ? 'Envoyer' : 'Choisir',
                      enCours: _livreurEnCours == livreur.uid,
                      onChoisir: _livreurEnCours == null
                          ? () => _choisir(livreur)
                          : null,
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CarteLivreurDispo extends StatelessWidget {
  final ProfilLivreur livreur;
  final VoidCallback? onChoisir;
  final String libelleBouton;
  final bool enCours;

  const _CarteLivreurDispo(
      {required this.livreur,
      required this.onChoisir,
      required this.libelleBouton,
      this.enCours = false});

  IconData get _icone {
    switch (livreur.vehicule) {
      case 'Vélo':
        return Icons.pedal_bike_rounded;
      case 'Voiture':
        return Icons.directions_car_filled_rounded;
      case 'À pied':
        return Icons.directions_walk_rounded;
      default:
        return Icons.two_wheeler_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.textPrimary.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: AppColors.primaryLight.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(_icone, color: AppColors.primary, size: 28),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(livreur.nom,
                    style: Theme.of(context).textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.star_rounded,
                            color: AppColors.warning, size: 16),
                        const SizedBox(width: 2),
                        Text(
                            livreur.note == 0
                                ? 'Nouveau'
                                : livreur.note.toStringAsFixed(1),
                            style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                    Text('${livreur.nombreLivraisons} livraisons',
                        style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(livreur.vehicule,
                        style: Theme.of(context).textTheme.bodySmall),
                    if (livreur.zones.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      const Icon(Icons.circle,
                          size: 3, color: AppColors.textSecondary),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(livreur.zones.join(', '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          ElevatedButton(
            onPressed: onChoisir,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            ),
            child: enCours
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : Text(libelleBouton),
          ),
        ],
      ),
    );
  }
}
