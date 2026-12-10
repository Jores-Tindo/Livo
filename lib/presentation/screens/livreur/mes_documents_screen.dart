import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/providers.dart';
import '../../../domain/entities/fiche_livreur.dart';

/// État réel du dossier du livreur (candidatures/{uid} + statut du profil).
///
/// LIMITE SPARK : Firebase Storage n'est pas disponible, donc les fichiers
/// ne peuvent pas encore être renvoyés depuis l'app.
class MesDocumentsScreen extends ConsumerWidget {
  const MesDocumentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statut = ref.watch(profilUtilisateurProvider).maybeWhen(
        data: (p) => p?.statutCandidature ?? 'aucune', orElse: () => 'aucune');
    final async = ref.watch(candidatureProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Mes documents'),
        backgroundColor: AppColors.background,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
      ),
      body: SafeArea(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) =>
              const Center(child: Text('Impossible de charger ton dossier.')),
          data: (candidature) {
            final docs = candidature?['documents'] is Map
                ? (candidature!['documents'] as Map).cast<String, dynamic>()
                : <String, dynamic>{};
            final vehicule = candidature?['vehicule'] is Map
                ? (candidature!['vehicule'] as Map)['type'] as String?
                : null;
            final libelleVehicule = FicheLivreur(
              uid: '',
              nom: '',
              typeVehicule: FicheLivreur.normaliserVehicule(vehicule),
              immatriculation: null,
              zones: const [],
              note: 0,
              nombreLivraisons: 0,
              disponible: false,
              valide: false,
            ).libelleVehicule;

            final items = [
              _Doc('Pièce d\'identité', 'CNI, passeport ou carte consulaire',
                  Icons.badge_outlined, docs['pieceIdentiteFournie'] == true),
              _Doc(
                  'Photo de profil',
                  'Visage bien visible',
                  Icons.face_retouching_natural_outlined,
                  docs['photoProfilFournie'] == true),
              _Doc(
                  'Véhicule déclaré',
                  vehicule == null ? 'Non renseigné' : libelleVehicule,
                  Icons.two_wheeler_outlined,
                  vehicule != null),
            ];

            return ListView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              children: [
                _BandeauStatut(statut: statut),
                const SizedBox(height: 16),
                for (final d in items) ...[
                  _CarteDocument(doc: d, statut: statut),
                  const SizedBox(height: 12),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Doc {
  final String titre;
  final String sousTitre;
  final IconData icone;
  final bool fourni;
  const _Doc(this.titre, this.sousTitre, this.icone, this.fourni);
}

(Color, String, IconData) _config(String statut, bool fourni) {
  if (!fourni)
    return (AppColors.danger, 'Manquant', Icons.error_outline_rounded);
  switch (statut) {
    case 'valide':
      return (AppColors.success, 'Validé', Icons.check_circle_rounded);
    case 'refuse':
      return (AppColors.danger, 'Refusé', Icons.cancel_rounded);
    case 'suspendu':
      return (AppColors.danger, 'Suspendu', Icons.block_rounded);
    default:
      return (
        AppColors.statutEnAttente,
        'En attente',
        Icons.hourglass_top_rounded
      );
  }
}

class _BandeauStatut extends StatelessWidget {
  final String statut;
  const _BandeauStatut({required this.statut});

  @override
  Widget build(BuildContext context) {
    final (couleur, libelle, icone) = _config(statut, true);
    final texte = switch (statut) {
      'valide' => 'Ton dossier est validé. Tu peux recevoir des missions.',
      'refuse' =>
        'Ton dossier a été refusé. Contacte le support pour savoir pourquoi.',
      'suspendu' => 'Ton compte est suspendu. Contacte le support.',
      _ => 'Ton dossier est en cours de vérification par l\'équipe Livo.',
    };
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: couleur.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(icone, color: couleur),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Dossier : $libelle',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, color: couleur)),
                const SizedBox(height: 2),
                Text(texte, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CarteDocument extends StatelessWidget {
  final _Doc doc;
  final String statut;
  const _CarteDocument({required this.doc, required this.statut});

  void _mettreAJour(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Envoi de documents'),
        content: const Text(
            'L\'envoi de documents depuis l\'application arrive bientôt. '
            'En attendant, contacte le support : l\'équipe Livo vérifiera ta pièce avec toi.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Fermer')),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              context.push('/profil/aide');
            },
            child: const Text('Contacter le support'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final (couleur, libelle, icone) = _config(statut, doc.fourni);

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
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(doc.icone, color: AppColors.primary, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(doc.titre,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(doc.sousTitre,
                        style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: couleur.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icone, color: couleur, size: 14),
                    const SizedBox(width: 4),
                    Text(libelle,
                        style: TextStyle(
                            color: couleur,
                            fontSize: 12,
                            fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => _mettreAJour(context),
                style: TextButton.styleFrom(minimumSize: const Size(0, 40)),
                icon: const Icon(Icons.upload_outlined, size: 16),
                label: const Text('Mettre à jour'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
