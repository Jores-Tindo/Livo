import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/config/app_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatage.dart';
import '../../../core/utils/lanceur.dart';
import '../../../data/providers.dart';
import '../../../domain/entities/mission.dart';
import '../../../core/widgets/carte_suivi.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Suivi en direct côté client : statut et position du livreur lus dans
/// missions/{id} (accessible aux seuls participants, voir firestore.rules).
class SuiviLivraisonScreen extends ConsumerStatefulWidget {
  final String missionId;
  const SuiviLivraisonScreen({super.key, required this.missionId});

  @override
  ConsumerState<SuiviLivraisonScreen> createState() =>
      _SuiviLivraisonScreenState();
}

class _SuiviLivraisonScreenState extends ConsumerState<SuiviLivraisonScreen> {
  final _carte = MapController();
  bool _cartePrete = false;
  bool _action = false;

  LatLng? _positionLivreur(Mission m) =>
      (m.positionLat == null || m.positionLng == null)
          ? null
          : LatLng(m.positionLat!, m.positionLng!);

  void _recentrer(Mission m) {
    if (!_cartePrete) return;
    final cible = _positionLivreur(m) ??
        (m.statut == 'colis_recupere'
            ? LatLng(m.arriveeLat, m.arriveeLng)
            : LatLng(m.departLat, m.departLng));
    try {
      _carte.move(cible, _carte.camera.zoom);
    } catch (_) {}
  }

