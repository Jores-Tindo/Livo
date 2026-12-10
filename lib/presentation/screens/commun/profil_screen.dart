import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatage.dart';
import '../../../data/providers.dart';
import '../../../domain/entities/avis.dart';
import '../../../domain/entities/utilisateur.dart';

/// Profil partagé client / livreur, avec les vraies données Firestore.
/// Affiché dans les shells (pas de Scaffold propre).
class ProfilScreen extends ConsumerWidget {
  final RoleUtilisateur role;

  const ProfilScreen({super.key, required this.role});

  bool get _estLivreur => role == RoleUtilisateur.livreur;

  String _initiales(String nom) {
    final mots = nom.trim().split(RegExp(r'\s+')).where((m) => m.isNotEmpty);
    return mots.take(2).map((m) => m[0].toUpperCase()).join();
  }

  Future<void> _deconnecter(BuildContext context, WidgetRef ref) async {
    final confirme = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Se déconnecter'),
        content: const Text('Veux-tu vraiment te déconnecter ?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Se déconnecter',
                style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (confirme != true) return;

    try {
      await ref.read(authRepositoryProvider).deconnecter();
      if (context.mounted) context.go('/connexion');
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Déconnexion impossible. Réessaie.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profil = ref
        .watch(profilUtilisateurProvider)
        .maybeWhen(data: (p) => p, orElse: () => null);
    final fiche = _estLivreur
        ? ref
            .watch(ficheLivreurProvider)
            .maybeWhen(data: (f) => f, orElse: () => null)
        : null;

    // Avis reçus (livreur seulement) : moyenne calculée en direct.
    final avis = _estLivreur
        ? ref
            .watch(mesAvisProvider)
            .maybeWhen(data: (l) => l, orElse: () => const <Avis>[])
        : const <Avis>[];
    final moyenne = avis.isEmpty
        ? null
        : avis.fold<int>(0, (s, a) => s + a.note) / avis.length;
    final noteAffichee = moyenne ??
        ((fiche == null || fiche.note == 0) ? null : fiche.note.toDouble());

    final nom = (profil?.nom.isNotEmpty ?? false) ? profil!.nom : '…';
    final initiales = _initiales(profil?.nom ?? '');

    final vehicule = fiche == null
        ? 'Non renseigné'
        : [
            fiche.libelleVehicule,
            if (fiche.immatriculation != null) fiche.immatriculation!,
          ].join(' • ');
    final zones = (fiche == null || fiche.zones.isEmpty)
        ? 'Aucune zone choisie'
        : fiche.zones.join(', ');
    final resumeAvis = avis.isEmpty
        ? 'Pas encore d\'avis'
        : '${moyenne!.toStringAsFixed(1)} sur 5 · ${avis.length} avis';

    return Container(
      color: AppColors.background,
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          children: [
            Text('Profil', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 20),

            // --- En-tête ---
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [AppColors.primaryDark, AppColors.primary],
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: initiales.isEmpty
                        ? const Icon(Icons.person_rounded,
                            color: Colors.white, size: 32)
                        : Text(initiales,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(nom,
                            style: Theme.of(context).textTheme.titleLarge,
                            overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 2),
                        if (_estLivreur)
                          InkWell(
                            onTap: () => context.push('/livreur/mes-avis'),
                            borderRadius: BorderRadius.circular(8),
                            child: Row(
                              children: [
                                const Icon(Icons.star_rounded,
                                    color: AppColors.accent, size: 16),
                                const SizedBox(width: 2),
                                Text(
                                    noteAffichee == null
                                        ? 'Nouveau'
                                        : noteAffichee.toStringAsFixed(1),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600)),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                      '• ${fiche?.nombreLivraisons ?? 0} livraisons',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          color: AppColors.textSecondary,
                                          fontSize: 13)),
                                ),
                              ],
                            ),
                          )
                        else
                          Text(
                            profil == null || profil.telephone.isEmpty
                                ? (profil?.email ?? '')
                                : telephoneLisible(profil.telephone),
                            style: const TextStyle(
                                color: AppColors.textSecondary, fontSize: 13),
                          ),
                        const SizedBox(height: 6),
                        if (!_estLivreur || (fiche?.valide ?? false))
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.success.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _estLivreur ? 'Livreur vérifié' : 'Client Livo',
                              style: const TextStyle(
                                  color: AppColors.success,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 28),
            Text('Mon activité', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),

            if (_estLivreur) ...[
              _CarteMenu(
                icone: Icons.star_outline_rounded,
                titre: 'Mes avis',
                sousTitre: resumeAvis,
                couleurIcone: AppColors.accent,
                onTap: () => context.push('/livreur/mes-avis'),
              ),
              const SizedBox(height: 10),
              _CarteMenu(
                icone: Icons.two_wheeler_outlined,
                titre: 'Mon véhicule',
                sousTitre: vehicule,
                onTap: () => context.push('/livreur/mon-vehicule'),
              ),
              const SizedBox(height: 10),
              _CarteMenu(
                icone: Icons.badge_outlined,
                titre: 'Mes documents',
                sousTitre: 'État de ton dossier',
                onTap: () => context.push('/livreur/mes-documents'),
              ),
              const SizedBox(height: 10),
              _CarteMenu(
                icone: Icons.map_outlined,
                titre: 'Zone de couverture',
                sousTitre: zones,
                onTap: () => context.push('/livreur/zone-couverture'),
              ),
            ] else ...[
              _CarteMenu(
                icone: Icons.location_on_outlined,
                titre: 'Mes adresses enregistrées',
                sousTitre: 'Domicile, travail...',
                onTap: () => context.push('/client/mes-adresses'),
              ),
              const SizedBox(height: 10),
              _CarteMenu(
                icone: Icons.account_balance_wallet_outlined,
                titre: 'Moyens de paiement',
                sousTitre: 'Mobile Money',
                onTap: () => context.push('/client/moyens-paiement'),
              ),
              const SizedBox(height: 10),
              _CarteMenu(
                icone: Icons.people_outline_rounded,
                titre: 'Destinataires favoris',
                sousTitre: 'Accès rapide à tes contacts habituels',
                onTap: () => context.push('/client/destinataires-favoris'),
              ),
            ],

            const SizedBox(height: 28),
            Text('Compte', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            _CarteMenu(
              icone: Icons.edit_outlined,
              titre: 'Modifier mon profil',
              sousTitre: profil?.email,
              onTap: () => context.push('/profil/modifier'),
            ),
            const SizedBox(height: 10),
            _CarteMenu(
              icone: Icons.settings_outlined,
              titre: 'Paramètres',
              sousTitre: 'Notifications, langue, sécurité',
              onTap: () => context.push('/parametres'),
            ),
            const SizedBox(height: 10),
            _CarteMenu(
              icone: Icons.help_outline_rounded,
              titre: 'Aide et support',
              onTap: () => context.push('/profil/aide'),
            ),
            const SizedBox(height: 10),
            _CarteMenu(
              icone: Icons.logout_rounded,
              titre: 'Se déconnecter',
              couleur: AppColors.danger,
              onTap: () => _deconnecter(context, ref),
            ),
          ],
        ),
      ),
    );
  }
}

class _CarteMenu extends StatelessWidget {
  final IconData icone;
  final String titre;
  final String? sousTitre;
  final Color couleur;

  /// Couleur de l'icône seule (par défaut : celle du texte).
  final Color? couleurIcone;
  final VoidCallback onTap;

  const _CarteMenu({
    required this.icone,
    required this.titre,
    required this.onTap,
    this.sousTitre,
    this.couleur = AppColors.textPrimary,
    this.couleurIcone,
  });

  @override
  Widget build(BuildContext context) {
    final teinte = couleurIcone ?? couleur;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: teinte.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icone, color: teinte, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titre,
                      style: TextStyle(
                          fontWeight: FontWeight.w600, color: couleur)),
                  if (sousTitre != null && sousTitre!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(sousTitre!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall),
                  ],
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                color: AppColors.textSecondary),
          ],
        ),
      ),
    );
  }
}
