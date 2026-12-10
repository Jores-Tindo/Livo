import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatage.dart';

enum _Operateur { mtn, moov }

/// Retrait du solde du livreur vers Mobile Money.
///
/// LIMITE SPARK : les règles interdisent toute écriture de retrait depuis
/// l'app (c'est voulu). Le vrai retrait passera par une Cloud Function
/// `demanderRetrait` (plan Blaze + agrégateur FedaPay/KKiaPay) qui vérifie
/// le solde réel côté serveur. En attendant, le formulaire valide la saisie
/// et explique que le service arrive bientôt.
class RetraitScreen extends StatefulWidget {
  final int solde;
  const RetraitScreen({super.key, required this.solde});

  @override
  State<RetraitScreen> createState() => _RetraitScreenState();
}

class _RetraitScreenState extends State<RetraitScreen> {
  static const _minimum = 1000;
  static const _fraisPourcent = 0.01; // valeur indicative

  final _formKey = GlobalKey<FormState>();
  final _montantController = TextEditingController();
  final _numeroController = TextEditingController();
  _Operateur _operateur = _Operateur.mtn;

  @override
  void dispose() {
    _montantController.dispose();
    _numeroController.dispose();
    super.dispose();
  }

  int get _montant => int.tryParse(_montantController.text) ?? 0;
  int get _frais => (_montant * _fraisPourcent).ceil();
  int get _recu => (_montant - _frais).clamp(0, _montant);

  void _bientot() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Retrait bientôt disponible'),
        content: const Text(
            'Les retraits Mobile Money seront activés avec le paiement en ligne. '
            'Ton solde reste en sécurité sur ton compte Livo.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Compris')),
        ],
      ),
    );
  }

  void _confirmer() {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    _bientot();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Retrait Mobile Money'),
        backgroundColor: AppColors.background,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.info.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline_rounded,
                          color: AppColors.info, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Les retraits seront activés très bientôt, avec le paiement Mobile Money.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppColors.primaryDark, AppColors.primary],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Solde disponible',
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85))),
                      const SizedBox(height: 4),
                      Text(
                        fcfa(widget.solde),
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                Text('Opérateur',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _CarteOperateur(
                        nom: 'MTN MoMo',
                        couleur: const Color(0xFFFFCC00),
                        selectionne: _operateur == _Operateur.mtn,
                        onTap: () =>
                            setState(() => _operateur = _Operateur.mtn),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _CarteOperateur(
                        nom: 'Moov Money',
                        couleur: const Color(0xFF0072CE),
                        selectionne: _operateur == _Operateur.moov,
                        onTap: () =>
                            setState(() => _operateur = _Operateur.moov),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _numeroController,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(10)
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Numéro Mobile Money',
                    hintText: '01 97 00 00 00',
                    prefixIcon: Icon(Icons.phone_iphone_rounded),
                  ),
                  validator: (v) {
                    if (v == null || v.isEmpty) return 'Le numéro est requis';
                    if (v.length != 10) {
                      return 'Le numéro doit contenir 10 chiffres';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _montantController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(7)
                  ],
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Montant à retirer',
                    suffixText: 'F CFA',
                    prefixIcon: Icon(Icons.payments_outlined),
                  ),
                  validator: (v) {
                    final m = int.tryParse(v ?? '') ?? 0;
                    if (m < _minimum) return 'Minimum ${fcfa(_minimum)}';
                    if (m > widget.solde) return 'Dépasse ton solde disponible';
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in [5000, 10000, 20000])
                      if (m <= widget.solde)
                        ActionChip(
                          label: Text(fcfa(m)),
                          onPressed: () =>
                              setState(() => _montantController.text = '$m'),
                        ),
                    if (widget.solde >= _minimum)
                      ActionChip(
                        label: const Text('Tout retirer'),
                        onPressed: () => setState(
                            () => _montantController.text = '${widget.solde}'),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                if (_montant >= _minimum)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        _LigneRecap(label: 'Montant', valeur: fcfa(_montant)),
                        const SizedBox(height: 8),
                        _LigneRecap(
                            label: 'Frais estimés (1 %)',
                            valeur: '- ${fcfa(_frais)}'),
                        const Divider(height: 24),
                        _LigneRecap(
                            label: 'Tu recevras',
                            valeur: fcfa(_recu),
                            fort: true),
                      ],
                    ),
                  ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: _confirmer,
                    child: const Text('Confirmer le retrait'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CarteOperateur extends StatelessWidget {
  final String nom;
  final Color couleur;
  final bool selectionne;
  final VoidCallback onTap;

  const _CarteOperateur(
      {required this.nom,
      required this.couleur,
      required this.selectionne,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
        decoration: BoxDecoration(
          color: selectionne
              ? AppColors.primary.withValues(alpha: 0.06)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selectionne ? AppColors.primary : AppColors.border,
            width: selectionne ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(color: couleur, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(nom,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }
}

class _LigneRecap extends StatelessWidget {
  final String label;
  final String valeur;
  final bool fort;

  const _LigneRecap(
      {required this.label, required this.valeur, this.fort = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label,
            style: TextStyle(
                color: fort ? AppColors.textPrimary : AppColors.textSecondary)),
        Text(
          valeur,
          style: TextStyle(
            fontWeight: fort ? FontWeight.w800 : FontWeight.w600,
            fontSize: fort ? 17 : 14,
            color: fort ? AppColors.primary : AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}
