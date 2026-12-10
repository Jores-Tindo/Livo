import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../domain/entities/mission.dart';
import '../services/itineraire_service.dart';
import '../theme/app_colors.dart';

/// Fonds de carte disponibles (gratuits, sans clé).
enum FondCarte { plan, satellite, hybride, humanitaire }

extension on FondCarte {
  String get libelle => switch (this) {
        FondCarte.plan => 'Plan',
        FondCarte.satellite => 'Satellite',
        FondCarte.hybride => 'Hybride',
        FondCarte.humanitaire => 'Détaillé',
      };

  String get description => switch (this) {
        FondCarte.plan => 'Carte classique',
        FondCarte.satellite => 'Vue du ciel',
        FondCarte.hybride => 'Vue du ciel avec routes et noms',
        FondCarte.humanitaire => 'Plus de détails locaux (quartiers, pistes)',
      };

  IconData get icone => switch (this) {
        FondCarte.plan => Icons.map_outlined,
        FondCarte.satellite => Icons.satellite_alt_outlined,
        FondCarte.hybride => Icons.layers_outlined,
        FondCarte.humanitaire => Icons.terrain_outlined,
      };

  String get attribution => switch (this) {
        FondCarte.plan => '© OpenStreetMap',
        FondCarte.humanitaire => '© OpenStreetMap · HOT',
        FondCarte.satellite ||
        FondCarte.hybride =>
          '© Esri, Maxar, Earthstar Geographics',
      };
}

const _esri = 'https://server.arcgisonline.com/ArcGIS/rest/services';

/// Couches de tuiles pour un fond donné (le satellite ESRI attend {y}/{x}).
List<Widget> _couches(FondCarte fond) => switch (fond) {
      FondCarte.plan => [
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.livo.livo',
            maxNativeZoom: 19,
          ),
        ],
      FondCarte.humanitaire => [
          TileLayer(
            urlTemplate:
                'https://{s}.tile.openstreetmap.fr/hot/{z}/{x}/{y}.png',
            subdomains: const ['a', 'b', 'c'],
            userAgentPackageName: 'com.livo.livo',
            maxNativeZoom: 19,
          ),
        ],
      FondCarte.satellite => [
          TileLayer(
            urlTemplate: '$_esri/World_Imagery/MapServer/tile/{z}/{y}/{x}',
            userAgentPackageName: 'com.livo.livo',
            maxNativeZoom: 18,
          ),
        ],
      FondCarte.hybride => [
          TileLayer(
            urlTemplate: '$_esri/World_Imagery/MapServer/tile/{z}/{y}/{x}',
            userAgentPackageName: 'com.livo.livo',
            maxNativeZoom: 18,
          ),
          TileLayer(
            urlTemplate:
                '$_esri/Reference/World_Transportation/MapServer/tile/{z}/{y}/{x}',
            userAgentPackageName: 'com.livo.livo',
            maxNativeZoom: 18,
          ),
          TileLayer(
            urlTemplate:
                '$_esri/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}',
            userAgentPackageName: 'com.livo.livo',
            maxNativeZoom: 18,
          ),
        ],
    };

/// Carte de suivi d'une mission :
/// - choix du fond : plan, satellite, hybride, détaillé (mémorisé) ;
/// - vrai trajet par les routes et durée estimée (OpenRouteService) ;
/// - marqueur du livreur qui glisse d'une position à l'autre ;
/// - caméra qui suit le livreur (désactivée dès que l'utilisateur
///   déplace la carte, réactivée avec le bouton de suivi).
class CarteSuivi extends StatefulWidget {
  final Mission mission;
  const CarteSuivi({super.key, required this.mission});

  @override
  State<CarteSuivi> createState() => _CarteSuiviState();
}

