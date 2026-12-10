import 'dart:math' as math;

/// Tarifs réglés dans l'admin (document config/tarifs).
class Tarifs {
  final int base;
  final int parKm;
  final int arrondi;
  final int fraisService;
  final int commissionPourcent;
  final double distanceMaxKm;

  const Tarifs({
    required this.base,
    required this.parKm,
    required this.arrondi,
    required this.fraisService,
    required this.commissionPourcent,
    required this.distanceMaxKm,
  });

  /// Valeurs utilisées tant que l'admin n'a rien enregistré.
  static const defaut = Tarifs(
    base: 500,
    parKm: 150,
    arrondi: 50,
    fraisService: 100,
    commissionPourcent: 15,
    distanceMaxKm: 20,
  );

  factory Tarifs.depuisFirestore(Map<String, dynamic>? d) {
    int entier(String cle, int parDefaut) =>
        (d?[cle] as num?)?.toInt() ?? parDefaut;
    return Tarifs(
      base: entier('base', defaut.base),
      parKm: entier('parKm', defaut.parKm),
      arrondi: entier('arrondi', defaut.arrondi),
      fraisService: entier('fraisService', defaut.fraisService),
      commissionPourcent:
          entier('commissionPourcent', defaut.commissionPourcent),
      distanceMaxKm:
          (d?['distanceMaxKm'] as num?)?.toDouble() ?? defaut.distanceMaxKm,
    );
  }

  /// Prix de la course : base + prix/km, arrondi au-dessus (comme l'admin),
  /// borné entre 500 et 200 000 F (limites des règles Firestore).
  int montantPour(double km) {
    final pas = math.max(1, arrondi);
    final brut = base + parKm * km;
    final arrondiHaut = (brut / pas).ceil() * pas;
    return math.max(500, math.min(200000, arrondiHaut));
  }
}
