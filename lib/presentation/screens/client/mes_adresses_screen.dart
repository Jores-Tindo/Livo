import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/etat_vide.dart';
import '../../../data/providers.dart';
import '../../../data/repositories/compte_repository.dart';

/// Adresses enregistrées du client (utilisateurs/{uid}/adresses).
class MesAdressesScreen extends ConsumerWidget {
  const MesAdressesScreen({super.key});

  IconData _icone(String libelle) {
    final l = libelle.toLowerCase();
    if (l.contains('maison') || l.contains('domicile')) {
      return Icons.home_rounded;
    }
    if (l.contains('travail') || l.contains('bureau')) {
      return Icons.work_rounded;
    }
    return Icons.location_on_rounded;
  }

  void _erreur(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Opération impossible. Vérifie ta connexion.')));
  }

  Future<void> _ouvrirFeuille(BuildContext context, WidgetRef ref,
      [AdresseEnregistree? existante]) async {
    final uid = ref.read(uidConnecteProvider);
    if (uid == null) return;
    final resultat = await showModalBottomSheet<(String, String)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _FeuilleAdresse(existante: existante),
    );
    if (resultat == null) return;
    final repo = ref.read(compteRepositoryProvider);
    try {
      if (existante == null) {
        await repo.ajouterAdresse(uid, resultat.$1, resultat.$2);
      } else {
        await repo.modifierAdresse(uid, existante.id, resultat.$1, resultat.$2);
      }
    } catch (_) {
      if (context.mounted) _erreur(context);
    }
  }

  Future<void> _supprimer(
      BuildContext context, WidgetRef ref, AdresseEnregistree a) async {
    final uid = ref.read(uidConnecteProvider);
    if (uid == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer cette adresse ?'),
        content: Text(a.libelle),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Supprimer',
                  style: TextStyle(color: AppColors.danger))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(compteRepositoryProvider).supprimerAdresse(uid, a.id);
    } catch (_) {
      if (context.mounted) _erreur(context);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adressesProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Mes adresses'),
        backgroundColor: AppColors.background,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
      ),
      body: SafeArea(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const Center(
              child: Text('Chargement impossible. Vérifie ta connexion.')),
          data: (adresses) => adresses.isEmpty
              ? const EtatVide(
                  icone: Icons.location_off_outlined,
                  titre: 'Aucune adresse enregistrée',
                  message:
                      'Ajoute ton domicile ou ton travail pour créer une mission plus vite.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 100),
                  itemCount: adresses.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final a = adresses[i];
                    return InkWell(
                      onTap: () => _ouvrirFeuille(context, ref, a),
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
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                  color:
                                      AppColors.primary.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(12)),
                              child: Icon(_icone(a.libelle),
                                  color: AppColors.primary, size: 20),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(a.libelle,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600)),
                                  Text(a.details,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () => _supprimer(context, ref, a),
                              icon: const Icon(Icons.delete_outline_rounded,
                                  color: AppColors.danger, size: 20),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _ouvrirFeuille(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Ajouter'),
      ),
    );
  }
}

class _FeuilleAdresse extends StatefulWidget {
  final AdresseEnregistree? existante;
  const _FeuilleAdresse({this.existante});

  @override
  State<_FeuilleAdresse> createState() => _FeuilleAdresseState();
}

class _FeuilleAdresseState extends State<_FeuilleAdresse> {
  late final _libelle =
      TextEditingController(text: widget.existante?.libelle ?? '');
  late final _details =
      TextEditingController(text: widget.existante?.details ?? '');
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _libelle.dispose();
    _details.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
          24, 24, 24, MediaQuery.of(context).viewInsets.bottom + 24),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
                widget.existante == null
                    ? 'Nouvelle adresse'
                    : 'Modifier l\'adresse',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 20),
            TextFormField(
              controller: _libelle,
              maxLength: 40,
              decoration: const InputDecoration(
                  labelText: 'Nom (ex. Domicile, Travail)', counterText: ''),
              validator: (v) =>
                  (v == null || v.trim().length < 2) ? 'Nom trop court' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _details,
              maxLength: 200,
              decoration: const InputDecoration(
                  labelText: 'Adresse complète (quartier, repère)',
                  counterText: ''),
              validator: (v) => (v == null || v.trim().length < 3)
                  ? 'Adresse trop courte'
                  : null,
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 50,
              child: ElevatedButton(
                onPressed: () {
                  if (!_formKey.currentState!.validate()) return;
                  Navigator.of(context)
                      .pop((_libelle.text.trim(), _details.text.trim()));
                },
                child:
                    Text(widget.existante == null ? 'Ajouter' : 'Enregistrer'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
