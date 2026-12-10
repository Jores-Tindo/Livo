import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/theme/app_colors.dart';

/// Clé locale : l'onboarding a déjà été vu sur ce téléphone.
const cleOnboardingVu = 'onboarding_vu';

/// Écran de démarrage animé.
/// - Compte connecté : le routeur (auth_redirect.dart) l'envoie seul vers
///   son accueil dès que le profil est chargé.
/// - Déconnecté : /onboarding au premier lancement, sinon /connexion.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _echelle;
  late final Animation<double> _opacite;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1100))
      ..forward();
    _echelle = Tween<double>(begin: 0.6, end: 1).animate(
      CurvedAnimation(parent: _controller, curve: Curves.elasticOut),
    );
    _opacite = CurvedAnimation(
        parent: _controller,
        curve: const Interval(0, 0.6, curve: Curves.easeOut));
    _timer = Timer(const Duration(milliseconds: 2200), _continuer);
  }

  Future<void> _continuer() async {
    var dejaVu = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      dejaVu = prefs.getBool(cleOnboardingVu) ?? false;
    } catch (_) {
      dejaVu = false;
    }
    if (!mounted) return;
    // Si le compte est connecté, le routeur remplace cette destination
    // par l'accueil du bon rôle.
    context.go(dejaVu ? '/connexion' : '/onboarding');
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [AppColors.primaryDark, AppColors.primary],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: FadeTransition(
              opacity: _opacite,
              child: ScaleTransition(
                scale: _echelle,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(32),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Image.asset(
                        'assets/images/logo/Logo_livo.png',
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Icon(
                            Icons.local_shipping_rounded,
                            color: Colors.white,
                            size: 60),
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Livo',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 44,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Un livreur à portée de main',
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 15),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
