import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/providers.dart';

const _tagsPositifs = [
  'Ponctuel',
  'Aimable',
  'Colis bien protégé',
  'Rapide',
  'Bonne communication'
];
const _tagsNegatifs = [
  'En retard',
  'Peu aimable',
  'Colis abîmé',
  'Mauvaise communication'
];

/// Notation du livreur : écrit avis/{missionId} (un seul avis par mission,
/// mission livrée obligatoire, vérifié par les règles). La note moyenne du
/// livreur sera recalculée par une Cloud Function (plan Blaze).
class NotationScreen extends ConsumerStatefulWidget {
  final String missionId;
  const NotationScreen({super.key, required this.missionId});

  @override
  ConsumerState<NotationScreen> createState() => _NotationScreenState();
}

class _NotationScreenState extends ConsumerState<NotationScreen> {
  int _note = 0;
  final Set<String> _tags = {};
  final _commentaireController = TextEditingController();
  bool _envoi = false;

  @override
  void dispose() {
    _commentaireController.dispose();
    super.dispose();
  }

  String get _libelleNote => switch (_note) {
        1 => 'Très décevant',
        2 => 'Décevant',
        3 => 'Correct',
        4 => 'Très bien',
        5 => 'Excellent !',
        _ => 'Touche une étoile pour noter',
      };

  List<String> get _tagsAffiches =>
      _note > 0 && _note <= 3 ? _tagsNegatifs : _tagsPositifs;

  Future<void> _envoyer() async {
    final uid = ref.read(uidConnecteProvider);
    final mission = ref
        .read(missionProvider(widget.missionId))
        .maybeWhen(data: (m) => m, orElse: () => null);
    if (uid == null || mission == null) return;

    setState(() => _envoi = true);
    final commentaire = [
      if (_tags.isNotEmpty) _tags.join(', '),
      _commentaireController.text.trim(),
    ].where((t) => t.isNotEmpty).join(' — ');

    try {
      await ref.read(missionRepositoryProvider).noter(
            missionId: widget.missionId,
            clientId: uid,
            livreurId: mission.livreurId,
            note: _note,
            commentaire: commentaire,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Merci pour ton avis !'),
          backgroundColor: AppColors.success));
      context.go('/client/accueil');
    } catch (_) {
      if (!mounted) return;
      setState(() => _envoi = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Avis impossible : tu as peut-être déjà noté cette mission.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final mission = ref
        .watch(missionProvider(widget.missionId))
        .maybeWhen(data: (m) => m, orElse: () => null);
    final nomLivreur = mission == null
        ? 'ton livreur'
        : ref
                .watch(ficheLivreurParIdProvider(mission.livreurId))
                .maybeWhen(data: (f) => f?.nom, orElse: () => null) ??
            'ton livreur';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
        automaticallyImplyLeading: false,
        actions: [
          TextButton(
            onPressed: () => context.go('/client/accueil'),
            child: const Text('Passer'),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                children: [
                  Center(
                    child: Container(
                      width: 84,
                      height: 84,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [AppColors.primaryDark, AppColors.primary],
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.person_rounded,
                          color: Colors.white, size: 42),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Comment s\'est passée ta livraison avec $nomLivreur ?',
                    style: Theme.of(context).textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(5, (i) {
                      final active = i < _note;
                      return GestureDetector(
                        onTap: () => setState(() {
                          _note = i + 1;
                          _tags.clear();
                        }),
                        child: AnimatedScale(
                          scale: active ? 1.12 : 1.0,
                          duration: const Duration(milliseconds: 150),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Icon(
                              active
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              size: 46,
                              color:
                                  active ? AppColors.accent : AppColors.border,
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _libelleNote,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: _note == 0
                          ? AppColors.textSecondary
                          : AppColors.textPrimary,
                    ),
                  ),
                  if (_note > 0) ...[
                    const SizedBox(height: 24),
                    Text(
                        _note <= 3
                            ? 'Qu\'est-ce qui n\'a pas été ?'
                            : 'Qu\'as-tu apprécié ?',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _tagsAffiches.map((tag) {
                        return FilterChip(
                          label: Text(tag),
                          selected: _tags.contains(tag),
                          onSelected: (v) => setState(
                              () => v ? _tags.add(tag) : _tags.remove(tag)),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: _commentaireController,
                      maxLines: 3,
                      maxLength: 200,
                      decoration: const InputDecoration(
                          hintText: 'Un commentaire ? (optionnel)'),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: (_note == 0 || _envoi || mission == null)
                      ? null
                      : _envoyer,
                  child: _envoi
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Text('Envoyer mon avis'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
