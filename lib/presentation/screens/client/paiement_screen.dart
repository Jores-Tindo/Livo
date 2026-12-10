import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatage.dart';
import '../../../data/providers.dart';
import '../../../domain/entities/tarifs.dart';

enum _MoyenPaiement { mtn, moov, qr }

enum _EtatPaiement { choix, traitement, succes }

/// Paiement de la course : récapitulatif réel de la mission, paiement
/// SIMULÉ (plan Spark). Les frais de service viennent des réglages admin.
///
/// IMPORTANT : le vrai paiement ne sera jamais validé par l'app. Flux prévu :
/// agrégateur (FedaPay/KKiaPay) -> webhook -> Cloud Function qui prélève la
/// commission, crédite le livreur et marque la mission comme payée.
class PaiementScreen extends ConsumerStatefulWidget {
  final String missionId;
  const PaiementScreen({super.key, required this.missionId});

  @override
  ConsumerState<PaiementScreen> createState() => _PaiementScreenState();
}

class _PaiementScreenState extends ConsumerState<PaiementScreen> {
  _MoyenPaiement _moyen = _MoyenPaiement.mtn;
  _EtatPaiement _etat = _EtatPaiement.choix;

  Future<void> _payer() async {
    setState(() => _etat = _EtatPaiement.traitement);
    try {
      // Phase de test : simulation, puis la mission est marquée payée.
      await Future.delayed(const Duration(milliseconds: 1800));
      await ref.read(missionRepositoryProvider).marquerPaye(widget.missionId);
      if (!mounted) return;
      setState(() => _etat = _EtatPaiement.succes);
    } catch (_) {
      if (!mounted) return;
      setState(() => _etat = _EtatPaiement.choix);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Paiement non enregistré. Vérifie ta connexion.'),
          backgroundColor: AppColors.danger));
    }
  }

  @override
  Widget build(BuildContext context) {
    final mission = ref
        .watch(missionProvider(widget.missionId))
        .maybeWhen(data: (m) => m, orElse: () => null);
    final nomLivreur = mission == null
        ? 'ton livreur'
        : ref
                .watch(ficheLivreurParIdProvider(mission.livreurId))
                .maybeWhen(data: (f) => f?.nom, orElse: () => null) ??
            'ton livreur';
    final telephone = ref
        .watch(profilUtilisateurProvider)
        .maybeWhen(data: (p) => p?.telephone ?? '', orElse: () => '');
    final montant = mission?.montant ?? 0;
    final fraisService = ref.watch(tarifsProvider).maybeWhen(
        data: (t) => t.fraisService, orElse: () => Tarifs.defaut.fraisService);
    final total = montant + fraisService;
    // Sécurité : si le destinataire paie, le client n'a rien à régler.
    if (mission != null && mission.payeParDestinataire) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.payments_outlined,
                    size: 64, color: AppColors.primary),
                const SizedBox(height: 16),
                Text('Le destinataire règle cette course',
                    style: Theme.of(context).textTheme.titleLarge,
                    textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Text('Il paie ${fcfa(montant)} au livreur à la réception.',
                    textAlign: TextAlign.center),
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    onPressed: () => context.go('/client/accueil'),
                    child: const Text('Retour à l\'accueil'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: _etat == _EtatPaiement.succes
          ? null
          : AppBar(
              title: const Text('Paiement'),
              backgroundColor: AppColors.background,
              elevation: 0,
              foregroundColor: AppColors.textPrimary,
              automaticallyImplyLeading: false,
            ),
      body: SafeArea(
        child: mission == null
            ? const Center(child: CircularProgressIndicator())
            : AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: _etat == _EtatPaiement.succes
                    ? _construireSucces(nomLivreur, total, mission.clientNote)
                    : _construireChoix(
                        nomLivreur, montant, fraisService, total, telephone),
              ),
      ),
    );
  }

  Widget _construireChoix(String nomLivreur, int montant, int fraisService,
      int total, String telephone) {
    final enCours = _etat == _EtatPaiement.traitement;
    final numero =
        telephone.isEmpty ? 'Ton numéro' : telephoneLisible(telephone);

    return Column(
      key: const ValueKey('choix'),
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.primaryDark, AppColors.primary],
                  ),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  children: [
                    Text('Total à payer',
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85))),
                    const SizedBox(height: 4),
                    Text(fcfa(total),
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 34,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        children: [
                          _LigneRecap(
                              label: 'Course ($nomLivreur)',
                              valeur: fcfa(montant)),
                          const SizedBox(height: 6),
                          _LigneRecap(
                              label: 'Frais de service',
                              valeur: fcfa(fraisService)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              Text('Moyen de paiement',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              _CarteMoyen(
                icone: Icons.phone_android_rounded,
                couleur: const Color(0xFFEF9F27),
                titre: 'MTN Mobile Money',
                sousTitre: numero,
                selectionne: _moyen == _MoyenPaiement.mtn,
                onTap: enCours
                    ? null
                    : () => setState(() => _moyen = _MoyenPaiement.mtn),
              ),
              const SizedBox(height: 10),
              _CarteMoyen(
                icone: Icons.phone_android_rounded,
                couleur: AppColors.info,
                titre: 'Moov Money',
                sousTitre: numero,
                selectionne: _moyen == _MoyenPaiement.moov,
                onTap: enCours
                    ? null
                    : () => setState(() => _moyen = _MoyenPaiement.moov),
              ),
              const SizedBox(height: 10),
              _CarteMoyen(
                icone: Icons.qr_code_2_rounded,
                couleur: AppColors.primary,
                titre: 'QR code',
                sousTitre: 'Scanne depuis ton application de paiement',
                selectionne: _moyen == _MoyenPaiement.qr,
                onTap: enCours
                    ? null
                    : () => setState(() => _moyen = _MoyenPaiement.qr),
              ),
              if (_moyen == _MoyenPaiement.qr) ...[
                const SizedBox(height: 16),
                Center(
                  child: Container(
                    width: 180,
                    height: 180,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: const Icon(Icons.qr_code_2_rounded,
                        size: 150, color: AppColors.textPrimary),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.info.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded,
                        size: 18, color: AppColors.info),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Phase de test : aucun argent n\'est débité. Le paiement Mobile Money réel arrive bientôt.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton(
              onPressed: enCours ? null : _payer,
              child: enCours
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : Text('Payer ${fcfa(total)}'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _construireSucces(String nomLivreur, int total, bool peutNoter) {
    return Padding(
      key: const ValueKey('succes'),
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 600),
            curve: Curves.elasticOut,
            builder: (context, v, enfant) =>
                Transform.scale(scale: v, child: enfant),
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.success.withValues(alpha: 0.12)),
              child: const Icon(Icons.check_circle_rounded,
                  size: 72, color: AppColors.success),
            ),
          ),
          const SizedBox(height: 28),
          Text('Paiement réussi',
              style: Theme.of(context).textTheme.headlineLarge,
              textAlign: TextAlign.center),
          const SizedBox(height: 10),
          Text('${fcfa(total)} (test). Merci d\'avoir utilisé Livo.',
              style: Theme.of(context).textTheme.bodyLarge,
              textAlign: TextAlign.center),
          if (!peutNoter) ...[
            const SizedBox(height: 10),
            Text(
              'Le destinataire pourra noter $nomLivreur depuis son lien de suivi.',
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 40),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton(
              onPressed: peutNoter
                  ? () => context.pushReplacement('/client/notation',
                      extra: widget.missionId)
                  : () => context.go('/client/accueil'),
              child:
                  Text(peutNoter ? 'Noter $nomLivreur' : 'Retour à l\'accueil'),
            ),
          ),
          if (peutNoter) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => context.go('/client/accueil'),
              child: const Text('Plus tard'),
            ),
          ],
        ],
      ),
    );
  }
}

class _LigneRecap extends StatelessWidget {
  final String label;
  final String valeur;
  const _LigneRecap({required this.label, required this.valeur});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
            child: Text(label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 13))),
        Text(valeur,
            style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 13)),
      ],
    );
  }
}

class _CarteMoyen extends StatelessWidget {
  final IconData icone;
  final Color couleur;
  final String titre;
  final String sousTitre;
  final bool selectionne;
  final VoidCallback? onTap;

  const _CarteMoyen({
    required this.icone,
    required this.couleur,
    required this.titre,
    required this.sousTitre,
    required this.selectionne,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: selectionne
              ? AppColors.primary.withValues(alpha: 0.06)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: selectionne ? AppColors.primary : AppColors.border,
              width: selectionne ? 1.5 : 1),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                  color: couleur.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12)),
              child: Icon(icone, color: couleur, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titre,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(sousTitre, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            Icon(
              selectionne ? Icons.check_circle_rounded : Icons.circle_outlined,
              color: selectionne ? AppColors.primary : AppColors.border,
            ),
          ],
        ),
      ),
    );
  }
}
