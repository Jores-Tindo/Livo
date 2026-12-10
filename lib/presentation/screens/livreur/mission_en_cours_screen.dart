import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/providers.dart';
import '../../../domain/entities/mission.dart';

String _fcfa(int valeur) {
  final s = valeur.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
    b.write(s[i]);
  }
  return '$b F';
}

/// Mission acceptée par le livreur. Les étapes suivent le statut Firestore :
/// acceptee -> colis_recupere -> livree. Pendant la course, la position du
/// livreur est publiée (au plus toutes les 10 s) pour le suivi du client.
///
/// LIMITE SPARK : le code de remise est vérifié par l'app (démo), pas par
/// un serveur. Il faudra une Cloud Function avant le lancement public.
class MissionEnCoursScreen extends ConsumerStatefulWidget {
  final String missionId;
  const MissionEnCoursScreen({super.key, required this.missionId});

  @override
  ConsumerState<MissionEnCoursScreen> createState() =>
      _MissionEnCoursScreenState();
}

class _MissionEnCoursScreenState extends ConsumerState<MissionEnCoursScreen> {
  StreamSubscription<Position>? _gps;
  DateTime? _dernierEnvoi;
  String? _statut;
  bool _action = false;
  bool _gpsIndisponible = false;

  @override
  void initState() {
    super.initState();
    _demarrerGps();
  }

  @override
  void dispose() {
    _gps?.cancel();
    super.dispose();
  }

  Future<void> _demarrerGps() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (mounted) setState(() => _gpsIndisponible = true);
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) setState(() => _gpsIndisponible = true);
        return;
      }
      _gps = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 20,
        ),
      ).listen(_envoyerPosition, onError: (_) {});
    } catch (_) {
      if (mounted) setState(() => _gpsIndisponible = true);
    }
  }

  Future<void> _envoyerPosition(Position pos) async {
    if (_statut != 'acceptee' && _statut != 'colis_recupere') return;
    final maintenant = DateTime.now();
    if (_dernierEnvoi != null &&
        maintenant.difference(_dernierEnvoi!) < const Duration(seconds: 10)) {
      return;
    }
    _dernierEnvoi = maintenant;
    try {
      await ref
          .read(missionRepositoryProvider)
          .publierPosition(widget.missionId, pos.latitude, pos.longitude);
    } catch (_) {
      // Réseau coupé : on réessaiera à la prochaine position.
    }
  }

  Future<void> _changerStatut(String statut) async {
    if (_action) return;
    setState(() => _action = true);
    try {
      await ref
          .read(missionRepositoryProvider)
          .changerStatut(widget.missionId, statut);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Mise à jour impossible. Vérifie ta connexion.')));
      }
    } finally {
      if (mounted) setState(() => _action = false);
    }
  }

  Future<void> _confirmerRemise() async {
    // L'écran de confirmation passe lui-même la mission à « livrée »
    // (code vérifié par les règles). L'écran se met à jour tout seul.
    final valide = await context.push<bool>('/livreur/confirmation-livraison',
        extra: widget.missionId);
    if (valide == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Livraison confirmée !'),
          backgroundColor: AppColors.success));
    }
  }

  Future<void> _ouvrir(Uri uri) async {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Impossible d\'ouvrir ce lien.')));
    }
  }

  void _itineraire(double lat, double lng) => _ouvrir(Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng'));

  void _appeler(String telephone) =>
      _ouvrir(Uri(scheme: 'tel', path: telephone));

  void _retourAccueil() => context.go('/livreur/accueil');

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(missionProvider(widget.missionId));

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Mission en cours'),
        backgroundColor: AppColors.background,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => _Centre(
            texte: 'Impossible de charger la mission.',
            bouton: 'Retour à l\'accueil',
            onTap: _retourAccueil,
          ),
          data: (m) {
            if (m == null) {
              return _Centre(
                texte: 'Mission introuvable.',
                bouton: 'Retour à l\'accueil',
                onTap: _retourAccueil,
              );
            }
            _statut = m.statut;
            if (!m.estActive && _gps != null) {
              _gps?.cancel();
              _gps = null;
            }
            return _contenu(context, m);
          },
        ),
      ),
    );
  }

  Widget _contenu(BuildContext context, Mission m) {
    final estLivre = m.statut == 'livree';
    final estAnnule = !m.estActive && !estLivre;
    final couleur = estLivre
        ? AppColors.success
        : estAnnule
            ? AppColors.danger
            : AppColors.primary;

    final titre = switch (m.statut) {
      'acceptee' => 'En route vers la collecte',
      'colis_recupere' => 'En route vers la livraison',
      'livree' => 'Livraison terminée',
      'annulee' => 'Mission annulée par le client',
      _ => 'Mission terminée',
    };

    final libelleBouton = switch (m.statut) {
      'acceptee' => 'J\'ai récupéré le colis',
      'colis_recupere' => 'Confirmer la livraison',
      _ => 'Retour à l\'accueil',
    };

    VoidCallback actionBouton() {
      switch (m.statut) {
        case 'acceptee':
          return () => _changerStatut('colis_recupere');
        case 'colis_recupere':
          return _confirmerRemise;
        default:
          return _retourAccueil;
      }
    }

    final versCollecte = m.statut == 'acceptee';
    final telephoneDest = m.destinataireAutre ? m.destinataireTelephone : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  // --- Statut ---
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: couleur,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: couleur.withValues(alpha: 0.3),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        Icon(
                          estLivre
                              ? Icons.check_circle_rounded
                              : estAnnule
                                  ? Icons.cancel_rounded
                                  : Icons.navigation_rounded,
                          color: Colors.white,
                          size: 40,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          titre,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.w700),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 4),
                        Text(m.clientNom,
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85))),
                      ],
                    ),
                  ),

                  if (_gpsIndisponible && m.estActive) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.location_off_rounded,
                              color: AppColors.accent),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                                'Active la localisation : le client ne peut pas suivre ta course.'),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 20),

                  // --- Étapes ---
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        _EtapeTimeline(
                          icone: Icons.flag_circle_outlined,
                          titre: 'Collecte',
                          sousTitre: m.departAdresse,
                          faite: m.statut == 'colis_recupere' || estLivre,
                          encours: m.statut == 'acceptee',
                        ),
                        _EtapeTimeline(
                          icone: Icons.inventory_2_outlined,
                          titre: 'Colis récupéré, en route',
                          sousTitre:
                              m.description.isEmpty ? 'Colis' : m.description,
                          faite: estLivre,
                          encours: m.statut == 'colis_recupere',
                        ),
                        _EtapeTimeline(
                          icone: Icons.location_on_outlined,
                          titre: 'Livraison',
                          sousTitre: [
                            m.arriveeAdresse,
                            if (m.repere != null) 'Repère : ${m.repere}',
                            if (m.destinataireAutre &&
                                m.destinataireNom != null)
                              'Pour : ${m.destinataireNom}',
                          ].join('\n'),
                          faite: estLivre,
                          encours: false,
                          dernier: true,
                        ),
                      ],
                    ),
                  ),

                  // --- Raccourcis ---
                  if (m.estActive) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => versCollecte
                                ? _itineraire(m.departLat, m.departLng)
                                : _itineraire(m.arriveeLat, m.arriveeLng),
                            style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 48)),
                            icon: const Icon(Icons.directions_rounded),
                            label: const Text('Itinéraire'),
                          ),
                        ),
                        if (telephoneDest != null &&
                            telephoneDest.isNotEmpty) ...[
                          const SizedBox(width: 12),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _appeler(telephoneDest),
                              style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 48)),
                              icon: const Icon(Icons.call_rounded),
                              label: const Text('Destinataire'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],

                  const SizedBox(height: 20),

                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.payments_outlined,
                            color: AppColors.primary, size: 20),
                        const SizedBox(width: 10),
                        const Expanded(child: Text('Montant de la course')),
                        Text(_fcfa(m.montant),
                            style: Theme.of(context).textTheme.titleMedium),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton(
              onPressed: _action ? null : actionBouton(),
              style: ElevatedButton.styleFrom(backgroundColor: couleur),
              child: _action
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                          strokeWidth: 2.5, color: Colors.white))
                  : Text(libelleBouton),
            ),
          ),
        ],
      ),
    );
  }
}

