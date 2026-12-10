import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/providers.dart';
import '../../../data/repositories/auth_repository.dart';

/// Réinitialisation du mot de passe par e-mail (gratuit sur le plan Spark).
/// Firebase envoie un lien ; l'utilisateur choisit son nouveau mot de passe
/// sur la page du lien. Le message est identique que l'adresse ait un compte
/// ou non, pour ne pas révéler quelles adresses sont inscrites.
///
/// TODO plan Blaze : proposer aussi la réinitialisation par code SMS
/// (écrans verification_otp_screen et nouveau_mot_de_passe_screen).
class MotDePasseOublieScreen extends ConsumerStatefulWidget {
  const MotDePasseOublieScreen({super.key});

  @override
  ConsumerState<MotDePasseOublieScreen> createState() =>
      _MotDePasseOublieScreenState();
}

class _MotDePasseOublieScreenState
    extends ConsumerState<MotDePasseOublieScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  bool _envoi = false;
  bool _envoye = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _envoyerLien() async {
    if (!_formKey.currentState!.validate() || _envoi) return;
    setState(() => _envoi = true);
    try {
      await ref
          .read(authRepositoryProvider)
          .envoyerLienReinitialisation(_emailController.text);
      if (mounted) setState(() => _envoye = true);
    } on ErreurAuth catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: AppColors.danger),
      );
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: _envoye ? _construireConfirmation() : _construireFormulaire(),
        ),
      ),
    );
  }

  Widget _construireFormulaire() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Icon(Icons.lock_reset_rounded,
                size: 36, color: AppColors.primary),
          ),
          const SizedBox(height: 24),
          Text('Mot de passe oublié ?',
              style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 8),
          Text(
            'Entre l\'e-mail de ton compte. Nous t\'envoyons un lien pour choisir un nouveau mot de passe.',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 28),
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Email',
              hintText: 'tonemail@exemple.com',
              prefixIcon: Icon(Icons.mail_outline_rounded),
            ),
            validator: (v) {
              if (v == null || v.trim().isEmpty) return 'L\'email est requis';
              if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim()))
                return 'Email invalide';
              return null;
            },
          ),
          const SizedBox(height: 28),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton(
              onPressed: _envoi ? null : _envoyerLien,
              child: _envoi
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Envoyer le lien'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construireConfirmation() {
    return Column(
      children: [
        const SizedBox(height: 40),
        Container(
          width: 100,
          height: 100,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.success.withValues(alpha: 0.12),
          ),
          child: const Icon(Icons.mark_email_read_outlined,
              size: 48, color: AppColors.success),
        ),
        const SizedBox(height: 24),
        Text('Vérifie ta boîte mail',
            style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 12),
        Text(
          'Si un compte existe avec cette adresse, un lien de réinitialisation vient d\'être envoyé. Pense à regarder dans les courriers indésirables.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 32),
        SizedBox(
          width: double.infinity,
          height: 54,
          child: ElevatedButton(
            onPressed: () => context.go('/connexion'),
            child: const Text('Retour à la connexion'),
          ),
        ),
      ],
    );
  }
}
