import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatage.dart';
import '../../../data/providers.dart';
import '../../../domain/entities/avis.dart';

/// Les avis reçus par le livreur : moyenne, répartition, points cités,
/// et liste des commentaires (anonymes).
class MesAvisScreen extends ConsumerWidget {
  const MesAvisScreen({super.key});

  static const _pointsForts = [
    'Ponctuel',
    'Aimable',
    'Colis bien protégé',
    'Rapide',
    'Bonne communication',
  ];
  static const _pointsFaibles = [
    'En retard',
    'Peu aimable',
    'Colis abîmé',
    'Mauvaise communication',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(mesAvisProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Mes avis'),
        backgroundColor: AppColors.background,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
      ),
      body: SafeArea(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) =>
              const Center(child: Text('Impossible de charger tes avis.')),
          data: (avis) =>
              avis.isEmpty ? _vide(context) : _contenu(context, avis),
        ),
      ),
    );
  }

  Widget _vide(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.star_outline_rounded,
                size: 64, color: AppColors.border),
            const SizedBox(height: 12),
            Text('Pas encore d\'avis',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            const Text(
              'Après chaque livraison, la personne qui reçoit le colis peut te noter.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _contenu(BuildContext context, List<Avis> avis) {
    final moyenne = avis.fold<int>(0, (s, a) => s + a.note) / avis.length;
    final parNote = {
      for (var n = 1; n <= 5; n++) n: avis.where((a) => a.note == n).length
    };
    final forts = _compter(avis, _pointsForts);
    final faibles = _compter(avis, _pointsFaibles);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        // --- Résumé ---
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.primaryDark, AppColors.primary],
            ),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            children: [
              Column(
                children: [
                  Text(moyenne.toStringAsFixed(1),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 42,
                          fontWeight: FontWeight.w800)),
                  _Etoiles(note: moyenne.round(), taille: 16, clair: true),
                  const SizedBox(height: 4),
                  Text('${avis.length} avis',
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 12)),
                ],
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  children: [
                    for (var n = 5; n >= 1; n--)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Text('$n',
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 12)),
                            const SizedBox(width: 4),
                            const Icon(Icons.star_rounded,
                                size: 12, color: Colors.white),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: parNote[n]! / avis.length,
                                  minHeight: 6,
                                  backgroundColor:
                                      Colors.white.withValues(alpha: 0.2),
                                  valueColor: const AlwaysStoppedAnimation(
                                      AppColors.accent),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 20,
                              child: Text('${parNote[n]}',
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 12)),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // --- Points cités ---
        if (forts.isNotEmpty || faibles.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('Ce qu\'on dit de toi',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in forts.entries)
                _Pastille(
                    texte: '${e.key} · ${e.value}',
                    icone: Icons.thumb_up_alt_rounded,
                    couleur: AppColors.success),
              for (final e in faibles.entries)
                _Pastille(
                    texte: '${e.key} · ${e.value}',
                    icone: Icons.thumb_down_alt_rounded,
                    couleur: AppColors.danger),
            ],
          ),
        ],

        // --- Liste ---
        const SizedBox(height: 20),
        Text('Tous les avis', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        for (final a in avis) ...[
          _CarteAvis(avis: a),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  /// Nombre d'avis qui citent chaque point (les plus cités d'abord).
  Map<String, int> _compter(List<Avis> avis, List<String> points) {
    final compte = <String, int>{};
    for (final p in points) {
      final n = avis.where((a) => a.commentaire.contains(p)).length;
      if (n > 0) compte[p] = n;
    }
    final trie = compte.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Map.fromEntries(trie);
  }
}

class _CarteAvis extends StatelessWidget {
  final Avis avis;
  const _CarteAvis({required this.avis});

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
          Row(
            children: [
              _Etoiles(note: avis.note),
              const Spacer(),
              Icon(
                  avis.parDestinataire
                      ? Icons.person_pin_circle_outlined
                      : Icons.person_outline_rounded,
                  size: 14,
                  color: AppColors.textSecondary),
              const SizedBox(width: 4),
              Text(avis.parDestinataire ? 'Destinataire' : 'Client',
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textSecondary)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            avis.commentaire.isEmpty ? 'Sans commentaire' : avis.commentaire,
            style: TextStyle(
              color: avis.commentaire.isEmpty
                  ? AppColors.textSecondary
                  : AppColors.textPrimary,
              fontStyle: avis.commentaire.isEmpty
                  ? FontStyle.italic
                  : FontStyle.normal,
            ),
          ),
          if (avis.creeLe != null) ...[
            const SizedBox(height: 8),
            Text(dateHeure(avis.creeLe!),
                style: const TextStyle(
                    fontSize: 12, color: AppColors.textSecondary)),
          ],
        ],
      ),
    );
  }
}

class _Etoiles extends StatelessWidget {
  final int note;
  final double taille;
  final bool clair;
  const _Etoiles({required this.note, this.taille = 18, this.clair = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final pleine = i < note;
        return Icon(
          pleine ? Icons.star_rounded : Icons.star_outline_rounded,
          size: taille,
          color: pleine
              ? AppColors.accent
              : (clair
                  ? Colors.white.withValues(alpha: 0.5)
                  : AppColors.border),
        );
      }),
    );
  }
}

class _Pastille extends StatelessWidget {
  final String texte;
  final IconData icone;
  final Color couleur;
  const _Pastille(
      {required this.texte, required this.icone, required this.couleur});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: couleur.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 14, color: couleur),
          const SizedBox(width: 6),
          Text(texte,
              style: TextStyle(
                  fontSize: 13, color: couleur, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
