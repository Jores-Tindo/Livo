import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/providers.dart';
import '../../../domain/entities/utilisateur.dart';

/// Modification du nom et du téléphone (utilisateurs/{uid}).
/// L'e-mail est l'identifiant de connexion : il n'est pas modifiable ici.
/// Photo : bientôt (Firebase Storage demande le plan Blaze).
class ModifierProfilScreen extends ConsumerStatefulWidget {
  const ModifierProfilScreen({super.key});

  @override
  ConsumerState<ModifierProfilScreen> createState() =>
      _ModifierProfilScreenState();
}

class _ModifierProfilScreenState extends ConsumerState<ModifierProfilScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nom = TextEditingController();
  final _telephone = TextEditingController();
  bool _initialise = false;
  bool _enregistrement = false;

  @override
  void dispose() {
    _nom.dispose();
    _telephone.dispose();
    super.dispose();
  }

  String _initiales(String nom) => nom
      .trim()
      .split(RegExp(r'\s+'))
      .where((m) => m.isNotEmpty)
      .take(2)
      .map((m) => m[0].toUpperCase())
      .join();

  Future<void> _enregistrer() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final profil = ref
        .read(profilUtilisateurProvider)
        .maybeWhen(data: (p) => p, orElse: () => null);
    if (profil == null) return;

    setState(() => _enregistrement = true);
    try {
      await ref.read(utilisateurRepositoryProvider).mettreAJourProfil(
            profil.uid,
            nom: _nom.text,
            telephone: _telephone.text,
            estLivreur: profil.role == RoleUtilisateur.livreur,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Profil mis à jour'),
          backgroundColor: AppColors.success));
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _enregistrement = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Enregistrement impossible. Vérifie ta connexion.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(profilUtilisateurProvider);
    final profil = async.maybeWhen(data: (p) => p, orElse: () => null);
    if (!_initialise && profil != null) {
      _nom.text = profil.nom;
      _telephone.text = profil.telephone;
      _initialise = true;
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Modifier mon profil'),
        backgroundColor: AppColors.background,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
      ),
      body: SafeArea(
        child: profil == null
            ? const Center(child: CircularProgressIndicator())
            : Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                  children: [
                    Center(
                      child: GestureDetector(
                        onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text(
                                    'La photo de profil sera bientôt disponible.'))),
                        child: Stack(
                          children: [
                            Container(
                              width: 100,
                              height: 100,
                              alignment: Alignment.center,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    AppColors.primaryDark,
                                    AppColors.primary
                                  ],
                                ),
                              ),
                              child: Text(_initiales(profil.nom),
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 34,
                                      fontWeight: FontWeight.w700)),
                            ),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: const BoxDecoration(
                                    color: AppColors.accent,
                                    shape: BoxShape.circle),
                                child: const Icon(Icons.photo_camera_rounded,
                                    color: Colors.white, size: 16),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 32),
                    TextFormField(
                      controller: _nom,
                      maxLength: 80,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Nom complet',
                        counterText: '',
                        prefixIcon: Icon(Icons.person_outline_rounded,
                            color: AppColors.textSecondary, size: 20),
                      ),
                      validator: (v) => (v == null || v.trim().length < 2)
                          ? 'Le nom est requis (2 caractères minimum)'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _telephone,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(10),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Téléphone',
                        hintText: '0197000000',
                        prefixIcon: Icon(Icons.phone_outlined,
                            color: AppColors.textSecondary, size: 20),
                      ),
                      validator: (v) => RegExp(r'^01\d{8}$').hasMatch(v ?? '')
                          ? null
                          : '10 chiffres commençant par 01',
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      initialValue: profil.email,
                      enabled: false,
                      decoration: const InputDecoration(
                        labelText: 'E-mail (identifiant de connexion)',
                        prefixIcon: Icon(Icons.mail_outline_rounded,
                            color: AppColors.textSecondary, size: 20),
                      ),
                    ),
                    const SizedBox(height: 32),
                    SizedBox(
                      height: 54,
                      child: ElevatedButton(
                        onPressed: _enregistrement ? null : _enregistrer,
                        child: _enregistrement
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white))
                            : const Text('Enregistrer'),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
