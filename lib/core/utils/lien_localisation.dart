import 'dart:io';
import 'dart:math' as math;
import 'package:latlong2/latlong.dart';

/// Résultat de l'analyse d'un lien ou d'un texte de localisation.
class ResultatLien {
  final LatLng? position;
  final String? nomLieu;
  const ResultatLien({this.position, this.nomLieu});
}

typedef ResultatLocalisation = ResultatLien;

/// Comprend ce que l'utilisateur colle :
///  - lien Google Maps long ou court (maps.app.goo.gl, goo.gl, g.co),
///    éventuellement précédé du nom du lieu ;
///  - Plus Code Google : « 8JX6+7R7, Parakou » ou « 6FW38JX6+7R7 » ;
///  - lien OpenStreetMap, lien geo: ;
///  - simples coordonnées « 9.3372, 2.6303 ».
class LienLocalisation {
  LienLocalisation._();

  static final _url = RegExp(r'''https?://[^\s<>"']+''', caseSensitive: false);

  static const _hotesAutorises = {
    'maps.app.goo.gl',
    'goo.gl',
    'g.co',
    'maps.google.com',
    'www.google.com',
    'google.com',
  };

  static final _pointLieu = RegExp(r'!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)');
  static final _parametre = RegExp(
      r'[?&](?:q|query|ll|destination|daddr|center|sll)=(-?\d+(?:\.\d+)?)(?:,|%2C)\s*(-?\d+(?:\.\d+)?)',
      caseSensitive: false);
  static final _arobase = RegExp(r'@(-?\d+\.\d+),(-?\d+\.\d+)');
  static final _osm = RegExp(r'map=\d+/(-?\d+\.\d+)/(-?\d+\.\d+)');
  static final _osmMarqueur =
      RegExp(r'mlat=(-?\d+\.\d+)&mlon=(-?\d+\.\d+)', caseSensitive: false);
  static final _geo =
      RegExp(r'geo:(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)', caseSensitive: false);
  static final _paire =
      RegExp(r'(-?\d{1,2}\.\d{3,})\s*[,;]\s*(-?\d{1,3}\.\d{3,})');

  // Plus Code : 2 à 8 caractères, « + », puis 0 à 7 caractères.
  static final _plusCode = RegExp(
      r'(?<![A-Za-z0-9])([23456789CFGHJMPQRVWX]{2,8}\+[23456789CFGHJMPQRVWX]{0,7})(?![A-Za-z0-9])',
      caseSensitive: false);

  /// Vrai si le texte contient un lien de carte, un Plus Code ou des
  /// coordonnées.
  static bool ressembleAUnLien(String texte) {
    if (_plusCodeValide(texte) != null) return true;
    if (_paire.hasMatch(texte) || _geo.hasMatch(texte)) return true;
    final m = _url.firstMatch(texte);
    if (m == null) return false;
    final l = m.group(0)!.toLowerCase();
    return l.contains('goo.gl') ||
        l.contains('google.') ||
        l.contains('g.co/') ||
        l.contains('maps') ||
        l.contains('openstreetmap') ||
        l.contains('osm.org');
  }

  /// Trouve la position. [reference] sert à compléter un Plus Code court
  /// (on prend la ville la plus proche de ce point).
  static Future<ResultatLien> resoudre(String texte,
      {LatLng? reference}) async {
    final brut = texte.trim();

    // 1. Plus Code
    final code = _plusCodeValide(brut);
    if (code != null) {
      final p = PlusCode.versPosition(code,
          reference: reference ?? const LatLng(9.3372, 2.6303));
      if (p != null) return ResultatLien(position: p);
    }

    final m = _url.firstMatch(brut);
    final autour = m == null ? '' : brut.replaceFirst(m.group(0)!, '').trim();
    final nomTexte = _nettoyerNom(autour);

    // 2. Pas de lien : coordonnées ou geo:
    if (m == null) {
      final p = _coordonnees(brut);
      return ResultatLien(
          position: p, nomLieu: p == null ? _nettoyerNom(brut) : null);
    }

    // 3. Lien : on lit les coordonnées, en suivant les liens courts Google.
    var lien = m.group(0)!;
    for (var i = 0; i < 6; i++) {
      final p = _coordonnees(_decoder(lien));
      if (p != null) {
        return ResultatLien(
            position: p, nomLieu: nomTexte ?? _nomDepuisUrl(lien));
      }
      final uri = Uri.tryParse(lien);
      if (uri == null ||
          uri.scheme != 'https' ||
          !_hotesAutorises.contains(uri.host)) {
        break;
      }
      final suivant = await _redirection(lien);
      if (suivant == null || suivant == lien) break;
      lien = suivant;
    }
    return ResultatLien(
        position: null, nomLieu: nomTexte ?? _nomDepuisUrl(lien));
  }

  // ---------------------------------------------------------------

  static String? _plusCodeValide(String texte) {
    for (final m in _plusCode.allMatches(texte)) {
      final c = m.group(1)!.toUpperCase();
      if (PlusCode.estValide(c)) return c;
    }
    return null;
  }

  static String _decoder(String s) {
    try {
      return Uri.decodeFull(s);
    } catch (_) {
      return s;
    }
  }

  static LatLng? _valide(String? a, String? b) {
    final lat = double.tryParse(a ?? '');
    final lng = double.tryParse(b ?? '');
    if (lat == null || lng == null) return null;
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
    if (lat == 0 && lng == 0) return null;
    return LatLng(lat, lng);
  }

