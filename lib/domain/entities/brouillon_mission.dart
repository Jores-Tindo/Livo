import 'package:latlong2/latlong.dart';
import 'tarifs.dart';

/// Mission en cours de création : construite par NouvelleMissionScreen,
/// puis envoyée au livreur choisi dans ListeLivreursScreen.
class BrouillonMission {
  final String departAdresse;
  final LatLng departPosition;
  final String arriveeAdresse;
  final LatLng arriveePosition;
  final String? repere;
  final String description;
  final bool destinataireAutre;
  final String nomDestinataire;
  final String telephoneDestinataire;

  /// true : le destinataire paie le livreur à la réception.
  /// Possible seulement si le destinataire est une autre personne.
  final bool payeParDestinataire;

  /// Tarifs en vigueur (réglés dans l'admin).
  final Tarifs tarifs;

  /// Distance réelle par la route (OpenRouteService), si connue.
  final double? distanceRouteKm;

  const BrouillonMission({
    required this.departAdresse,
    required this.departPosition,
    required this.arriveeAdresse,
    required this.arriveePosition,
    required this.description,
    this.repere,
    this.destinataireAutre = false,
    this.nomDestinataire = '',
    this.telephoneDestinataire = '',
    this.payeParDestinataire = false,
    this.tarifs = Tarifs.defaut,
    this.distanceRouteKm,
  });

  /// Valeur enregistrée dans Firestore : 'expediteur' ou 'destinataire'.
  String get payeur =>
      destinataireAutre && payeParDestinataire ? 'destinataire' : 'expediteur';

  bool get distanceParRoute => (distanceRouteKm ?? 0) > 0;

  /// Distance par la route si connue, sinon vol d'oiseau majoré de 30 %.
  double get distanceKm {
    final km = distanceParRoute
        ? distanceRouteKm!
        : const Distance()
                .as(LengthUnit.Meter, departPosition, arriveePosition) /
            1000 *
            1.3;
    return double.parse(km.toStringAsFixed(1));
  }

  /// LIMITE SPARK : calculé par l'app. Les règles vérifient le minimum et la
  /// distance maximale ; le calcul exact passera côté serveur avec Blaze.
  int get montant => tarifs.montantPour(distanceKm);

  /// Au-delà de la distance maximale réglée dans l'admin.
  bool get tropLoin => distanceKm > tarifs.distanceMaxKm;
}
