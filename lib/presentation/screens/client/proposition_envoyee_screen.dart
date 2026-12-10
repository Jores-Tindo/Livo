import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/providers.dart';
import '../../../domain/entities/mission.dart';

/// Attente de la réponse du livreur, suivie en temps réel.
/// Décompte de 45 s à partir de l'envoi (majLe). Sans réponse, le client
/// marque la mission « expiree » et peut la proposer à un autre livreur.
class PropositionEnvoyeeScreen extends ConsumerStatefulWidget {
  final String missionId;
  const PropositionEnvoyeeScreen({super.key, required this.missionId});

  @override
  ConsumerState<PropositionEnvoyeeScreen> createState() =>
      _PropositionEnvoyeeScreenState();
}

class _PropositionEnvoyeeScreenState
    extends ConsumerState<PropositionEnvoyeeScreen> {
  static const _fenetre = 45;
  Timer? _timer;
  bool _expirationEnvoyee = false;
  bool _redirige = false;
  bool _action = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  int _restantes(Mission m) {
    final debut = m.majLe;
    if (debut == null) return _fenetre;
    final ecoulees = DateTime.now().difference(debut).inSeconds;
    return (_fenetre - ecoulees).clamp(0, _fenetre);
  }

  Future<void> _annuler() async {
    if (_action) return;
    setState(() => _action = true);
    try {
      await ref.read(missionRepositoryProvider).annuler(widget.missionId);
    } catch (_) {
      // Déjà acceptée ou expirée : on laisse l'écran se mettre à jour.
    }
    if (mounted) context.go('/client/accueil');
  }

  void _autreLivreur() {
    context.pushReplacement('/client/liste-livreurs', extra: widget.missionId);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<Mission?>>(missionProvider(widget.missionId),
        (_, suivant) {
      final m = suivant.maybeWhen(data: (m) => m, orElse: () => null);
      if (m != null && m.estActive && !_redirige) {
        _redirige = true;
        _timer?.cancel();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            context.pushReplacement('/client/suivi', extra: widget.missionId);
          }
        });
      }
    });

    final async = ref.watch(missionProvider(widget.missionId));

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: async.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => _Bloc(
              icone: Icons.wifi_off_rounded,
              couleur: AppColors.textSecondary,
              titre: 'Chargement impossible',
              texte: 'Vérifie ta connexion internet.',
              boutons: [
                _Bouton(
                    'Retour à l\'accueil', () => context.go('/client/accueil'),
                    principal: true),
              ],
            ),
            data: (m) {
              if (m == null) {
                return _Bloc(
                  icone: Icons.search_off_rounded,
                  couleur: AppColors.textSecondary,
                  titre: 'Mission introuvable',
                  texte: '',
                  boutons: [
                    _Bouton('Retour à l\'accueil',
                        () => context.go('/client/accueil'),
                        principal: true),
                  ],
                );
              }
              final nom = ref
                      .watch(ficheLivreurParIdProvider(m.livreurId))
                      .maybeWhen(data: (f) => f?.nom, orElse: () => null) ??
                  'le livreur';

              switch (m.statut) {
                case 'proposee':
                  final restantes = _restantes(m);
                  if (restantes == 0 && !_expirationEnvoyee) {
                    _expirationEnvoyee = true;
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      ref
                          .read(missionRepositoryProvider)
                          .expirer(widget.missionId)
                          .catchError((_) {});
                    });
                  }
                  return _attente(context, nom, restantes);
                case 'refusee':
                case 'expiree':
                  return _Bloc(
                    icone: m.statut == 'refusee'
                        ? Icons.block_rounded
                        : Icons.schedule_rounded,
                    couleur: AppColors.statutEnAttente,
                    titre: m.statut == 'refusee'
                        ? '$nom n\'est pas disponible'
                        : '$nom n\'a pas répondu',
                    texte:
                        'Pas de souci, choisis un autre livreur disponible pour ta mission.',
                    boutons: [
                      _Bouton('Proposer à un autre livreur', _autreLivreur,
                          principal: true),
                      _Bouton('Retour à l\'accueil',
                          () => context.go('/client/accueil')),
                    ],
                  );
                case 'annulee':
                  return _Bloc(
                    icone: Icons.cancel_rounded,
                    couleur: AppColors.danger,
                    titre: 'Mission annulée',
                    texte: '',
                    boutons: [
                      _Bouton('Retour à l\'accueil',
                          () => context.go('/client/accueil'),
                          principal: true),
                    ],
                  );
                default:
                  return _Bloc(
                    icone: Icons.check_circle_rounded,
                    couleur: AppColors.success,
                    titre: '$nom a accepté !',
                    texte: 'Ouverture du suivi…',
                    boutons: const [],
                  );
              }
            },
          ),
        ),
      ),
    );
  }

  Widget _attente(BuildContext context, String nom, int restantes) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: 140,
          height: 140,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 140,
                height: 140,
                child: CircularProgressIndicator(
                  value: restantes / _fenetre,
                  strokeWidth: 6,
                  backgroundColor: AppColors.border,
                  valueColor: const AlwaysStoppedAnimation(AppColors.primary),
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('$restantes',
                      style: Theme.of(context).textTheme.headlineLarge),
                  const Text('secondes',
                      style: TextStyle(
                          color: AppColors.textSecondary, fontSize: 12)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 32),
        Text('Proposition envoyée à $nom',
            style: Theme.of(context).textTheme.headlineMedium,
            textAlign: TextAlign.center),
        const SizedBox(height: 12),
        Text(
            'En attente de sa réponse. Le suivi s\'ouvrira dès qu\'il accepte.',
            style: Theme.of(context).textTheme.bodyLarge,
            textAlign: TextAlign.center),
        const SizedBox(height: 40),
        SizedBox(
          width: double.infinity,
          height: 54,
          child: OutlinedButton(
            onPressed: _action ? null : _annuler,
            child: const Text('Annuler la mission'),
          ),
        ),
      ],
    );
  }
}

class _Bouton {
  final String libelle;
  final VoidCallback onTap;
  final bool principal;
  const _Bouton(this.libelle, this.onTap, {this.principal = false});
}

class _Bloc extends StatelessWidget {
  final IconData icone;
  final Color couleur;
  final String titre;
  final String texte;
  final List<_Bouton> boutons;
  const _Bloc(
      {required this.icone,
      required this.couleur,
      required this.titre,
      required this.texte,
      required this.boutons});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 120,
          height: 120,
          decoration: BoxDecoration(
              shape: BoxShape.circle, color: couleur.withValues(alpha: 0.12)),
          child: Icon(icone, size: 64, color: couleur),
        ),
        const SizedBox(height: 32),
        Text(titre,
            style: Theme.of(context).textTheme.headlineMedium,
            textAlign: TextAlign.center),
        if (texte.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(texte,
              style: Theme.of(context).textTheme.bodyLarge,
              textAlign: TextAlign.center),
        ],
        const SizedBox(height: 40),
        for (final b in boutons) ...[
          SizedBox(
            width: double.infinity,
            height: 54,
            child: b.principal
                ? ElevatedButton(onPressed: b.onTap, child: Text(b.libelle))
                : TextButton(onPressed: b.onTap, child: Text(b.libelle)),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}
