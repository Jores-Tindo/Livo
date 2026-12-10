import 'dart:convert';
import 'dart:io';
import 'package:latlong2/latlong.dart';
import 'package:flutter/foundation.dart';

/// Trajet routier calculé par OpenRouteService.
class Itineraire {
  final List<LatLng> points;
  final double distanceKm;
  final Duration duree;

  const Itineraire({
    required this.points,
    required this.distanceKm,
    required this.duree,
  });
}

/// Calcul d'itinéraire par les routes (OpenRouteService, offre gratuite).
///
/// La clé n'est pas écrite dans le code : elle est passée au lancement avec
/// `--dart-define-from-file=env.json` (fichier ignoré par Git).
/// Sans clé, ou en cas d'erreur, la méthode renvoie null et la carte
/// affiche simplement une ligne droite.
class ItineraireService {
  static const _cle = String.fromEnvironment('ORS_KEY');

  static bool get disponible => _cle.isNotEmpty;

  static Future<Itineraire?> calculer(LatLng depart, LatLng arrivee) async {
    if (!disponible) return null;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final uri = Uri.https(
        'api.heigit.org',
        '/openrouteservice/v2/directions/driving-car',
        {
          'start': '${depart.longitude},${depart.latitude}',
          'end': '${arrivee.longitude},${arrivee.latitude}',
        },
      );
      final requete = await client.getUrl(uri);
      requete.headers.set(HttpHeaders.authorizationHeader, _cle);
      requete.headers.set(
          HttpHeaders.acceptHeader, 'application/geo+json, application/json');
      final reponse =
          await requete.close().timeout(const Duration(seconds: 10));
      if (reponse.statusCode != 200) {
        final erreur = await reponse.transform(utf8.decoder).join();
        debugPrint('ORS erreur ${reponse.statusCode} : $erreur');
        return null;
      }
      final corps = await reponse.transform(utf8.decoder).join();
      final json = jsonDecode(corps) as Map<String, dynamic>;
      final trajet = (json['features'] as List).first as Map<String, dynamic>;
      final coordonnees =
          (trajet['geometry'] as Map<String, dynamic>)['coordinates'] as List;
      final resume = ((trajet['properties'] as Map<String, dynamic>)['summary']
              as Map<String, dynamic>?) ??
          const {};

      return Itineraire(
        // OpenRouteService renvoie [longitude, latitude].
        points: coordonnees
            .map((c) =>
                LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
            .toList(),
        distanceKm: ((resume['distance'] as num?) ?? 0) / 1000,
        duree: Duration(seconds: ((resume['duration'] as num?) ?? 0).round()),
      );
    } catch (e) {
      debugPrint('ORS exception : $e');
      return null;
    } finally {
      client.close();
    }
  }
}
