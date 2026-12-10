import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/services/itineraire_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatage.dart';
import '../../../core/utils/lien_localisation.dart';
import '../../../data/providers.dart';
import '../../../data/repositories/compte_repository.dart';
import '../../../domain/entities/brouillon_mission.dart';
import '../../../domain/entities/tarifs.dart';

enum _EtapeMission { position, details }

enum _TypeDestinataire { moiMeme, autrePersonne }

/// Création de mission en deux étapes :
/// 1. départ/arrivée sur carte OpenStreetMap (pin fixe), avec raccourcis
///    vers les adresses enregistrées, lien Google Maps collé ou saisie ;
/// 2. détails : colis, destinataire (raccourcis vers les favoris), repère,
///    qui paie, et prix calculé avec les tarifs de l'admin et la distance
///    réelle par la route (refus au-delà de la distance maximale).
///
/// La mission est créée dans Firestore quand le client choisit son livreur.
/// Photo du lieu et SMS de suivi : plan Blaze (Storage / Cloud Functions).
class NouvelleMissionScreen extends ConsumerStatefulWidget {
  const NouvelleMissionScreen({super.key});

  @override
  ConsumerState<NouvelleMissionScreen> createState() =>
      _NouvelleMissionScreenState();
}

class _NouvelleMissionScreenState extends ConsumerState<NouvelleMissionScreen> {
  static const _invite = 'Déplace la carte pour choisir un point';

  final _picker = ImagePicker();
  final _geocoding = Geocoding();
  final _carteController = MapController();
  Timer? _delaiGeocodage;

  _EtapeMission _etape = _EtapeMission.position;
  bool _choixDepart = true;

  // Position par défaut : Parakou (zone de lancement).
  static const _positionParDefaut = LatLng(9.3372, 2.6303);

  LatLng _positionCarte = _positionParDefaut;
  String _adresseAffichee = _invite;
  bool _chargementAdresse = false;
  bool _localisationEnCours = false;
  bool _rechercheLienEnCours = false;
  int _longueurSaisiePrecedente = 0;

  LatLng? _positionDepart;
  String? _adresseDepart;
  LatLng? _positionArrivee;
  String? _adresseArrivee;

  final _adresseSaisieController = TextEditingController();
  final _pointRepereController = TextEditingController();
  final _descriptionColisController = TextEditingController();
  final _nomDestinataireController = TextEditingController();
  final _telephoneDestinataireController = TextEditingController();