class _CarteSuiviState extends State<CarteSuivi>
    with SingleTickerProviderStateMixin {
  static const _distance = Distance();

  final _carte = MapController();
  bool _prete = false;
  bool _suivre = true;
  FondCarte _fond = FondCarte.plan;
  static const _cleFond = 'fondCarte';

  // Animation du marqueur entre deux positions GPS.
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  )..addListener(_surTic);
  LatLng? _de;
  LatLng? _vers;
  LatLng? _affichee;

  // Itinéraire routier (recalculé seulement si nécessaire).
  Itineraire? _itineraire;
  LatLng? _origineCalcul;
  LatLng? _cibleCalcul;
  DateTime? _dernierCalcul;
  bool _calculEnCours = false;

  Mission get _m => widget.mission;
  LatLng get _depart => LatLng(_m.departLat, _m.departLng);
  LatLng get _arrivee => LatLng(_m.arriveeLat, _m.arriveeLng);
  LatLng? get _positionGps => (_m.positionLat == null || _m.positionLng == null)
      ? null
      : LatLng(_m.positionLat!, _m.positionLng!);

  /// Prochaine étape du livreur : la collecte, puis la livraison.
  LatLng get _cible => _m.statut == 'colis_recupere' ? _arrivee : _depart;

  /// Le livreur n'est affiché que pendant la course.
  bool get _livreurVisible => _m.estActive && _affichee != null;

  @override
  void initState() {
    super.initState();
    _affichee = _positionGps;
    _majItineraire();
    _chargerFond();
  }

  Future<void> _chargerFond() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final nom = prefs.getString(_cleFond);
      final fond = FondCarte.values.where((f) => f.name == nom);
      if (fond.isNotEmpty && mounted) setState(() => _fond = fond.first);
    } catch (_) {}
  }

  Future<void> _choisirFond() async {
    final choix = await showModalBottomSheet<FondCarte>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Type de carte', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 12),
              for (final f in FondCarte.values)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: (f == _fond
                              ? AppColors.primary
                              : AppColors.textSecondary)
                          .withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(f.icone,
                        color: f == _fond
                            ? AppColors.primary
                            : AppColors.textSecondary),
                  ),
                  title: Text(f.libelle,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(f.description),
                  trailing: f == _fond
                      ? const Icon(Icons.check_circle_rounded,
                          color: AppColors.primary)
                      : null,
                  onTap: () => Navigator.pop(ctx, f),
                ),
            ],
          ),
        ),
      ),
    );
    if (choix == null || !mounted) return;
    setState(() => _fond = choix);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cleFond, choix.name);
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant CarteSuivi ancien) {
    super.didUpdateWidget(ancien);
    final nouvelle = _positionGps;
    if (nouvelle != null) {
      if (_affichee == null) {
        _affichee = nouvelle;
        if (_suivre) _deplacer(nouvelle);
      } else if (nouvelle != _vers && nouvelle != _affichee) {
        _de = _affichee;
        _vers = nouvelle;
        _animation.forward(from: 0);
      }
    }
    _majItineraire();
  }

  @override
  void dispose() {
    _animation.dispose();
    _carte.dispose();
    super.dispose();
  }

  void _surTic() {
    final de = _de;
    final vers = _vers;
    if (de == null || vers == null) return;
    final t = Curves.easeInOut.transform(_animation.value);
    setState(() {
      _affichee = LatLng(
        de.latitude + (vers.latitude - de.latitude) * t,
        de.longitude + (vers.longitude - de.longitude) * t,
      );
    });
    if (_suivre && _m.estActive) _deplacer(_affichee!);
  }

  void _deplacer(LatLng point, [double? zoom]) {
    if (!_prete) return;
    try {
      _carte.move(point, zoom ?? _carte.camera.zoom);
    } catch (_) {}
  }

  /// Cadre la carte sur le livreur et sa prochaine étape.
  void _cadrer() {
    if (!_prete) return;
    final points = <LatLng>[
      if (_livreurVisible) _affichee!,
      if (_m.estActive) _cible else ...[_depart, _arrivee],
    ];
    try {
      if (points.length == 1) {
        _carte.move(points.first, 16);
      } else {
        _carte.fitCamera(CameraFit.coordinates(
          coordinates: points,
          padding: const EdgeInsets.fromLTRB(60, 110, 60, 90),
          maxZoom: 17,
        ));
      }
    } catch (_) {}
  }

  Future<void> _majItineraire() async {
    final livreur = _m.estActive ? _positionGps : null;
    final origine = livreur ?? _depart;
    final cible = livreur != null ? _cible : _arrivee;

    final cibleChangee = _cibleCalcul != cible;
    final aBouge = _origineCalcul != null &&
        _distance(_origineCalcul!, origine) > 200; // mètres
    if (!cibleChangee && !aBouge && _origineCalcul != null) return;
    if (_calculEnCours) return;
    // Pas plus d'un calcul toutes les 20 s pour la même cible (quota gratuit).
    if (!cibleChangee &&
        _dernierCalcul != null &&
        DateTime.now().difference(_dernierCalcul!) <
            const Duration(seconds: 20)) {
      return;
    }

    _calculEnCours = true;
    _dernierCalcul = DateTime.now();
    final resultat = await ItineraireService.calculer(origine, cible);
    _calculEnCours = false;
    if (!mounted) return;
    setState(() {
      _itineraire = resultat;
      _origineCalcul = origine;
      _cibleCalcul = cible;
    });
  }

  String _duree(Duration d) {
    if (d.inMinutes < 1) return 'moins d\'une minute';
    if (d.inMinutes < 60) return '${d.inMinutes} min';
    final m = d.inMinutes % 60;
    return '${d.inHours} h${m == 0 ? '' : ' ${m.toString().padLeft(2, '0')}'}';
  }

  String _km(double km) => '${km.toStringAsFixed(1).replaceAll('.', ',')} km';

  @override
  Widget build(BuildContext context) {
    final livreurVisible = _livreurVisible;
    final origine = livreurVisible ? _affichee! : _depart;
    final cible = livreurVisible ? _cible : _arrivee;
    final trace = _itineraire?.points ?? [origine, cible];

    return Stack(
      children: [
        FlutterMap(
          mapController: _carte,
          options: MapOptions(
            initialCenter: _affichee ?? _depart,
            initialZoom: 15,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
            onMapReady: () {
              _prete = true;
              _cadrer();
            },
            onPositionChanged: (camera, parGeste) {
              if (parGeste && _suivre) setState(() => _suivre = false);
            },
          ),
          children: [
            ..._couches(_fond),
            PolylineLayer(
              polylines: [
                Polyline(
                  points: trace,
                  strokeWidth: 5,
                  color: AppColors.primary,
                  borderStrokeWidth: 2,
                  borderColor: Colors.white,
                ),
              ],
            ),
            MarkerLayer(
              markers: [
                Marker(
                  point: _depart,
                  width: 34,
                  height: 34,
                  child: const _Pastille(
                      couleur: AppColors.accent,
                      icone: Icons.inventory_2_rounded),
                ),
                Marker(
                  point: _arrivee,
                  width: 34,
                  height: 34,
                  child: const _Pastille(
                      couleur: AppColors.danger,
                      icone: Icons.location_on_rounded),
                ),
                if (livreurVisible)
                  Marker(
                    point: _affichee!,
                    width: 48,
                    height: 48,
                    child: const _Pastille(
                        couleur: AppColors.primary,
                        icone: Icons.two_wheeler_rounded,
                        grand: true),
                  ),
              ],
            ),
          ],
        ),

        // Attribution obligatoire des fonds de carte.
        Positioned(
          right: 6,
          bottom: 4,
          child: DecoratedBox(
            decoration: const BoxDecoration(color: Color(0xCCFFFFFF)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              child:
                  Text(_fond.attribution, style: const TextStyle(fontSize: 9)),
            ),
          ),
        ),

        // Durée et distance estimées.
        if (_itineraire != null)
          Positioned(
            left: 12,
            bottom: 22,
            child: _PastilleTrajet(
              texte: livreurVisible
                  ? '${_m.statut == 'colis_recupere' ? 'Livraison' : 'Collecte'} dans ${_duree(_itineraire!.duree)} · ${_km(_itineraire!.distanceKm)}'
                  : 'Trajet : ${_duree(_itineraire!.duree)} · ${_km(_itineraire!.distanceKm)}',
            ),
          ),

        // Choix du type de carte.
        Positioned(
          right: 12,
          bottom: 82,
          child: Material(
            color: AppColors.surface,
            shape: const CircleBorder(),
            elevation: 3,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _choisirFond,
              child: const Padding(
                padding: EdgeInsets.all(12),
                child: Icon(Icons.layers_rounded,
                    color: AppColors.textPrimary, size: 22),
              ),
            ),
          ),
        ),

        // Bouton de suivi du livreur.
        Positioned(
          right: 12,
          bottom: 22,
          child: Material(
            color: _suivre ? AppColors.primary : AppColors.surface,
            shape: const CircleBorder(),
            elevation: 3,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () {
                setState(() => _suivre = true);
                if (livreurVisible) {
                  _deplacer(_affichee!, 16);
                } else {
                  _cadrer();
                }
              },
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Icon(
                  _suivre
                      ? Icons.navigation_rounded
                      : Icons.my_location_rounded,
                  color: _suivre ? Colors.white : AppColors.textPrimary,
                  size: 22,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PastilleTrajet extends StatelessWidget {
  final String texte;
  const _PastilleTrajet({required this.texte});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.15), blurRadius: 8),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.schedule_rounded,
              size: 16, color: AppColors.primary),
          const SizedBox(width: 6),
          Text(texte,
              style:
                  const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _Pastille extends StatelessWidget {
  final Color couleur;
  final IconData icone;
  final bool grand;
  const _Pastille(
      {required this.couleur, required this.icone, this.grand = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: couleur,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 8),
        ],
      ),
      child: Icon(icone, color: Colors.white, size: grand ? 22 : 16),
    );
  }
}
