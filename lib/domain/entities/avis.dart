import 'package:cloud_firestore/cloud_firestore.dart';

/// Avis laissé sur une livraison (document avis/{missionId}).
class Avis {
  final String id; // = identifiant de la mission
  final String livreurId;
  final int note;
  final String commentaire;
  final DateTime? creeLe;

  /// true : noté par le destinataire depuis la page de suivi.
  final bool parDestinataire;

  const Avis({
    required this.id,
    required this.livreurId,
    required this.note,
    required this.commentaire,
    required this.creeLe,
    required this.parDestinataire,
  });

  factory Avis.depuisFirestore(String id, Map<String, dynamic> d) {
    final creeLe = d['creeLe'];
    return Avis(
      id: id,
      livreurId: d['livreurId'] as String? ?? '',
      note: ((d['note'] as num?)?.toInt() ?? 0).clamp(0, 5),
      commentaire: (d['commentaire'] as String? ?? '').trim(),
      creeLe: creeLe is Timestamp ? creeLe.toDate() : null,
      parDestinataire: d['source'] == 'destinataire',
    );
  }
}
