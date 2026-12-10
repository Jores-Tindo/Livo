import 'package:cloud_firestore/cloud_firestore.dart';

/// Mission lue depuis Firestore (collection `missions`).
/// Statuts : proposee, acceptee, colis_recupere, livree,
///           refusee, expiree, annulee.
class Mission {
  final String id;
  final String clientId;
  final String livreurId;
  final String statut;
  final String clientNom;
  final String departAdresse;
  final double departLat;
  final double departLng;
  final String arriveeAdresse;
  final double arriveeLat;
  final double arriveeLng;
  final String? repere;
  final String description;
  final bool destinataireAutre;
  final String? destinataireNom;
  final String? destinataireTelephone;

  /// 'expediteur' (le client) ou 'destinataire'.
  final String payeur;
  final int montant;
  final bool paye;
  final DateTime? payeLe;
  final double? distanceKm;
  final DateTime? creeLe;
  final DateTime? majLe;
  final double? positionLat;
  final double? positionLng;

  const Mission({
    required this.id,
    required this.clientId,
    required this.livreurId,
    required this.statut,
    required this.clientNom,
    required this.departAdresse,
    required this.departLat,
    required this.departLng,
    required this.arriveeAdresse,
    required this.arriveeLat,
    required this.arriveeLng,
    required this.repere,
    required this.description,
    required this.destinataireAutre,
    required this.destinataireNom,
    required this.destinataireTelephone,
    required this.payeur,
    required this.montant,
    required this.paye,
    required this.payeLe,
    required this.distanceKm,
    required this.creeLe,
    required this.majLe,
    required this.positionLat,
    required this.positionLng,
  });

  static double _nombre(dynamic v) => v is num ? v.toDouble() : 0;
  static DateTime? _date(dynamic v) => v is Timestamp ? v.toDate() : null;
  static Map<String, dynamic> _map(dynamic v) =>
      v is Map ? v.cast<String, dynamic>() : <String, dynamic>{};

  factory Mission.depuisFirestore(String id, Map<String, dynamic> d) {
    final depart = _map(d['depart']);
    final arrivee = _map(d['arrivee']);
    final dest = _map(d['destinataire']);
    final pos = d['positionLivreur'] is Map ? _map(d['positionLivreur']) : null;
    final autre = dest['type'] == 'autre';

    return Mission(
      id: id,
      clientId: d['clientId'] as String? ?? '',
      livreurId: d['livreurId'] as String? ?? '',
      statut: d['statut'] as String? ?? '',
      clientNom: (d['clientNom'] as String?)?.trim().isNotEmpty == true
          ? d['clientNom'] as String
          : 'Client Livo',
      departAdresse: depart['adresse'] as String? ?? '',
      departLat: _nombre(depart['lat']),
      departLng: _nombre(depart['lng']),
      arriveeAdresse: arrivee['adresse'] as String? ?? '',
      arriveeLat: _nombre(arrivee['lat']),
      arriveeLng: _nombre(arrivee['lng']),
      repere: arrivee['repere'] as String?,
      description: d['description'] as String? ?? '',
      destinataireAutre: autre,
      destinataireNom: dest['nom'] as String?,
      destinataireTelephone: dest['telephone'] as String?,
      payeur: autre && d['payeur'] == 'destinataire'
          ? 'destinataire'
          : 'expediteur',
      montant: (d['montant'] as num?)?.toInt() ?? 0,
      paye: d['paye'] == true,
      payeLe: _date(d['payeLe']),
      distanceKm: (d['distanceKm'] as num?)?.toDouble(),
      creeLe: _date(d['creeLe']),
      majLe: _date(d['majLe']),
      positionLat: pos == null ? null : _nombre(pos['lat']),
      positionLng: pos == null ? null : _nombre(pos['lng']),
    );
  }

  bool get estActive => statut == 'acceptee' || statut == 'colis_recupere';

  /// Le destinataire paie le livreur à la réception.
  bool get payeParDestinataire => payeur == 'destinataire';

  /// Celui qui reçoit le colis note le livreur : le client seulement
  /// s'il est lui-même le destinataire.
  bool get clientNote => !destinataireAutre;
}
