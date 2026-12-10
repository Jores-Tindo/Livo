import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatage.dart';
import '../../../core/widgets/etat_vide.dart';
import '../../../data/providers.dart';
import '../../../data/repositories/compte_repository.dart';

/// Contacts favoris pour « envoyer à une autre personne »
/// (utilisateurs/{uid}/destinatairesFavoris).
class DestinatairesFavorisScreen extends ConsumerWidget {
  const DestinatairesFavorisScreen({super.key});

  void _erreur(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Opération impossible. Vérifie ta connexion.')));
  }

  Future<void> _ouvrirFeuille(BuildContext context, WidgetRef ref,
      [DestinataireFavori? existant]) async {
    final uid = ref.read(uidConnecteProvider);
    if (uid == null) return;
    final r = await showModalBottomSheet<(String, String)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _FeuilleDestinataire(existant: existant),
    );
    if (r == null) return;
    final repo = ref.read(compteRepositoryProvider);
    try {
      if (existant == null) {
        await repo.ajouterDestinataire(uid, r.$1, r.$2);
      } else {
        await repo.modifierDestinataire(uid, existant.id, r.$1, r.$2);
      }
    } catch (_) {
      if (context.mounted) _erreur(context);
    }
  }

  Future<void> _supprimer(
      BuildContext context, WidgetRef ref, DestinataireFavori d) async {
    final uid = ref.read(uidConnecteProvider);
    if (uid == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer ce destinataire ?'),
        content: Text(d.nom),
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
      await ref.read(compteRepositoryProvider).supprimerDestinataire(uid, d.id);
    } catch (_) {
      if (context.mounted) _erreur(context);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(destinatairesFavorisProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Destinataires favoris'),
        backgroundColor: AppColors.background,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
      ),
      body: SafeArea(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const Center(
              child: Text('Chargement impossible. Vérifie ta connexion.')),
          data: (liste) => liste.isEmpty
              ? const EtatVide(
                  icone: Icons.people_outline_rounded,
                  titre: 'Aucun destinataire enregistré',
                  message:
                      'Ajoute les personnes à qui tu envoies souvent des colis.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 100),
                  itemCount: liste.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final d = liste[i];
                    return InkWell(
                      onTap: () => _ouvrirFeuille(context, ref, d),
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
                                  color: AppColors.info.withValues(alpha: 0.1),
                                  shape: BoxShape.circle),
                              child: const Icon(Icons.person_rounded,
                                  color: AppColors.info, size: 22),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(d.nom,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600)),
                                  Text(telephoneLisible(d.telephone),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () => _supprimer(context, ref, d),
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

class _FeuilleDestinataire extends StatefulWidget {
  final DestinataireFavori? existant;
  const _FeuilleDestinataire({this.existant});

  @override
  State<_FeuilleDestinataire> createState() => _FeuilleDestinataireState();
}

class _FeuilleDestinataireState extends State<_FeuilleDestinataire> {
  late final _nom = TextEditingController(text: widget.existant?.nom ?? '');
  late final _tel =
      TextEditingController(text: widget.existant?.telephone ?? '');
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _nom.dispose();
    _tel.dispose();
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
                widget.existant == null
                    ? 'Nouveau destinataire'
                    : 'Modifier le destinataire',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 20),
            TextFormField(
              controller: _nom,
              maxLength: 60,
              textCapitalization: TextCapitalization.words,
              decoration:
                  const InputDecoration(labelText: 'Nom', counterText: ''),
              validator: (v) =>
                  (v == null || v.trim().length < 2) ? 'Nom trop court' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _tel,
              keyboardType: TextInputType.phone,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(10),
              ],
              decoration: const InputDecoration(
                  labelText: 'Téléphone', hintText: '01 97 00 00 00'),
              validator: (v) => RegExp(r'^01\d{8}$').hasMatch(v ?? '')
                  ? null
                  : '10 chiffres commençant par 01',
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 50,
              child: ElevatedButton(
                onPressed: () {
                  if (!_formKey.currentState!.validate()) return;
                  Navigator.of(context).pop((_nom.text.trim(), _tel.text));
                },
                child:
                    Text(widget.existant == null ? 'Ajouter' : 'Enregistrer'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
