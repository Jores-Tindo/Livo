import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/providers.dart';

/// Quartiers de Parakou proposés par défaut. Le livreur peut en ajouter.
const _zonesParDefaut = [
  'Tout Parakou',
  'Banikanni',
  'Zongo',
  'Albarika',
  'Titirou',
  'Ladjifarani',
  'Kpébié',
  'Tourou',
  'Guéma',
  'Madina',
  'Okédama',
];

/// Zones où le livreur accepte des missions (profilsLivreurs/{uid}.zones).
class ZoneCouvertureScreen extends ConsumerStatefulWidget {
  const ZoneCouvertureScreen({super.key});

  @override
  ConsumerState<ZoneCouvertureScreen> createState() =>
      _ZoneCouvertureScreenState();
}

class _ZoneCouvertureScreenState extends ConsumerState<ZoneCouvertureScreen> {
  static const _max = 10;
  final _zonesAffichees = <String>[..._zonesParDefaut];
  final _selection = <String>{};
  final _ajoutController = TextEditingController();
  bool _initialise = false;
  bool _enregistrement = false;

  @override
  void dispose() {
    _ajoutController.dispose();
    super.dispose();
  }

  void _basculer(String zone) {
    setState(() {
      if (_selection.contains(zone)) {
        _selection.remove(zone);
      } else if (_selection.length < _max) {
        _selection.add(zone);
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('10 zones maximum.')));
      }
    });
  }

  void _ajouter() {
    final zone = _ajoutController.text.trim();
    if (zone.length < 2) return;
    if (zone.length > 60) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Nom trop long.')));
      return;
    }
    setState(() {
      if (!_zonesAffichees.contains(zone)) _zonesAffichees.add(zone);
      if (_selection.length < _max) _selection.add(zone);
      _ajoutController.clear();
    });
    FocusScope.of(context).unfocus();
  }

  Future<void> _enregistrer() async {
    final uid = ref.read(uidConnecteProvider);
    if (uid == null) return;
    if (_selection.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Choisis au moins une zone.')));
      return;
    }
    setState(() => _enregistrement = true);
    try {
      await ref
          .read(livreurRepositoryProvider)
          .enregistrerZones(uid, _selection.toList());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Zone de couverture mise à jour'),
          backgroundColor: AppColors.success));
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _enregistrement = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Enregistrement impossible. Vérifie ta connexion.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(ficheLivreurProvider);
    final fiche = async.maybeWhen(data: (f) => f, orElse: () => null);
    if (!_initialise && fiche != null) {
      for (final z in fiche.zones) {
        if (!_zonesAffichees.contains(z)) _zonesAffichees.add(z);
        _selection.add(z);
      }
      _initialise = true;
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Zone de couverture'),
        backgroundColor: AppColors.background,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
      ),
      body: SafeArea(
        child: async.isLoading && fiche == null
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                      children: [
                        Text(
                          'Choisis les quartiers où tu veux recevoir des missions (10 maximum)',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _ajoutController,
                                textCapitalization: TextCapitalization.words,
                                onSubmitted: (_) => _ajouter(),
                                decoration: const InputDecoration(
                                  hintText: 'Ajouter un quartier',
                                  prefixIcon:
                                      Icon(Icons.add_location_alt_outlined),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            ElevatedButton(
                              onPressed: _ajouter,
                              style: ElevatedButton.styleFrom(
                                  minimumSize: const Size(0, 52)),
                              child: const Text('Ajouter'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        for (final zone in _zonesAffichees)
                          _LigneZone(
                            zone: zone,
                            selectionnee: _selection.contains(zone),
                            onTap: () => _basculer(zone),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: ElevatedButton(
                        onPressed: _enregistrement ? null : _enregistrer,
                        child: _enregistrement
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white))
                            : Text(
                                'Enregistrer (${_selection.length} zone${_selection.length > 1 ? 's' : ''})'),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _LigneZone extends StatelessWidget {
  final String zone;
  final bool selectionnee;
  final VoidCallback onTap;
  const _LigneZone(
      {required this.zone, required this.selectionnee, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: selectionnee
                ? AppColors.primary.withValues(alpha: 0.08)
                : AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: selectionnee ? AppColors.primary : AppColors.border),
          ),
          child: Row(
            children: [
              Icon(Icons.location_on_rounded,
                  color: selectionnee
                      ? AppColors.primary
                      : AppColors.textSecondary,
                  size: 20),
              const SizedBox(width: 12),
              Expanded(
                  child: Text(zone,
                      style: const TextStyle(fontWeight: FontWeight.w500))),
              Icon(
                selectionnee
                    ? Icons.check_circle_rounded
                    : Icons.circle_outlined,
                color: selectionnee ? AppColors.primary : AppColors.border,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