  /// Ouvre Google Maps : trajet du livreur (position actuelle) vers sa
  /// prochaine étape (collecte, puis livraison).
  Future<void> _ouvrirDansMaps(Mission m) async {
    final livreur = _positionLivreur(m);
    if (livreur == null) return;
    final cible = m.statut == 'colis_recupere'
        ? LatLng(m.arriveeLat, m.arriveeLng)
        : LatLng(m.departLat, m.departLng);
    final uri = Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'origin': '${livreur.latitude},${livreur.longitude}',
      'destination': '${cible.latitude},${cible.longitude}',
      'travelmode': 'driving',
    });
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Impossible d\'ouvrir Google Maps.'),
          backgroundColor: AppColors.danger));
    }
  }

  Future<void> _annuler() async {
    final confirme = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Annuler la mission ?'),
        content: const Text(
            'Le livreur est déjà en route vers le point de collecte.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Non, continuer')),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Oui, annuler',
                style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (confirme != true || !mounted) return;
    setState(() => _action = true);
    try {
      await ref.read(missionRepositoryProvider).annuler(widget.missionId);
      if (mounted) context.go('/client/accueil');
    } catch (_) {
      if (!mounted) return;
      setState(() => _action = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Annulation impossible : le colis a peut-être déjà été récupéré.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    // La carte suit le livreur à chaque nouvelle position.
    ref.listen<AsyncValue<Mission?>>(missionProvider(widget.missionId),
        (_, suivant) {
      final m = suivant.maybeWhen(data: (m) => m, orElse: () => null);
      if (m != null && _positionLivreur(m) != null) _recentrer(m);
    });

    final async = ref.watch(missionProvider(widget.missionId));

    return Scaffold(
      backgroundColor: AppColors.background,
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => _Centre(
          texte: 'Impossible de charger le suivi.',
          onRetour: () => context.go('/client/accueil'),
        ),
        data: (m) => m == null
            ? _Centre(
                texte: 'Mission introuvable.',
                onRetour: () => context.go('/client/accueil'))
            : _contenu(context, m),
      ),
    );
  }

  Widget _contenu(BuildContext context, Mission m) {
    final fiche = ref
        .watch(ficheLivreurParIdProvider(m.livreurId))
        .maybeWhen(data: (f) => f, orElse: () => null);
    final nom = fiche?.nom ?? 'Ton livreur';
    final depart = LatLng(m.departLat, m.departLng);
    final arrivee = LatLng(m.arriveeLat, m.arriveeLng);
    final livreur = _positionLivreur(m);
    final livre = m.statut == 'livree';
    final annule = m.statut == 'annulee';
    final enCours = m.statut == 'acceptee' || m.statut == 'colis_recupere';

    final etape = switch (m.statut) {
      'acceptee' => 0,
      'colis_recupere' => 1,
      'livree' => 2,
      _ => -1,
    };
    final titre = switch (m.statut) {
      'acceptee' => '$nom arrive au point de collecte',
      'colis_recupere' => 'Colis récupéré, en route vers la livraison',
      'livree' => 'Colis livré !',
      'annulee' => 'Mission annulée',
      'proposee' => 'En attente d\'acceptation',
      _ => 'Mission terminée',
    };
    final sousTitre = switch (m.statut) {
      'acceptee' || 'colis_recupere' => livreur == null
          ? 'Position du livreur bientôt disponible'
          : 'Position mise à jour en direct',
      'livree' => m.payeParDestinataire
          ? 'Le destinataire règle la course au livreur'
          : 'Procède au paiement pour terminer',
      _ => '',
    };

    return Column(
      children: [
        // --- Carte ---
        Expanded(
          flex: 5,
          child: Stack(
            children: [
              Positioned.fill(child: CarteSuivi(mission: m)),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      _BoutonCarte(
                          icone: Icons.close_rounded,
                          onTap: () => context.go('/client/accueil')),
                      const Spacer(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        // --- Panneau ---
        Expanded(
          flex: 6,
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(titre, style: Theme.of(context).textTheme.titleLarge),
                  if (sousTitre.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(sousTitre,
                        style: Theme.of(context).textTheme.bodyMedium),
                  ],
                  const SizedBox(height: 16),
                  if (etape >= 0) _BarreEtapes(etape: etape),
                  const SizedBox(height: 20),
                  if (enCours) ...[
                    SizedBox(
                      height: 50,
                      child: OutlinedButton.icon(
                        onPressed:
                            livreur == null ? null : () => _ouvrirDansMaps(m),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          side: const BorderSide(
                              color: AppColors.primary, width: 1.5),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16)),
                        ),
                        icon: const Icon(Icons.directions_rounded),
                        label: Text(livreur == null
                            ? 'Position du livreur bientôt disponible'
                            : m.statut == 'colis_recupere'
                                ? 'Voir son trajet vers la livraison dans Maps'
                                : 'Voir son trajet vers la collecte dans Maps'),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // --- Code de remise + prévenir le destinataire ---
                  if (m.estActive) ...[
                    _CarteCode(missionId: widget.missionId),
                    const SizedBox(height: 14),
                  ],
                  if (enCours && m.destinataireAutre) ...[
                    _BoutonPrevenir(mission: m),
                    const SizedBox(height: 14),
                  ],

                  // --- Livreur ---
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.two_wheeler_rounded,
                              color: AppColors.primary),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(nom,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600)),
                              Row(
                                children: [
                                  const Icon(Icons.star_rounded,
                                      color: AppColors.accent, size: 14),
                                  const SizedBox(width: 2),
                                  Text(
                                      (fiche == null || fiche.note == 0)
                                          ? 'Nouveau'
                                          : fiche.note.toStringAsFixed(1),
                                      style: const TextStyle(fontSize: 13)),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      fiche == null
                                          ? ''
                                          : [
                                              fiche.libelleVehicule,
                                              if (fiche.immatriculation != null)
                                                fiche.immatriculation!,
                                            ].join(' • '),
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.textSecondary),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Appeler le support Livo',
                          onPressed: () => Lanceur.avecMessage(
                            context,
                            Lanceur.appeler(AppConfig.telephoneSupport),
                            'Impossible de lancer l\'appel',
                          ),
                          icon: const Icon(Icons.support_agent_rounded,
                              color: AppColors.primary),
                          style: IconButton.styleFrom(
                              backgroundColor:
                                  AppColors.primary.withValues(alpha: 0.1)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // --- Trajet ---
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Column(
                          children: [
                            Container(
                                width: 10,
                                height: 10,
                                decoration: const BoxDecoration(
                                    color: AppColors.primary,
                                    shape: BoxShape.circle)),
                            Container(
                                width: 2, height: 26, color: AppColors.border),
                            const Icon(Icons.location_on_rounded,
                                color: AppColors.danger, size: 16),
                          ],
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(m.departAdresse,
                                  style: const TextStyle(fontSize: 13)),
                              const SizedBox(height: 18),
                              Text(m.arriveeAdresse,
                                  style: const TextStyle(fontSize: 13)),
                            ],
                          ),
                        ),
                        Text(fcfa(m.montant),
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  if (livre && !m.payeParDestinataire && !m.paye)
                    SizedBox(
                      height: 54,
                      child: ElevatedButton(
                        onPressed: () => context.pushReplacement(
                            '/client/paiement',
                            extra: widget.missionId),
                        child: const Text('Procéder au paiement'),
                      ),
                    )
                  else if (livre) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.success.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.payments_outlined,
                              color: AppColors.success),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Le destinataire règle ${fcfa(m.montant)} au livreur. '
                              'Il peut noter la livraison depuis son lien de suivi.',
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 54,
                      child: ElevatedButton(
                        onPressed: () => context.go('/client/accueil'),
                        child: const Text('Retour à l\'accueil'),
                      ),
                    ),
                  ] else if (annule)
                    SizedBox(
                      height: 54,
                      child: ElevatedButton(
                        onPressed: () => context.go('/client/accueil'),
                        child: const Text('Retour à l\'accueil'),
                      ),
                    )
                  else ...[
                    if (m.statut == 'acceptee')
                      TextButton(
                        onPressed: _action ? null : _annuler,
                        child: const Text('Annuler la mission',
                            style: TextStyle(color: AppColors.danger)),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Pastille extends StatelessWidget {
  final Color couleur;
  final IconData icone;
  final bool grand;
  const _Pastille(
      {required this.couleur, required this.icone, this.grand = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: couleur,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 8),
        ],
      ),
      child: Icon(icone, color: Colors.white, size: grand ? 22 : 16),
    );
  }
}

class _BoutonCarte extends StatelessWidget {
  final IconData icone;
  final VoidCallback onTap;
  const _BoutonCarte({required this.icone, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.1), blurRadius: 8),
          ],
        ),
        child: Icon(icone, color: AppColors.textPrimary),
      ),
    );
  }
}

