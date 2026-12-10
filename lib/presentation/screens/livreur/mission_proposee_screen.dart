import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/providers.dart';
import '../../../domain/entities/mission.dart';

String _fcfa(int valeur) {
  final s = valeur.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
    b.write(s[i]);
  }
  return '$b F CFA';
}

/// Proposition reçue par le livreur. Le décompte suit celui du client
/// (45 s à partir de l'envoi, champ majLe). Si le client annule ou si la
/// proposition expire, l'écran se ferme tout seul.
class MissionProposeeScreen extends ConsumerStatefulWidget {
  final String missionId;
  const MissionProposeeScreen({super.key, required this.missionId});

  @override
  ConsumerState<MissionProposeeScreen> createState() =>
      _MissionProposeeScreenState();
}

class _MissionProposeeScreenState extends ConsumerState<MissionProposeeScreen> {
  static const _fenetre = 45;
  Timer? _timer;
  bool _reponseEnCours = false;
  bool _ferme = false;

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

  // Décompte basé sur l'horloge du téléphone uniquement (indépendant d'un
  // éventuel décalage d'heure avec le serveur).
  DateTime? _majVue;
  DateTime _debutLocal = DateTime.now();

  int _restantes(Mission m) {
    if (m.majLe != _majVue) {
      _majVue = m.majLe;
      _debutLocal = DateTime.now();
    }
    final ecoulees = DateTime.now().difference(_debutLocal).inSeconds;
    return (_fenetre - ecoulees).clamp(0, _fenetre);
  }

  void _fermer([String? message]) {
    if (_ferme || !mounted) return;
    _ferme = true;
    _timer?.cancel();
    if (message != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/livreur/accueil');
    }
  }

  Future<void> _repondre({required bool accepter}) async {
    if (_reponseEnCours) return;
    setState(() => _reponseEnCours = true);
    try {
      await ref
          .read(missionRepositoryProvider)
          .changerStatut(widget.missionId, accepter ? 'acceptee' : 'refusee');
      if (!mounted) return;
      if (accepter) {
        _ferme = true;
        _timer?.cancel();
        context.pushReplacement('/livreur/mission-en-cours',
            extra: widget.missionId);
      } else {
        _fermer();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _reponseEnCours = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:
              Text('Réponse impossible : la proposition a peut-être expiré.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Le client a annulé, ou la mission a changé de statut sans nous.
    ref.listen<AsyncValue<Mission?>>(missionProvider(widget.missionId),
        (_, suivant) {
      if (!suivant.hasValue || _reponseEnCours) return;
      final m = suivant.value;
      if (m == null || m.statut != 'proposee') {
        WidgetsBinding.instance.addPostFrameCallback(
            (_) => _fermer('Cette proposition n\'est plus disponible.'));
      }
    });

    final async = ref.watch(missionProvider(widget.missionId));

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => _Message(
            texte: 'Impossible de charger la proposition.',
            onRetour: () => _fermer(),
          ),
          data: (m) {
            if (m == null) {
              return _Message(
                  texte: 'Proposition introuvable.', onRetour: () => _fermer());
            }
            final restantes = _restantes(m);
            if (restantes == 0 && m.statut == 'proposee' && !_reponseEnCours) {
              WidgetsBinding.instance.addPostFrameCallback(
                  (_) => _fermer('Temps écoulé : la proposition a expiré.'));
            }
            return _contenu(context, m, restantes);
          },
        ),
      ),
    );
  }

  Widget _contenu(BuildContext context, Mission m, int restantes) {
    final progression = restantes / _fenetre;
    final urgent = restantes <= 10;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      child: Column(
        children: [
          // --- Décompte ---
          Row(
            children: [
              Text('Nouvelle mission',
                  style: Theme.of(context).textTheme.headlineMedium),
              const Spacer(),
              SizedBox(
                width: 52,
                height: 52,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 52,
                      height: 52,
                      child: CircularProgressIndicator(
                        value: progression,
                        strokeWidth: 4,
                        backgroundColor: AppColors.border,
                        valueColor: AlwaysStoppedAnimation(
                            urgent ? AppColors.danger : AppColors.primary),
                      ),
                    ),
                    Text(
                      '$restantes',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color:
                            urgent ? AppColors.danger : AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          Expanded(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  // --- Montant ---
                  Container(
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
                      children: [
                        Text(
                          _fcfa(m.montant),
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 32,
                              fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [
                            if (m.distanceKm != null)
                              '${m.distanceKm!.toStringAsFixed(1)} km',
                            m.clientNom,
                          ].join(' • '),
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // --- Trajet ---
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Column(
                              children: [
                                Container(
                                  width: 12,
                                  height: 12,
                                  decoration: const BoxDecoration(
                                      color: AppColors.primary,
                                      shape: BoxShape.circle),
                                ),
                                Container(
                                    width: 2,
                                    height: 36,
                                    color: AppColors.border),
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
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall),
                                  Text(m.departAdresse,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyLarge),
                                  const SizedBox(height: 26),
                                  Text('Livraison',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall),
                                  Text(m.arriveeAdresse,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyLarge),
                                  if (m.repere != null) ...[
                                    const SizedBox(height: 4),
                                    Text('Repère : ${m.repere}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 32, color: AppColors.border),
                        Row(
                          children: [
                            const Icon(Icons.inventory_2_outlined,
                                color: AppColors.textSecondary, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                m.description.isEmpty
                                    ? 'Aucune description'
                                    : m.description,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // --- Actions ---
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 56,
                  child: OutlinedButton(
                    onPressed: _reponseEnCours
                        ? null
                        : () => _repondre(accepter: false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.danger,
                      side: const BorderSide(color: AppColors.danger),
                      minimumSize: const Size(0, 56),
                    ),
                    child: const Text('Refuser'),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 56,
                  child: ElevatedButton(
                    onPressed: _reponseEnCours
                        ? null
                        : () => _repondre(accepter: true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.success,
                      minimumSize: const Size(0, 56),
                    ),
                    child: _reponseEnCours
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                                strokeWidth: 2.5, color: Colors.white))
                        : const Text('Accepter la mission'),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final String texte;
  final VoidCallback onRetour;
  const _Message({required this.texte, required this.onRetour});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.info_outline_rounded,
                size: 48, color: AppColors.textSecondary),
            const SizedBox(height: 12),
            Text(texte, textAlign: TextAlign.center),
            const SizedBox(height: 20),
            ElevatedButton(onPressed: onRetour, child: const Text('Retour')),
          ],
        ),
      ),
    );
  }
}
