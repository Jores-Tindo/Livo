import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/statut_mission.dart';
import '../../../core/widgets/carte_mission.dart';
import '../../../data/providers.dart';
import '../../../domain/entities/mission.dart';

enum _Filtre { toutes, enCours, terminees, annulees }

/// Onglet « Mes missions » du client, en temps réel (Firestore).
class MesMissionsScreen extends ConsumerStatefulWidget {
  const MesMissionsScreen({super.key});

  @override
  ConsumerState<MesMissionsScreen> createState() => _MesMissionsScreenState();
}

class _MesMissionsScreenState extends ConsumerState<MesMissionsScreen> {
  _Filtre _filtre = _Filtre.toutes;

  List<Mission> _filtrer(List<Mission> l) => switch (_filtre) {
        _Filtre.toutes => l,
        _Filtre.enCours => l.where((m) => missionEnCours(m.statut)).toList(),
        _Filtre.terminees => l.where((m) => m.statut == 'livree').toList(),
        _Filtre.annulees =>
          l.where((m) => missionNonAboutie(m.statut)).toList(),
      };

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(mesMissionsClientProvider);

    Widget chip(String label, _Filtre f) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: _ChipFiltre(
            label: label,
            selectionne: _filtre == f,
            onTap: () => setState(() => _filtre = f),
          ),
        );

    return Container(
      color: AppColors.background,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
              child: Row(
                children: [
                  Text('Mes missions',
                      style: Theme.of(context).textTheme.headlineMedium),
                ],
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: [
                  chip('Toutes', _Filtre.toutes),
                  chip('En cours', _Filtre.enCours),
                  chip('Terminées', _Filtre.terminees),
                  chip('Annulées', _Filtre.annulees),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: async.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, __) => const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text(
                      'Chargement impossible. Vérifie ta connexion internet.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                data: (toutes) {
                  final missions = _filtrer(toutes);
                  if (missions.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.inbox_outlined,
                                size: 48, color: AppColors.textSecondary),
                            const SizedBox(height: 16),
                            Text('Aucune mission ici',
                                style: Theme.of(context).textTheme.bodyLarge),
                          ],
                        ),
                      ),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                    itemCount: missions.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, i) => CarteMission(
                      mission: missions[i],
                      onTap: () => ouvrirMission(context, missions[i]),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChipFiltre extends StatelessWidget {
  final String label;
  final bool selectionne;
  final VoidCallback onTap;
  const _ChipFiltre(
      {required this.label, required this.selectionne, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: BoxDecoration(
          color: selectionne ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: selectionne ? AppColors.primary : AppColors.border),
        ),
        child: Text(label,
            style: TextStyle(
                color: selectionne ? Colors.white : AppColors.textPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 13)),
      ),
    );
  }
}