class _Centre extends StatelessWidget {
  final String texte;
  final VoidCallback onRetour;
  const _Centre({required this.texte, required this.onRetour});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(texte, textAlign: TextAlign.center),
              const SizedBox(height: 20),
              ElevatedButton(
                  onPressed: onRetour,
                  child: const Text('Retour à l\'accueil')),
            ],
          ),
        ),
      ),
    );
  }
}

/// Barre de progression en 3 segments (acceptée, en livraison, livrée).
class _BarreEtapes extends StatelessWidget {
  final int etape;
  const _BarreEtapes({required this.etape});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(3, (i) {
        final atteint = i <= etape;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: i == 2 ? 0 : 6),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 400),
              height: 6,
              decoration: BoxDecoration(
                color: atteint ? AppColors.primary : AppColors.border,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        );
      }),
    );
  }
}

/// Code de remise, visible par le client seulement, avec son QR code.
class _CarteCode extends ConsumerWidget {
  final String missionId;
  const _CarteCode({required this.missionId});

  void _afficherQr(BuildContext context, String code, String affiche) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Code de remise', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 4),
              const Text('À faire scanner par le livreur à la réception',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: 16),
              QrImageView(
                data: 'livo:remise:$missionId:$code',
                size: 220,
                backgroundColor: Colors.white,
                eyeStyle: const QrEyeStyle(
                    eyeShape: QrEyeShape.square, color: AppColors.primaryDark),
                dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: AppColors.primaryDark),
              ),
              const SizedBox(height: 12),
              Text(affiche,
                  style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 3)),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Fermer'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final code = ref
        .watch(codeRemiseProvider(missionId))
        .maybeWhen(data: (c) => c, orElse: () => null);
    if (code == null) return const SizedBox.shrink();

    final affiche = '${code.substring(0, 3)} ${code.substring(3)}';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primaryDark, AppColors.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_rounded, color: Colors.white),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Code de remise',
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 12)),
                Text(affiche,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2)),
                Text('À donner ou faire scanner à la réception',
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 12)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Afficher le QR code',
            onPressed: () => _afficherQr(context, code, affiche),
            icon: const Icon(Icons.qr_code_2_rounded, color: Colors.white),
          ),
          IconButton(
            tooltip: 'Copier',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: code));
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('Code copié')));
            },
            icon: const Icon(Icons.copy_rounded, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

/// Envoie au destinataire le lien de suivi + le code, depuis le téléphone du client.
class _BoutonPrevenir extends ConsumerStatefulWidget {
  final Mission mission;
  const _BoutonPrevenir({required this.mission});

  @override
  ConsumerState<_BoutonPrevenir> createState() => _BoutonPrevenirState();
}

class _BoutonPrevenirState extends ConsumerState<_BoutonPrevenir> {
  static const _vertWhatsApp = Color(0xFF25D366);
  bool _chargement = false;

  String get _nom {
    final m = widget.mission;
    final n = (m.destinataireNom ?? '').trim();
    return m.destinataireAutre && n.isNotEmpty ? n : '';
  }

  /// Numéro au format international sans « + » (ex. 22901XXXXXXXX).
  String? get _numero {
    final m = widget.mission;
    if (!m.destinataireAutre) return null;
    var n = (m.destinataireTelephone ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (n.isEmpty) return null;
    if (n.startsWith('00')) n = n.substring(2);
    if (!n.startsWith('229')) n = '229$n';
    return n;
  }

  String _message(String jeton, String? code) {
    final salut = _nom.isEmpty ? 'Bonjour' : 'Bonjour $_nom';
    final lignes = [
      '$salut, un colis Livo est en route pour vous.',
      'Suivez la livraison en direct : https://livo-56954.web.app/suivi/$jeton',
      if (code != null)
        'Code de remise : ${code.substring(0, 3)} ${code.substring(3)}',
      if (code != null)
        'Donnez ce code au livreur uniquement à la réception du colis.',
      'Livo, un livreur à portée de main.',
    ];
    return lignes.join('\n');
  }

  void _info(String texte, {bool erreur = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(texte),
      backgroundColor: erreur ? AppColors.danger : null,
    ));
  }

  Future<void> _lancer(Uri uri) async {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      _info('Application introuvable sur ce téléphone.', erreur: true);
    }
  }

  Future<void> _ouvrir() async {
    setState(() => _chargement = true);
    try {
      final jeton = await ref
          .read(missionRepositoryProvider)
          .lienSuivi(widget.mission.id);
      final code = ref
          .read(codeRemiseProvider(widget.mission.id))
          .maybeWhen(data: (c) => c, orElse: () => null);
      if (!mounted) return;
      _afficherChoix(_message(jeton, code));
    } catch (_) {
      if (mounted) {
        _info('Lien indisponible. Vérifie ta connexion.', erreur: true);
      }
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  void _afficherChoix(String message) {
    final numero = _numero;
    final texte = Uri.encodeComponent(message);

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _nom.isEmpty ? 'Prévenir le destinataire' : 'Prévenir $_nom',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(message, style: Theme.of(ctx).textTheme.bodyMedium),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 52,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                      backgroundColor: _vertWhatsApp,
                      foregroundColor: Colors.white),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _lancer(
                        Uri.parse('https://wa.me/${numero ?? ''}?text=$texte'));
                  },
                  icon: const Icon(Icons.chat_rounded),
                  label: const Text('Envoyer par WhatsApp'),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 52,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _lancer(Uri.parse(
                        'sms:${numero != null ? '+$numero' : ''}?body=$texte'));
                  },
                  icon: const Icon(Icons.sms_outlined),
                  label: const Text('Envoyer par SMS'),
                ),
              ),
              const SizedBox(height: 4),
              TextButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: message));
                  Navigator.pop(ctx);
                  _info('Message copié');
                },
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text('Copier le message'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          side: const BorderSide(color: AppColors.primary, width: 1.5),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        onPressed: _chargement ? null : _ouvrir,
        icon: _chargement
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.send_rounded),
        label: const Text('Prévenir le destinataire'),
      ),
    );
  }
}