class _Centre extends StatelessWidget {
  final String texte;
  final String bouton;
  final VoidCallback onTap;
  const _Centre(
      {required this.texte, required this.bouton, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.info_outline_rounded,
                size: 48, color: AppColors.textSecondary),
            const SizedBox(height: 12),
            Text(texte, textAlign: TextAlign.center),
            const SizedBox(height: 20),
            ElevatedButton(onPressed: onTap, child: Text(bouton)),
          ],
        ),
      ),
    );
  }
}

class _EtapeTimeline extends StatelessWidget {
  final IconData icone;
  final String titre;
  final String sousTitre;
  final bool faite;
  final bool encours;
  final bool dernier;

  const _EtapeTimeline({
    required this.icone,
    required this.titre,
    required this.sousTitre,
    required this.faite,
    required this.encours,
    this.dernier = false,
  });

  @override
  Widget build(BuildContext context) {
    final couleur = faite
        ? AppColors.success
        : encours
            ? AppColors.primary
            : AppColors.textSecondary;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: (faite || encours)
                      ? couleur.withValues(alpha: 0.12)
                      : AppColors.background,
                  shape: BoxShape.circle,
                  border: Border.all(color: couleur, width: encours ? 2 : 1),
                ),
                child: Icon(faite ? Icons.check_rounded : icone,
                    color: couleur, size: 18),
              ),
              if (!dernier)
                Expanded(child: Container(width: 2, color: AppColors.border)),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: dernier ? 0 : 24, top: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titre,
                    style: TextStyle(
                      fontWeight: encours ? FontWeight.w700 : FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(sousTitre, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
