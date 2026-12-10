/// Livreur validé et disponible, tel qu'affiché au client
/// (collection publique profilsLivreurs, sans donnée privée).
class ProfilLivreur {
  final String uid;
  final String nom;
  final double note;
  final int nombreLivraisons;
  final String vehicule;
  final List<String> zones;

  const ProfilLivreur({
    required this.uid,
    required this.nom,
    required this.note,
    required this.nombreLivraisons,
    required this.vehicule,
    required this.zones,
  });

  factory ProfilLivreur.depuisFirestore(String uid, Map<String, dynamic> d) {
    final vehicule = d['vehicule'];
    return ProfilLivreur(
      uid: uid,
      nom: d['nom'] as String? ?? 'Livreur',
      note: (d['note'] as num?)?.toDouble() ?? 0,
      nombreLivraisons: (d['nombreLivraisons'] as num?)?.toInt() ?? 0,
      vehicule:
          vehicule is Map ? (vehicule['type'] as String? ?? 'Moto') : 'Moto',
      zones: (d['zones'] as List?)?.whereType<String>().toList() ?? const [],
    );
  }
}
