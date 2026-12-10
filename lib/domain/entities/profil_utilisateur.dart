import 'utilisateur.dart';

/// Profil d'un utilisateur tel que stocké dans Firestore (utilisateurs/{uid}).
class ProfilUtilisateur {
  final String uid;
  final String nom;
  final String telephone;
  final String email;

  /// Null juste après l'inscription, tant que l'écran "Choix du profil"
  /// n'a pas été validé.
  final RoleUtilisateur? role;

  /// `aucune`, `en_attente`, `valide`, `refuse` ou `suspendu`.
  /// Ne concerne que les livreurs. Modifié uniquement par l'admin.
  final String statutCandidature;

  const ProfilUtilisateur({
    required this.uid,
    required this.nom,
    required this.telephone,
    required this.email,
    this.role,
    this.statutCandidature = 'aucune',
  });

  bool get estLivreurValide =>
      role == RoleUtilisateur.livreur && statutCandidature == 'valide';

  factory ProfilUtilisateur.depuisFirestore(
      String uid, Map<String, dynamic> donnees) {
    final roleBrut = donnees['role'] as String?;
    RoleUtilisateur? role;
    for (final r in RoleUtilisateur.values) {
      if (r.name == roleBrut) role = r;
    }

    return ProfilUtilisateur(
      uid: uid,
      nom: donnees['nom'] as String? ?? '',
      telephone: donnees['telephone'] as String? ?? '',
      email: donnees['email'] as String? ?? '',
      role: role,
      statutCandidature: donnees['statutCandidature'] as String? ?? 'aucune',
    );
  }
}
