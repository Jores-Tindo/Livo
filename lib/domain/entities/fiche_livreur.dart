/// Profil public d'un livreur (profilsLivreurs/{uid}), vu par lui-même.
class FicheLivreur {
  final String uid;
  final String nom;
  final String typeVehicule; // moto, velo, voiture, a_pied
  final String? immatriculation;
  final List<String> zones;
  final double note;
  final int nombreLivraisons;
  final bool disponible;
  final bool valide;

  const FicheLivreur({
    required this.uid,
    required this.nom,
    required this.typeVehicule,
    required this.immatriculation,
    required this.zones,
    required this.note,
    required this.nombreLivraisons,
    required this.disponible,
    required this.valide,
  });

  /// La candidature peut avoir enregistré « Moto », « Vélo »... : on normalise.
  static String normaliserVehicule(String? brut) {
    final s = (brut ?? '').toLowerCase();
    if (s.contains('velo') || s.contains('vélo')) return 'velo';
    if (s.contains('voiture')) return 'voiture';
    if (s.contains('pied')) return 'a_pied';
    return 'moto';
  }

  factory FicheLivreur.depuisFirestore(String uid, Map<String, dynamic> d) {
    final v = d['vehicule'] is Map
        ? (d['vehicule'] as Map).cast<String, dynamic>()
        : <String, dynamic>{};
    return FicheLivreur(
      uid: uid,
      nom: d['nom'] as String? ?? '',
      typeVehicule: normaliserVehicule(v['type'] as String?),
      immatriculation: v['immatriculation'] as String?,
      zones: (d['zones'] as List?)?.whereType<String>().toList() ?? const [],
      note: (d['note'] as num?)?.toDouble() ?? 0,
      nombreLivraisons: (d['nombreLivraisons'] as num?)?.toInt() ?? 0,
      disponible: d['disponible'] == true,
      valide: d['valide'] == true,
    );
  }

  String get libelleVehicule => switch (typeVehicule) {
        'velo' => 'Vélo',
        'voiture' => 'Voiture',
        'a_pied' => 'À pied',
        _ => 'Moto',
      };
}
