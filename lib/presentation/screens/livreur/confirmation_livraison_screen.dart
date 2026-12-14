import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/providers.dart';
import '../../../core/utils/formatage.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Le livreur saisit le code à 6 chiffres donné par le destinataire.
/// La vérification est faite par les règles Firestore (le livreur ne peut
/// pas lire le vrai code). Retourne true via context.pop(true) si la
/// mission est passée à « livrée ».
class ConfirmationLivraisonScreen extends ConsumerStatefulWidget {
  final String missionId;
  const ConfirmationLivraisonScreen({super.key, required this.missionId});

  @override
  ConsumerState<ConfirmationLivraisonScreen> createState() =>
      _ConfirmationLivraisonScreenState();
}

class _ConfirmationLivraisonScreenState
    extends ConsumerState<ConfirmationLivraisonScreen> {
  static const _longueur = 6;
  static const _essaisMax = 5;

  /// DÉMO : coche « J'ai encaissé » dès que le destinataire « paie » sur la
  /// page web de suivi. Ce signal n'est pas une preuve de paiement : mettre
  /// false au lancement, jusqu'au vrai paiement Mobile Money (webhook, Blaze).
  static const _paiementWebAutomatique = true;

  final _codeController = TextEditingController();
  StreamSubscription<bool>? _abonnementPaiement;
  bool _paiementWebDetecte = false;
  final _focus = FocusNode();
  bool _modeScan = false;
  bool _verification = false;
  bool _erreur = false;
  int _essais = 0;
  bool _encaisse = false;
  MobileScannerController? _scanner;
  bool _scanTraite = false;

  /// Rouvre le clavier. Quand le clavier est fermé avec le bouton retour, le
  /// champ garde le focus : requestFocus() ne fait alors plus rien. On retire
  /// donc le focus puis on le redonne, et on redemande explicitement le clavier.
  void _ouvrirClavier() {
    if (!mounted) return;
    if (_focus.hasFocus) _focus.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      SystemChannels.textInput.invokeMethod('TextInput.show');
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
    _abonnementPaiement = ref
        .read(missionRepositoryProvider)
        .paiementWebDemo(widget.missionId)
        .listen((paye) {
      if (!mounted || !paye || _paiementWebDetecte) return;
      setState(() {
        _paiementWebDetecte = true;
        if (_paiementWebAutomatique) _encaisse = true;
      });
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _abonnementPaiement?.cancel();
    _codeController.dispose();
    _focus.dispose();
    _scanner?.dispose();
    super.dispose();
  }

  void _message(String texte) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(texte), backgroundColor: AppColors.danger),
    );
  }

  /// Arrête la caméra une fois l'écran de scan retiré.
  void _arreterScan() {
    final s = _scanner;
    _scanner = null;
    WidgetsBinding.instance.addPostFrameCallback((_) => s?.dispose());
  }

  /// QR attendu : livo:remise:<missionId>:<code à 6 chiffres>
  void _surScan(BarcodeCapture capture) {
    if (_scanTraite || _verification) return;
    final valeur =
        capture.barcodes.isEmpty ? null : capture.barcodes.first.rawValue;
    if (valeur == null) return;

    final parties = valeur.trim().split(':');
    if (parties.length != 4 ||
        parties[0] != 'livo' ||
        parties[1] != 'remise' ||
        !RegExp(r'^\d{6}$').hasMatch(parties[3])) {
      _message('Ce QR code n\'est pas un code de remise Livo.');
      return;
    }
    if (parties[2] != widget.missionId) {
      _message('Ce QR code correspond à une autre livraison.');
      return;
    }

    _scanTraite = true;
    HapticFeedback.mediumImpact();
    setState(() {
      _modeScan = false;
      _codeController.text = parties[3];
    });
    _arreterScan();
    _verifierCode().whenComplete(() => _scanTraite = false);
  }

  Future<void> _verifierCode() async {
    final code = _codeController.text;
    if (code.length < _longueur || _verification) return;
    if (_essais >= _essaisMax) {
      _message('Trop d\'essais. Demande au client de vérifier le code.');
      return;
    }

    // Si le destinataire paie, le livreur doit confirmer l'encaissement.
    final mission = ref
        .read(missionProvider(widget.missionId))
        .maybeWhen(data: (m) => m, orElse: () => null);
    final doitEncaisser = mission?.payeParDestinataire ?? false;
    if (doitEncaisser && !_encaisse) {
      _message('Coche d\'abord « J\'ai encaissé » avant de valider.');
      return;
    }

    setState(() {
      _verification = true;
      _erreur = false;
    });
    try {
      await ref
          .read(missionRepositoryProvider)
          .livrerAvecCode(widget.missionId, code, encaisse: doitEncaisser);
      if (mounted) context.pop(true);
    } on FirebaseException catch (e) {
      if (!mounted) return;
      if (e.code == 'permission-denied') {
        HapticFeedback.heavyImpact();
        setState(() {
          _verification = false;
          _erreur = true;
          _essais++;
          _codeController.clear();
        });
      } else {
        setState(() => _verification = false);
        _message('Vérification impossible. Vérifie ta connexion.');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _verification = false);
      _message('Vérification impossible. Réessaie.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Confirmer la remise'),
        backgroundColor: AppColors.background,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _OngletMode(
                        label: 'Saisir le code',
                        icone: Icons.pin_outlined,
                        actif: !_modeScan,
                        onTap: () {
                          setState(() => _modeScan = false);
                          _arreterScan();
                          _ouvrirClavier();
                        },
                      ),
                    ),
                    Expanded(
                      child: _OngletMode(
                        label: 'Scanner le QR',
                        icone: Icons.qr_code_scanner_rounded,
                        actif: _modeScan,
                        onTap: () => setState(() => _modeScan = true),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Expanded(
                  child: _modeScan ? _construireScan() : _construireCode()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _construireScan() {
    _scanner ??= MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
      formats: const [BarcodeFormat.qrCode],
    );
    return Column(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(controller: _scanner!, onDetect: _surScan),
                Center(
                  child: SizedBox(
                    width: 220,
                    height: 220,
                    child: CustomPaint(painter: _PeintreViseur()),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.info.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              const Icon(Icons.qr_code_scanner_rounded,
                  color: AppColors.info, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Scanne le QR code affiché par le destinataire (app Livo ou lien de suivi).',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _construireCode() {
    return SingleChildScrollView(
      child: Column(
        children: [
          _BandeauEncaissement(
            missionId: widget.missionId,
            encaisse: _encaisse,
            paiementWeb: _paiementWebDetecte,
            onChanged: (v) => setState(() => _encaisse = v),
          ),
          const SizedBox(height: 20),
          Text(
            'Demande au destinataire le code à 6 chiffres reçu de l\'expéditeur',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 28),
          Stack(
            alignment: Alignment.center,
            children: [
              GestureDetector(
                onTap: _ouvrirClavier,
                child: AnimatedBuilder(
                  animation: _codeController,
                  builder: (context, _) {
                    final texte = _codeController.text;
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(_longueur, (i) {
                        final rempli = i < texte.length;
                        final actif = i == texte.length;
                        return Flexible(
                          child: Container(
                            constraints: const BoxConstraints(
                                maxWidth: 52, minHeight: 62),
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: _erreur
                                    ? AppColors.danger
                                    : actif
                                        ? AppColors.primary
                                        : AppColors.border,
                                width: actif || _erreur ? 2 : 1,
                              ),
                            ),
                            child: Text(
                              rempli ? texte[i] : '',
                              style: const TextStyle(
                                  fontSize: 26, fontWeight: FontWeight.w700),
                            ),
                          ),
                        );
                      }),
                    );
                  },
                ),
              ),
              Opacity(
                opacity: 0,
                child: SizedBox(
                  width: 1,
                  height: 1,
                  child: TextField(
                    controller: _codeController,
                    focusNode: _focus,
                    keyboardType: TextInputType.number,
                    maxLength: _longueur,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (valeur) {
                      setState(() => _erreur = false);
                      if (valeur.length == _longueur) _verifierCode();
                    },
                  ),
                ),
              ),
            ],
          ),
          if (_erreur) ...[
            const SizedBox(height: 16),
            Text(
              'Code incorrect (${_essaisMax - _essais} essai${_essaisMax - _essais > 1 ? 's' : ''} restant${_essaisMax - _essais > 1 ? 's' : ''})',
              style: const TextStyle(
                  color: AppColors.danger, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 32),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton(
              onPressed:
                  (_codeController.text.length < _longueur || _verification)
                      ? null
                      : _verifierCode,
              child: _verification
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Valider la remise'),
            ),
          ),
        ],
      ),
    );
  }
}

class _OngletMode extends StatelessWidget {
  final String label;
  final IconData icone;
  final bool actif;
  final VoidCallback onTap;

  const _OngletMode(
      {required this.label,
      required this.icone,
      required this.actif,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: actif ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icone,
                size: 18,
                color: actif ? Colors.white : AppColors.textSecondary),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: actif ? Colors.white : AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PeintreViseur extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final pinceau = Paint()
      ..color = AppColors.primaryLight
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    const l = 36.0;
    final w = size.width;
    final h = size.height;
    canvas.drawLine(const Offset(0, l), const Offset(0, 0), pinceau);
    canvas.drawLine(const Offset(0, 0), const Offset(l, 0), pinceau);
    canvas.drawLine(Offset(w - l, 0), Offset(w, 0), pinceau);
    canvas.drawLine(Offset(w, 0), Offset(w, l), pinceau);
    canvas.drawLine(Offset(0, h - l), Offset(0, h), pinceau);
    canvas.drawLine(Offset(0, h), Offset(l, h), pinceau);
    canvas.drawLine(Offset(w - l, h), Offset(w, h), pinceau);
    canvas.drawLine(Offset(w, h), Offset(w, h - l), pinceau);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Indique au livreur s'il doit encaisser la course auprès du destinataire.
/// Montant de la course, toujours visible par le livreur :
/// - destinataire payeur : case « J'ai encaissé » obligatoire ;
/// - expéditeur payeur : rien à encaisser, le client paie dans l'app.
class _BandeauEncaissement extends ConsumerWidget {
  final String missionId;
  final bool encaisse;
  final bool paiementWeb;
  final ValueChanged<bool> onChanged;

  const _BandeauEncaissement({
    required this.missionId,
    required this.encaisse,
    required this.paiementWeb,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref
        .watch(missionProvider(missionId))
        .maybeWhen(data: (m) => m, orElse: () => null);
    if (m == null) return const SizedBox.shrink();

    final aEncaisser = m.payeParDestinataire;
    final couleur = aEncaisser ? AppColors.accent : AppColors.success;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
      decoration: BoxDecoration(
        color: couleur.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: couleur.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.payments_rounded, color: couleur),
              const SizedBox(width: 10),
              Text('Montant de la course : ${fcfa(m.montant)}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            aEncaisser
                ? 'Le destinataire te paie maintenant, en espèces.'
                : 'Payé par l\'expéditeur dans l\'app après la remise. N\'encaisse rien.',
            style: const TextStyle(fontSize: 13),
          ),
          if (aEncaisser && paiementWeb) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.check_circle_rounded,
                    size: 18, color: AppColors.success),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Paiement détecté sur le lien de suivi (démo : aucun argent débité).',
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ],
          if (aEncaisser)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: encaisse,
              activeColor: AppColors.primary,
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: (v) => onChanged(v ?? false),
              title: Text('J\'ai encaissé ${fcfa(m.montant)}',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            )
          else
            const SizedBox(height: 8),
        ],
      ),
    );
  }
}