  _TypeDestinataire _typeDestinataire = _TypeDestinataire.moiMeme;
  XFile? _photoLieu;
  bool _payeParDestinataire = false;
  double? _distanceRouteKm;
  bool _calculDistance = false;
  bool _ajouterAuxFavoris = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _proposerLienCopie());
  }

  /// Si un lien de localisation est déjà copié, on propose de l'utiliser.
  Future<void> _proposerLienCopie() async {
    try {
      final d = await Clipboard.getData(Clipboard.kTextPlain);
      final texte = d?.text?.trim() ?? '';
      if (!mounted ||
          texte.isEmpty ||
          !LienLocalisation.ressembleAUnLien(texte)) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              const Text('Un lien de localisation est copié. L\'utiliser ?'),
          duration: const Duration(seconds: 8),
          action: SnackBarAction(
            label: 'Utiliser',
            onPressed: () {
              _adresseSaisieController.text = texte;
              _chercherDepuisTexte(texte);
            },
          ),
        ),
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    _delaiGeocodage?.cancel();
    _carteController.dispose();
    _adresseSaisieController.dispose();
    _pointRepereController.dispose();
    _descriptionColisController.dispose();
    _nomDestinataireController.dispose();
    _telephoneDestinataireController.dispose();
    super.dispose();
  }

  void _surMouvementCarte(MapCamera camera, bool parGeste) {
    _positionCarte = camera.center;
    if (!parGeste) return;
    _delaiGeocodage?.cancel();
    _delaiGeocodage = Timer(const Duration(milliseconds: 600), () {
      if (mounted) _actualiserAdresse(_positionCarte);
    });
  }

  Future<void> _utiliserPositionActuelle() async {
    setState(() => _localisationEnCours = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _afficherErreur('Active la localisation (GPS) de ton téléphone');
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _afficherErreur('Autorise la localisation pour utiliser ta position');
        return;
      }

      Position position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 15),
          ),
        );
      } on TimeoutException {
        final derniere = await Geolocator.getLastKnownPosition();
        if (derniere == null) {
          _afficherErreur(
              'Signal GPS introuvable. Sors à l\'extérieur ou réessaie.');
          return;
        }
        position = derniere;
      }

      final nouvelle = LatLng(position.latitude, position.longitude);
      _positionCarte = nouvelle;
      _carteController.move(nouvelle, 16);
      await _actualiserAdresse(nouvelle);
    } on PermissionDefinitionsNotFoundException {
      _afficherErreur(
          'Permissions de localisation absentes du AndroidManifest.xml');
    } catch (e) {
      debugPrint('Erreur géolocalisation : $e');
      _afficherErreur('Impossible de récupérer ta position');
    } finally {
      if (mounted) setState(() => _localisationEnCours = false);
    }
  }

  /// Raccourci vers une adresse enregistrée : on remplit la saisie et on
  /// essaie de placer la carte dessus.
  Future<void> _utiliserAdresseEnregistree(AdresseEnregistree a) async {
    _adresseSaisieController.text = a.details;
    _longueurSaisiePrecedente = a.details.length;
    setState(() => _chargementAdresse = true);
    try {
      final lieux = await _geocoding.locationFromAddress('${a.details}, Bénin');
      if (!mounted) return;
      if (lieux.isNotEmpty) {
        final p = LatLng(lieux.first.latitude, lieux.first.longitude);
        _positionCarte = p;
        _carteController.move(p, 17);
        _afficherSucces('« ${a.libelle} » placé sur la carte');
      } else {
        _afficherInfo(
            'Adresse « ${a.libelle} » utilisée. Ajuste le pin si besoin.');
      }
    } catch (_) {
      if (mounted) {
        _afficherInfo(
            'Adresse « ${a.libelle} » utilisée. Ajuste le pin si besoin.');
      }
    } finally {
      if (mounted) setState(() => _chargementAdresse = false);
    }
  }

  Future<void> _collerDepuisPressePapiers() async {
    final donnees = await Clipboard.getData(Clipboard.kTextPlain);
    final texte = donnees?.text?.trim() ?? '';
    if (texte.isEmpty) {
      _afficherErreur('Le presse-papiers est vide');
      return;
    }
    _adresseSaisieController.text = texte;
    _longueurSaisiePrecedente = texte.length;
    if (LienLocalisation.ressembleAUnLien(texte)) {
      await _chercherDepuisTexte(texte);
    }
  }

  Future<void> _chercherDepuisTexte(String texte) async {
    if (_rechercheLienEnCours) return;
    setState(() => _rechercheLienEnCours = true);
    try {
      final resultat =
          await LienLocalisation.resoudre(texte, reference: _positionCarte);
      var position = resultat.position;

      // Pas de coordonnées mais un nom de lieu : on le cherche.
      if (position == null && resultat.nomLieu != null) {
        try {
          final lieux = await _geocoding
              .locationFromAddress('${resultat.nomLieu}, Bénin');
          if (lieux.isNotEmpty) {
            position = LatLng(lieux.first.latitude, lieux.first.longitude);
          }
        } catch (_) {}
      }
      if (!mounted) return;

      if (position == null) {
        _afficherErreur(
            'Lien non reconnu. Vérifie ta connexion, ou écris le lieu toi-même.');
        return;
      }

      _adresseSaisieController.clear();
      _longueurSaisiePrecedente = 0;
      _positionCarte = position;
      _carteController.move(position, 17);

      // Remplit la case avec le nom du lieu s'il est connu,
      // sinon avec l'adresse trouvée par la carte.
      if (resultat.nomLieu != null) {
        setState(() => _adresseAffichee = resultat.nomLieu!);
      } else {
        await _actualiserAdresse(position);
      }
      _afficherSucces('Position retrouvée sur la carte');
    } finally {
      if (mounted) setState(() => _rechercheLienEnCours = false);
    }
  }

  Future<void> _actualiserAdresse(LatLng position) async {
    if (!mounted) return;
    setState(() => _chargementAdresse = true);
    try {
      final places = await _geocoding.placemarkFromCoordinates(
          position.latitude, position.longitude);
      var adresse = 'Position sélectionnée';
      if (places.isNotEmpty) {
        final p = places.first;
        final texte = [p.street, p.subLocality, p.locality]
            .where((e) => e != null && e.isNotEmpty)
            .join(', ');
        if (texte.isNotEmpty) adresse = texte;
      }
      if (mounted) setState(() => _adresseAffichee = adresse);
    } catch (_) {
      if (mounted) setState(() => _adresseAffichee = 'Position sélectionnée');
    } finally {
      if (mounted) setState(() => _chargementAdresse = false);
    }
  }

  void _confirmerPosition() {
    final saisie = _adresseSaisieController.text.trim();
    if (saisie.isNotEmpty && LienLocalisation.ressembleAUnLien(saisie)) {
      _chercherDepuisTexte(saisie);
      return;
    }
    final adresse = saisie.isNotEmpty ? saisie : _adresseAffichee;
    if (adresse == _invite) {
      _afficherErreur('Déplace la carte ou saisis une adresse pour continuer');
      return;
    }
    _adresseSaisieController.clear();

    if (_choixDepart) {
      _positionDepart = _positionCarte;
      _adresseDepart = adresse;
      setState(() {
        _choixDepart = false;
        _adresseAffichee = _invite;
      });
    } else {
      _positionArrivee = _positionCarte;
      _adresseArrivee = adresse;
      setState(() {
        _etape = _EtapeMission.details;
        _distanceRouteKm = null;
      });
      _calculerDistance();
    }
  }

  /// Distance réelle par la route, pour un prix juste.
  Future<void> _calculerDistance() async {
    final a = _positionDepart;
    final b = _positionArrivee;
    if (a == null || b == null) return;
    setState(() => _calculDistance = true);
    final trajet = await ItineraireService.calculer(a, b);
    if (!mounted) return;
    setState(() {
      _distanceRouteKm = trajet?.distanceKm;
      _calculDistance = false;
    });
  }

  Future<void> _choisirPhotoLieu() async {
    final image =
        await _picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (image != null) setState(() => _photoLieu = image);
  }

  void _afficherErreur(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.danger),
    );
  }

  void _afficherSucces(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.success),
    );
  }

  void _afficherInfo(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _choisirFavori(DestinataireFavori f) {
    setState(() {
      _nomDestinataireController.text = f.nom;
      _telephoneDestinataireController.text = f.telephone;
      _ajouterAuxFavoris = false;
    });
  }

  void _envoyerMission() {
    final autre = _typeDestinataire == _TypeDestinataire.autrePersonne;
    final nom = _nomDestinataireController.text.trim();
    final tel = _telephoneDestinataireController.text.trim();

    if (autre) {
      if (nom.isEmpty || tel.isEmpty) {
        _afficherErreur('Renseigne le nom et le téléphone du destinataire');
        return;
      }
      if (!RegExp(r'^01\d{8}$').hasMatch(tel)) {
        _afficherErreur(
            'Le téléphone du destinataire doit avoir 10 chiffres et commencer par 01');
        return;
      }
    }
    if (_descriptionColisController.text.trim().isEmpty) {
      _afficherErreur('Décris brièvement ce que tu envoies');
      return;
    }

    final brouillon = _construireBrouillon();
    if (brouillon == null) {
      _afficherErreur('Reprends les points de départ et d\'arrivée');
      return;
    }
    if (_calculDistance) {
      _afficherInfo('Calcul du trajet en cours, patiente un instant');
      return;
    }
    if (brouillon.tropLoin) {
      _afficherErreur(
          'Course de ${brouillon.distanceKm} km : Livo livre jusqu\'à '
          '${brouillon.tarifs.distanceMaxKm.toStringAsFixed(0)} km pour l\'instant.');
      return;
    }

    // Enregistre le nouveau destinataire dans les favoris (sans bloquer).
    final uid = ref.read(uidConnecteProvider);
    if (autre && _ajouterAuxFavoris && uid != null) {
      ref
          .read(compteRepositoryProvider)
          .ajouterDestinataire(uid, nom, tel)
          .catchError((_) {});
    }

    context.push('/client/liste-livreurs', extra: brouillon);
  }

  BrouillonMission? _construireBrouillon() {
    final depart = _positionDepart;
    final arrivee = _positionArrivee;
    if (depart == null || arrivee == null) return null;
    final autre = _typeDestinataire == _TypeDestinataire.autrePersonne;
    return BrouillonMission(
      departAdresse: _adresseDepart ?? '',
      departPosition: depart,
      arriveeAdresse: _adresseArrivee ?? '',
      arriveePosition: arrivee,
      repere: _pointRepereController.text,
      description: _descriptionColisController.text,
      destinataireAutre: autre,
      nomDestinataire: autre ? _nomDestinataireController.text : '',
      telephoneDestinataire: autre ? _telephoneDestinataireController.text : '',
      payeParDestinataire: autre && _payeParDestinataire,
      tarifs: ref
          .read(tarifsProvider)
          .maybeWhen(data: (t) => t, orElse: () => Tarifs.defaut),
      distanceRouteKm: _distanceRouteKm,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: _etape == _EtapeMission.position
          ? _construireEtapePosition()
          : _construireEtapeDetails(),
    );
  }

  // --- Étape 1 : positions sur la carte ---
  Widget _construireEtapePosition() {
    final adresses = ref
        .watch(adressesProvider)
        .maybeWhen(data: (l) => l, orElse: () => const <AdresseEnregistree>[]);
    final decalage = adresses.isEmpty ? 0.0 : 52.0;

    return Stack(
      children: [
        FlutterMap(
          mapController: _carteController,
          options: MapOptions(
            initialCenter: _positionParDefaut,
            initialZoom: 15,
            onPositionChanged: _surMouvementCarte,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.livo.livo',
            ),
          ],
        ),
        Positioned(
          left: 8,
          bottom: 330 + decalage,
          child: const DecoratedBox(
            decoration: BoxDecoration(color: Color(0xCCFFFFFF)),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              child: Text('© OpenStreetMap', style: TextStyle(fontSize: 10)),
            ),
          ),
        ),
        const IgnorePointer(
          child: Center(
            child: Padding(
              padding: EdgeInsets.only(bottom: 40),
              child:
                  Icon(Icons.location_on, size: 44, color: AppColors.primary),
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: _BoutonRond(
              icone: Icons.arrow_back_rounded,
              onTap: () {
                if (!_choixDepart) {
                  setState(() {
                    _choixDepart = true;
                    _adresseAffichee = _adresseDepart ?? _invite;
                  });
                  if (_positionDepart != null) {
                    _carteController.move(_positionDepart!, 16);
                    _positionCarte = _positionDepart!;
                  }
                } else {
                  Navigator.of(context).maybePop();
                }
              },
            ),
          ),
        ),
        Positioned(
          right: 16,
          bottom: 340 + decalage,
          child: _BoutonRond(
            icone: _localisationEnCours
                ? Icons.hourglass_top_rounded
                : Icons.my_location_rounded,
            onTap: _localisationEnCours ? () {} : _utiliserPositionActuelle,
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        _choixDepart ? Icons.trip_origin : Icons.flag_rounded,
                        color: AppColors.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _choixDepart ? 'Point de départ' : 'Point d\'arrivée',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ],
                  ),
                  if (adresses.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 40,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: adresses.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (context, i) {
                          final a = adresses[i];
                          return ActionChip(
                            avatar: const Icon(Icons.bookmark_rounded,
                                size: 16, color: AppColors.primary),
                            label: Text(a.libelle),
                            onPressed: () => _utiliserAdresseEnregistree(a),
                          );
                        },
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.place_outlined,
                            color: AppColors.textSecondary, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _chargementAdresse
                              ? const Text('Localisation en cours...',
                                  style:
                                      TextStyle(color: AppColors.textSecondary))
                              : Text(_adresseAffichee,
                                  maxLines: 2, overflow: TextOverflow.ellipsis),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: ValueKey(_choixDepart),
                    controller: _adresseSaisieController,
                    textInputAction: TextInputAction.done,
                    onChanged: (valeur) {
                      final saut = valeur.length - _longueurSaisiePrecedente;
                      _longueurSaisiePrecedente = valeur.length;
                      if (saut > 8 &&
                          LienLocalisation.ressembleAUnLien(valeur)) {
                        _chercherDepuisTexte(valeur);
                      }
                    },
                    onSubmitted: (valeur) {
                      if (LienLocalisation.ressembleAUnLien(valeur)) {
                        _chercherDepuisTexte(valeur);
                      }
                    },
                    decoration: InputDecoration(
                      hintText:
                          'Colle un lien Google Maps / coordonnées, ou écris l\'adresse',
                      prefixIcon: const Icon(Icons.edit_location_alt_outlined,
                          color: AppColors.textSecondary, size: 20),
                      suffixIcon: _rechercheLienEnCours
                          ? const Padding(
                              padding: EdgeInsets.all(14),
                              child: SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2)),
                            )
                          : IconButton(
                              tooltip: 'Coller',
                              icon: const Icon(Icons.content_paste_rounded,
                                  size: 20),
                              onPressed: _collerDepuisPressePapiers,
                            ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 54,
                    child: ElevatedButton(
                      onPressed: _chargementAdresse ? null : _confirmerPosition,
                      child: Text(_choixDepart
                          ? 'Confirmer le départ'
                          : 'Confirmer l\'arrivée'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  // --- Étape 2 : détails ---
  Widget _construireEtapeDetails() {
    ref.watch(tarifsProvider); // recalcule le prix si l'admin change les tarifs
    final favoris = ref
        .watch(destinatairesFavorisProvider)
        .maybeWhen(data: (l) => l, orElse: () => const <DestinataireFavori>[]);
    final telSaisi = _telephoneDestinataireController.text.trim();
    final dejaFavori = favoris.any((f) => f.telephone == telSaisi);
    final brouillon = _construireBrouillon();

    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(
              children: [
                _BoutonRond(
                  icone: Icons.arrow_back_rounded,
                  onTap: () => setState(() => _etape = _EtapeMission.position),
                ),
                const SizedBox(width: 12),
                Text('Détails de la mission',
                    style: Theme.of(context).textTheme.titleLarge),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        _LigneTrajet(
                            icone: Icons.trip_origin,
                            couleur: AppColors.primary,
                            texte: _adresseDepart ?? ''),
                        const Padding(
                          padding:
                              EdgeInsets.symmetric(vertical: 4, horizontal: 9),
                          child: SizedBox(
                            height: 16,
                            child: VerticalDivider(
                                color: AppColors.border, thickness: 1.5),
                          ),
                        ),
                        _LigneTrajet(
                            icone: Icons.flag_rounded,
                            couleur: AppColors.danger,
                            texte: _adresseArrivee ?? ''),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text('Point de repère (optionnel)',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text('Utile si l\'adresse est difficile à trouver',
                      style: Theme.of(context).textTheme.bodyMedium),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _pointRepereController,
                    inputFormatters: [LengthLimitingTextInputFormatter(200)],
                    decoration: const InputDecoration(
                      hintText: 'Ex. Près du grand manguier, maison bleue',
                      prefixIcon: Icon(Icons.push_pin_outlined,
                          color: AppColors.textSecondary, size: 20),
                    ),
                  ),
                  const SizedBox(height: 12),
                  GestureDetector(
                    onTap: _choisirPhotoLieu,
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          if (_photoLieu != null)
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.file(File(_photoLieu!.path),
                                  width: 36, height: 36, fit: BoxFit.cover),
                            )
                          else
                            const Icon(Icons.add_a_photo_outlined,
                                color: AppColors.textSecondary, size: 22),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _photoLieu != null
                                  ? 'Photo ajoutée (envoi au livreur bientôt)'
                                  : 'Photo du lieu (bientôt disponible)',
                              style: const TextStyle(
                                  color: AppColors.textSecondary),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text('Description du colis',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _descriptionColisController,
                    maxLines: 2,
                    inputFormatters: [LengthLimitingTextInputFormatter(300)],
                    decoration: const InputDecoration(
                      hintText: 'Ex. Un carton de vêtements, environ 3 kg',
                      prefixIcon: Icon(Icons.inventory_2_outlined,
                          color: AppColors.textSecondary, size: 20),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text('Qui reçoit le colis ?',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _ChoixDestinataire(
                          label: 'Moi-même',
                          icone: Icons.person_outline_rounded,
                          selectionne:
                              _typeDestinataire == _TypeDestinataire.moiMeme,
                          onTap: () => setState(() =>
                              _typeDestinataire = _TypeDestinataire.moiMeme),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _ChoixDestinataire(
                          label: 'Une autre personne',
                          icone: Icons.people_outline_rounded,
                          selectionne: _typeDestinataire ==
                              _TypeDestinataire.autrePersonne,
                          onTap: () => setState(() => _typeDestinataire =
                              _TypeDestinataire.autrePersonne),
                        ),
                      ),
                    ],
                  ),
                  if (_typeDestinataire == _TypeDestinataire.autrePersonne) ...[
                    if (favoris.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text('Mes favoris',
                          style: Theme.of(context).textTheme.bodyMedium),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final f in favoris)
                            ActionChip(
                              avatar: const Icon(Icons.star_rounded,
                                  size: 16, color: AppColors.accent),
                              label: Text(f.nom),
                              onPressed: () => _choisirFavori(f),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _nomDestinataireController,
                      textCapitalization: TextCapitalization.words,
                      inputFormatters: [LengthLimitingTextInputFormatter(60)],
                      decoration: const InputDecoration(
                        labelText: 'Nom du destinataire',
                        prefixIcon: Icon(Icons.badge_outlined,
                            color: AppColors.textSecondary, size: 20),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _telephoneDestinataireController,
                      keyboardType: TextInputType.phone,
                      onChanged: (_) => setState(() {}),
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(10)
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Téléphone du destinataire',
                        hintText: '01 97 00 00 00',
                        prefixIcon: Icon(Icons.phone_outlined,
                            color: AppColors.textSecondary, size: 20),
                      ),
                    ),
                    if (!dejaFavori && telSaisi.isNotEmpty)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _ajouterAuxFavoris,
                        activeColor: AppColors.primary,
                        controlAffinity: ListTileControlAffinity.leading,
                        onChanged: (v) =>
                            setState(() => _ajouterAuxFavoris = v ?? false),
                        title:
                            const Text('Ajouter à mes destinataires favoris'),
                      ),
                    const SizedBox(height: 24),
                    Text('Qui paie la livraison ?',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 4),
                    Text('Le paiement se fait une fois le colis livré',
                        style: Theme.of(context).textTheme.bodyMedium),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _ChoixDestinataire(
                            label: 'Moi',
                            icone: Icons.account_balance_wallet_outlined,
                            selectionne: !_payeParDestinataire,
                            onTap: () =>
                                setState(() => _payeParDestinataire = false),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _ChoixDestinataire(
                            label: 'Le destinataire',
                            icone: Icons.payments_outlined,
                            selectionne: _payeParDestinataire,
                            onTap: () =>
                                setState(() => _payeParDestinataire = true),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.info.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.info_outline_rounded,
                              color: AppColors.info, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${_payeParDestinataire ? 'Le destinataire paie le livreur à la réception.' : 'Tu paies dans l\'app une fois le colis livré.'} '
                              'C\'est le destinataire qui note le livreur, depuis son lien de suivi. '
                              'Après acceptation, tu pourras le prévenir par WhatsApp ou SMS.',
                              style: const TextStyle(
                                  color: AppColors.textSecondary, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 28),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppColors.primaryDark, AppColors.primary],
                      ),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.payments_outlined,
                            color: Colors.white, size: 22),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  _typeDestinataire ==
                                              _TypeDestinataire.autrePersonne &&
                                          _payeParDestinataire
                                      ? 'Tarif estimé, payé par le destinataire'
                                      : 'Tarif estimé',
                                  style: TextStyle(
                                      color:
                                          Colors.white.withValues(alpha: 0.85),
                                      fontSize: 13)),
                              Text(
                                _calculDistance
                                    ? 'Calcul du trajet...'
                                    : brouillon == null
                                        ? '-'
                                        : brouillon.tropLoin
                                            ? 'Trop loin : ${brouillon.distanceKm} km (max ${brouillon.tarifs.distanceMaxKm.toStringAsFixed(0)} km)'
                                            : '${brouillon.distanceParRoute ? '' : '≈ '}${fcfa(brouillon.montant)} · ${brouillon.distanceKm} km',
                                style: TextStyle(
                                    color: brouillon?.tropLoin == true
                                        ? const Color(0xFFFFD6D2)
                                        : Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    height: 54,
                    child: ElevatedButton(
                      onPressed: _envoyerMission,
                      child: const Text('Voir les livreurs disponibles'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BoutonRond extends StatelessWidget {
  final IconData icone;
  final VoidCallback onTap;
  const _BoutonRond({required this.icone, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: AppColors.surface,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 8,
                offset: const Offset(0, 2))
          ],
        ),
        child: Icon(icone, color: AppColors.textPrimary),
      ),
    );
  }
}

class _LigneTrajet extends StatelessWidget {
  final IconData icone;
  final Color couleur;
  final String texte;
  const _LigneTrajet(
      {required this.icone, required this.couleur, required this.texte});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icone, color: couleur, size: 18),
        const SizedBox(width: 10),
        Expanded(
            child: Text(texte, maxLines: 1, overflow: TextOverflow.ellipsis)),
      ],
    );
  }
}

class _ChoixDestinataire extends StatelessWidget {
  final String label;
  final IconData icone;
  final bool selectionne;
  final VoidCallback onTap;
  const _ChoixDestinataire(
      {required this.label,
      required this.icone,
      required this.selectionne,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: selectionne
              ? AppColors.primary.withValues(alpha: 0.1)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: selectionne ? AppColors.primary : AppColors.border),
        ),
        child: Column(
          children: [
            Icon(icone,
                color:
                    selectionne ? AppColors.primary : AppColors.textSecondary,
                size: 22),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                color: selectionne ? AppColors.primary : AppColors.textPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
