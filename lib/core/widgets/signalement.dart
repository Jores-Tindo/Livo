import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/providers.dart';
import '../theme/app_colors.dart';

/// Feuille « Signaler un problème ». Crée signalements/{id}
/// (statut « ouvert », non modifiable ensuite par l'utilisateur ;
/// l'équipe Livo le traite depuis le back-office).
Future<void> afficherSignalement(BuildContext context,
    {String? missionId}) async {
  final envoye = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _FeuilleSignalement(missionId: missionId),
  );
  if (envoye == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Signalement envoyé. Notre équipe te répond sous 24 h.'),
        backgroundColor: AppColors.success,
      ),
    );
  }
}

class _FeuilleSignalement extends ConsumerStatefulWidget {
  final String? missionId;
  const _FeuilleSignalement({this.missionId});

  @override
  ConsumerState<_FeuilleSignalement> createState() =>
      _FeuilleSignalementState();
}

class _FeuilleSignalementState extends ConsumerState<_FeuilleSignalement> {
  static const _motifs = [
    'Colis abîmé ou manquant',
    'Livreur en retard',
    'Comportement du livreur',
    'Problème de paiement',
    'Autre',
  ];

  String? _motif;
  bool _envoi = false;
  final _details = TextEditingController();

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _envoyer() async {
    final uid = ref.read(uidConnecteProvider);
    if (uid == null || _motif == null) return;
    setState(() => _envoi = true);
    try {
      await ref.read(compteRepositoryProvider).signaler(
            uid: uid,
            missionId: widget.missionId,
            motif: _motif!,
            details: _details.text,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _envoi = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Envoi impossible. Vérifie ta connexion.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          24, 20, 24, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Signaler un problème',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            for (final m in _motifs)
              RadioListTile<String>(
                contentPadding: EdgeInsets.zero,
                value: m,
                groupValue: _motif,
                activeColor: AppColors.primary,
                title: Text(m),
                onChanged: (v) => setState(() => _motif = v),
              ),
            const SizedBox(height: 8),
            TextField(
              controller: _details,
              maxLines: 3,
              maxLength: 300,
              decoration: const InputDecoration(
                  hintText: 'Explique-nous ce qui s\'est passé (facultatif)'),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: (_motif == null || _envoi) ? null : _envoyer,
                child: _envoi
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Text('Envoyer'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