  static LatLng? _coordonnees(String s) {
    for (final motif in [
      _pointLieu,
      _parametre,
      _osmMarqueur,
      _geo,
      _arobase,
      _osm
    ]) {
      final m = motif.firstMatch(s);
      if (m != null) {
        final p = _valide(m.group(1), m.group(2));
        if (p != null) return p;
      }
    }
    if (!_url.hasMatch(s) || s.contains('q=') || s.contains('query=')) {
      final m = _paire.firstMatch(s);
      if (m != null) return _valide(m.group(1), m.group(2));
    }
    return null;
  }

  static Future<String?> _redirection(String url) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final requete = await client.getUrl(Uri.parse(url));
      requete.followRedirects = false;
      requete.headers.set(HttpHeaders.userAgentHeader,
          'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Livo');
      final reponse =
          await requete.close().timeout(const Duration(seconds: 10));
      final location = reponse.headers.value(HttpHeaders.locationHeader);
      await reponse.drain<void>();
      if (reponse.statusCode >= 300 &&
          reponse.statusCode < 400 &&
          location != null) {
        return Uri.parse(url).resolve(location).toString();
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static String? _nomDepuisUrl(String url) {
    final d = _decoder(url);
    final place = RegExp(r'/place/([^/@?]+)').firstMatch(d);
    if (place != null) {
      return _nettoyerNom(place.group(1)!.replaceAll('+', ' '));
    }
    final q = RegExp(r'[?&]q=([^&]+)').firstMatch(d);
    if (q != null && !_paire.hasMatch(q.group(1)!)) {
      return _nettoyerNom(q.group(1)!.replaceAll('+', ' '));
    }
    return null;
  }

  static String? _nettoyerNom(String texte) {
    final ligne = texte
        .split(RegExp(r'[\r\n]+'))
        .map((l) => l.trim())
        .firstWhere((l) => l.isNotEmpty, orElse: () => '');
    if (ligne.length < 2) return null;
    return ligne.length > 120 ? ligne.substring(0, 120) : ligne;
  }
}

/// Décodage des Plus Codes Google (Open Location Code), sans paquet externe.
class PlusCode {
  PlusCode._();

  static const _alphabet = '23456789CFGHJMPQRVWX';
  static const _resolutions = [20.0, 1.0, 0.05, 0.0025, 0.000125];

  static bool estValide(String code) {
    final c = code.toUpperCase();
    final plus = c.indexOf('+');
    if (plus < 2 || plus > 8 || plus.isOdd) return false;
    if (c.indexOf('+', plus + 1) != -1) return false;
    final chiffres = c.replaceAll('+', '');
    if (chiffres.split('').any((x) => !_alphabet.contains(x))) return false;
    // Après le « + » : 0 caractère (code tronqué) ou au moins 2.
    final apres = c.length - plus - 1;
    if (apres == 1) return false;
    return true;
  }

  static bool _estComplet(String code) => code.indexOf('+') == 8;

  /// Position du centre de la zone décrite par le code.
  static LatLng? versPosition(String code, {required LatLng reference}) {
    var c = code.toUpperCase();
    if (!estValide(c)) return null;
    if (!_estComplet(c)) {
      final complet = _completer(c, reference);
      if (complet == null) return null;
      c = complet;
    }
    return _decoder(c);
  }

  static LatLng? _decoder(String code) {
    final c = code.replaceAll('+', '');
    var lat = -90.0;
    var lng = -180.0;
    var pasLat = 0.0;
    var pasLng = 0.0;

    final paires = math.min(c.length, 10);
    for (var i = 0; i + 1 < paires; i += 2) {
      final r = _resolutions[i ~/ 2];
      lat += _alphabet.indexOf(c[i]) * r;
      lng += _alphabet.indexOf(c[i + 1]) * r;
      pasLat = r;
      pasLng = r;
    }
    // Précision supplémentaire (grille 4 x 5) au-delà de 10 caractères.
    for (var i = 10; i < c.length; i++) {
      pasLat /= 5;
      pasLng /= 4;
      final v = _alphabet.indexOf(c[i]);
      lat += (v ~/ 4) * pasLat;
      lng += (v % 4) * pasLng;
    }
    return LatLng(
      (lat + pasLat / 2).clamp(-90.0, 90.0),
      (lng + pasLng / 2).clamp(-180.0, 180.0),
    );
  }

  static String _encoder(double lat, double lng) {
    var la = lat.clamp(-90.0, 89.9999999) + 90;
    var lo = ((lng + 180) % 360 + 360) % 360;
    final b = StringBuffer();
    for (final r in _resolutions) {
      final dLat = (la / r).floor().clamp(0, 19);
      final dLng = (lo / r).floor().clamp(0, 19);
      la -= dLat * r;
      lo -= dLng * r;
      b.write(_alphabet[dLat]);
      b.write(_alphabet[dLng]);
    }
    final s = b.toString();
    return '${s.substring(0, 8)}+${s.substring(8)}';
  }

  /// Complète un code court avec la zone la plus proche de [ref].
  static String? _completer(String court, LatLng ref) {
    final manque = 8 - court.indexOf('+');
    if (manque <= 0) return court;
    final resolution = math.pow(20, 2 - manque / 2).toDouble();
    final demi = resolution / 2;

    final prefixe = _encoder(ref.latitude, ref.longitude).substring(0, manque);
    final complet = prefixe + court;
    final centre = _decoder(complet);
    if (centre == null) return null;

    var lat = centre.latitude;
    var lng = centre.longitude;
    if (ref.latitude + demi < lat && lat - resolution >= -90) {
      lat -= resolution;
    } else if (ref.latitude - demi > lat && lat + resolution <= 90) {
      lat += resolution;
    }
    if (ref.longitude + demi < lng) {
      lng -= resolution;
    } else if (ref.longitude - demi > lng) {
      lng += resolution;
    }
    final corrige = _encoder(lat, lng);
    // On garde la précision d'origine du code court.
    return corrige.substring(0, manque) + court;
  }
}
