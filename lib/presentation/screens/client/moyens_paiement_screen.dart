import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatage.dart';
import '../../../core/widgets/etat_vide.dart';
import '../../../data/providers.dart';
import '../../../data/repositories/compte_repository.dart';

/// Comptes Mobile Money du client (utilisateurs/{uid}/moyensPaiement).
/// Seulement l'opérateur et le numéro : jamais de PIN, d'OTP ni de carte.
class MoyensPaiementScreen extends ConsumerWidget {
  const MoyensPaiementScreen({super.key});

  void _erreur(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Opération impossible. Vérifie ta connexion.')));
  }

  Future<void> _ajouter(BuildContext context, WidgetRef ref,
      List<MoyenPaiementMm> actuels) async {
    final uid = ref.read(uidConnecteProvider);
    if (uid == null) return;
    final r = await showModalBottomSheet<(String, String)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _FeuilleAjoutMoyen(),
    );
    if (r == null) return;
    try {
      await ref
          .read(compteRepositoryProvider)
          .ajouterMoyen(uid, r.$1, r.$2, parDefaut: actuels.isEmpty);
    } catch (_) {
      if (context.mounted) _erreur(context);
    }
  }

  Future<void> _definir(BuildContext context, WidgetRef ref, MoyenPaiementMm m,
      List<MoyenPaiementMm> tous) async {
    final uid = ref.read(uidConnecteProvider);
    if (uid == null) return;
    try {
      await ref
          .read(compteRepositoryProvider)
          .definirParDefaut(uid, m.id, tous.map((e) => e.id).toList());
    } catch (_) {
      if (context.mounted) _erreur(context);
    }
  }

  Future<void> _supprimer(BuildContext context, WidgetRef ref,
      MoyenPaiementMm m, List<MoyenPaiementMm> tous) async {
    final uid = ref.read(uidConnecteProvider);
    if (uid == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer ce moyen de paiement ?'),
        content: Text('${m.operateur} • ${telephoneLisible(m.numero)}'),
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
    final repo = ref.read(compteRepositoryProvider);
    try {
      await repo.supprimerMoyen(uid, m.id);
      final restants = tous.where((e) => e.id != m.id).toList();
      if (m.parDefaut && restants.isNotEmpty) {
        await repo.definirParDefaut(
            uid, restants.first.id, restants.map((e) => e.id).toList());
      }
    } catch (_) {
      if (context.mounted) _erreur(context);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(moyensPaiementProvider);
    final actuels = async.maybeWhen(
        data: (l) => l, orElse: () => const <MoyenPaiementMm>[]);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Moyens de paiement'),
        backgroundColor: AppColors.background,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
      ),
      body: SafeArea(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const Center(
              child: Text('Chargement impossible. Vérifie ta connexion.')),
          data: (moyens) => moyens.isEmpty
              ? const EtatVide(
                  icone: Icons.account_balance_wallet_outlined,
                  titre: 'Aucun moyen de paiement',
                  message:
                      'Ajoute un compte Mobile Money pour payer tes livraisons.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 100),
                  itemCount: moyens.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final m = moyens[i];
                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                            color: m.parDefaut
                                ? AppColors.primary
                                : AppColors.border,
                            width: m.parDefaut ? 1.5 : 1),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                                color: AppColors.accent.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(12)),
                            child: const Icon(
                                Icons.account_balance_wallet_rounded,
                                color: AppColors.accent,
                                size: 20),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(m.operateur,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600)),
                                Text(telephoneLisible(m.numero),
                                    style:
                                        Theme.of(context).textTheme.bodySmall),
                              ],
                            ),
                          ),
                          if (m.parDefaut)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                  color:
                                      AppColors.primary.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8)),
                              child: const Text('Par défaut',
                                  style: TextStyle(
                                      color: AppColors.primary,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700)),
                            )
                          else
                            TextButton(
                              onPressed: () =>
                                  _definir(context, ref, m, moyens),
                              style: TextButton.styleFrom(
                                  minimumSize: const Size(0, 36)),
                              child: const Text('Définir',
                                  style: TextStyle(fontSize: 12)),
                            ),
                          IconButton(
                            onPressed: () =>
                                _supprimer(context, ref, m, moyens),
                            icon: const Icon(Icons.delete_outline_rounded,
                                color: AppColors.danger, size: 20),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _ajouter(context, ref, actuels),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Ajouter'),
      ),
    );
  }
}

class _FeuilleAjoutMoyen extends StatefulWidget {
  const _FeuilleAjoutMoyen();

  @override
  State<_FeuilleAjoutMoyen> createState() => _FeuilleAjoutMoyenState();
}

class _FeuilleAjoutMoyenState extends State<_FeuilleAjoutMoyen> {
  String _operateur = 'MTN Mobile Money';
  final _numero = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _numero.dispose();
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
            Text('Nouveau moyen de paiement',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 20),
            Wrap(
              spacing: 10,
              children: [
                for (final op in ['MTN Mobile Money', 'Moov Money'])
                  ChoiceChip(
                    label: Text(op),
                    selected: _operateur == op,
                    onSelected: (_) => setState(() => _operateur = op),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _numero,
              keyboardType: TextInputType.phone,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(10),
              ],
              decoration: const InputDecoration(
                  labelText: 'Numéro associé', hintText: '01 97 00 00 00'),
              validator: (v) => RegExp(r'^01\d{8}$').hasMatch(v ?? '')
                  ? null
                  : '10 chiffres commençant par 01',
            ),
            const SizedBox(height: 8),
            Text('Livo ne te demandera jamais ton code secret Mobile Money.',
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 20),
            SizedBox(
              height: 50,
              child: ElevatedButton(
                onPressed: () {
                  if (!_formKey.currentState!.validate()) return;
                  Navigator.of(context).pop((_operateur, _numero.text));
                },
                child: const Text('Ajouter'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
