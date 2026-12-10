import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/providers.dart';
import '../../../domain/entities/fiche_livreur.dart';

/// Véhicule du livreur, lu et enregistré dans profilsLivreurs/{uid}.vehicule.
class MonVehiculeScreen extends ConsumerStatefulWidget {
  const MonVehiculeScreen({super.key});

  @override
  ConsumerState<MonVehiculeScreen> createState() => _MonVehiculeScreenState();
}

class _MonVehiculeScreenState extends ConsumerState<MonVehiculeScreen> {
  String _type = 'moto';
  final _immatriculationController = TextEditingController();
  bool _initialise = false;
  bool _enregistrement = false;

  bool get _avecPlaque => _type == 'moto' || _type == 'voiture';

  @override
  void dispose() {
    _immatriculationController.dispose();
    super.dispose();
  }

  Future<void> _enregistrer() async {
    final uid = ref.read(uidConnecteProvider);
    if (uid == null) return;
    if (_avecPlaque && _immatriculationController.text.trim().length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Indique une immatriculation valide.')));
      return;
    }
    setState(() => _enregistrement = true);
    try {
      await ref.read(livreurRepositoryProvider).enregistrerVehicule(
            uid,
            type: _type,
            immatriculation:
                _avecPlaque ? _immatriculationController.text : null,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Informations véhicule mises à jour'),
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
      _type = fiche.typeVehicule;
      _immatriculationController.text = fiche.immatriculation ?? '';
      _initialise = true;
    }

    Widget chip(String type, String label, IconData icone) => _ChipVehicule(
          label: label,
          icone: icone,
          selectionne: _type == type,
          onTap: () => setState(() => _type = type),
        );

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Mon véhicule'),
        backgroundColor: AppColors.background,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
      ),
      body: SafeArea(
        child: async.isLoading && fiche == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                children: [
                  Text('Type de véhicule',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      chip('moto', 'Moto', Icons.two_wheeler_rounded),
                      chip('velo', 'Vélo', Icons.pedal_bike_rounded),
                      chip('voiture', 'Voiture',
                          Icons.directions_car_filled_rounded),
                      chip('a_pied', 'À pied', Icons.directions_walk_rounded),
                    ],
                  ),
                  if (_avecPlaque) ...[
                    const SizedBox(height: 28),
                    Text('Immatriculation',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _immatriculationController,
                      textCapitalization: TextCapitalization.characters,
                      maxLength: 15,
                      decoration: const InputDecoration(
                        hintText: 'Ex. AB 1234 RB',
                        counterText: '',
                        prefixIcon: Icon(Icons.confirmation_number_outlined,
                            color: AppColors.textSecondary, size: 20),
                      ),
                    ),
                  ],
                  const SizedBox(height: 28),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.info.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline_rounded,
                            color: AppColors.info, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Un changement de véhicule peut nécessiter une nouvelle vérification de ton dossier.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),
                  SizedBox(
                    height: 54,
                    child: ElevatedButton(
                      onPressed: _enregistrement ? null : _enregistrer,
                      child: _enregistrement
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : const Text('Enregistrer'),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _ChipVehicule extends StatelessWidget {
  final String label;
  final IconData icone;
  final bool selectionne;
  final VoidCallback onTap;

  const _ChipVehicule(
      {required this.label,
      required this.icone,
      required this.selectionne,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: selectionne ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: selectionne ? AppColors.primary : AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icone,
                size: 18,
                color: selectionne ? Colors.white : AppColors.textSecondary),
            const SizedBox(width: 8),
            Text(label,
                style: TextStyle(
                    color: selectionne ? Colors.white : AppColors.textPrimary,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

// Garde l'import utilisé si FicheLivreur sert ailleurs dans ce fichier.
// ignore: unused_element
typedef _F = FicheLivreur;
