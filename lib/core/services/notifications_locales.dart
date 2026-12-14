import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:toastification/toastification.dart';
import '../../data/repositories/mission_repository.dart';
import '../../domain/entities/mission.dart';
import '../theme/app_colors.dart';
import '../utils/formatage.dart';
import '../../domain/entities/avis.dart';

/// Notifications Livo (plan Spark, sans serveur) :
/// - app ouverte : toast Livo en haut de l'écran ;
/// - app réduite : notification système Android.
/// Aucun emoji : uniquement des icônes.
class NotificationsLocales {
  NotificationsLocales._();
  static final instance = NotificationsLocales._();

  /// Branché dans main.dart : ouvre un écran (toast ou notification touchés).
  static void Function(String route, String missionId)? ouvrir;

  static const _logo = 'assets/images/logo/Logo_livo.png';

  final _plugin = FlutterLocalNotificationsPlugin();
  final _repo = MissionRepository(FirebaseFirestore.instance);

  StreamSubscription<User?>? _auth;
  StreamSubscription<List<Mission>>? _livreur;
  StreamSubscription<List<Mission>>? _client;
  StreamSubscription<List<Avis>>? _avis;
  Set<String>? _idsAvis;
  // missionId -> écoute du paiement « démo » fait sur la page web de suivi.
  final Map<String, StreamSubscription<bool>> _paiementsWeb = {};

  // null = premier chargement : on mémorise sans notifier.
  Map<String, Mission>? _missionsLivreur;
  Map<String, Mission>? _missionsClient;
  bool _permissionDemandee = false;

  Future<void> initialiser() async {
    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
      ),
      onDidReceiveNotificationResponse: (r) => _surClic(r.payload),
    );
    _auth ??= FirebaseAuth.instance.authStateChanges().listen(_surUtilisateur);
  }

  Future<void> _demanderPermission() async {
    if (_permissionDemandee) return;
    _permissionDemandee = true;
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } catch (_) {}
  }

  // ------------------------------------------------------------------
  // Écoute des missions
  // ------------------------------------------------------------------

  void _surUtilisateur(User? u) {
    _livreur?.cancel();
    _client?.cancel();
    _avis?.cancel();
    _avis = null;
    _idsAvis = null;
    for (final s in _paiementsWeb.values) {
      s.cancel();
    }
    _paiementsWeb.clear();
    _livreur = null;
    _client = null;
    _missionsLivreur = null;
    _missionsClient = null;
    if (u == null) return;

    Future.delayed(const Duration(seconds: 2), _demanderPermission);

    // Côté livreur : nouvelles courses, annulations, paiements reçus.
    _livreur = _repo.missionsLivreur(u.uid).listen((liste) {
      final avant = _missionsLivreur;
      _missionsLivreur = {for (final m in liste) m.id: m};
      _surveillerPaiementsWeb(liste);
      if (avant == null) return;
      for (final m in liste) {
        for (final e in _evenementsLivreur(avant[m.id], m)) {
          _signaler(e);
        }
      }
    }, onError: (_) {});

    // Côté client : suivi de ses missions.
    _client = _repo.missionsClient(u.uid).listen((liste) {
      final avant = _missionsClient;
      _missionsClient = {for (final m in liste) m.id: m};
      if (avant == null) return;
      for (final m in liste) {
        final ancien = avant[m.id];
        if (ancien == null || ancien.statut == m.statut) continue;
        final e = _evenementClient(m);
        if (e != null) _signaler(e);
      }
    }, onError: (_) {});
    // Côté livreur : nouveaux avis reçus.
    _avis = _repo.avisLivreur(u.uid).listen((liste) {
      final avant = _idsAvis;
      _idsAvis = liste.map((a) => a.id).toSet();
      if (avant == null) return;
      for (final a in liste) {
        if (avant.contains(a.id)) continue;
        _signaler(_Evenement(
          missionId: a.id,
          categorie: 'Avis',
          titre: 'Nouvel avis · ${a.note}/5',
          texte: a.commentaire.isEmpty
              ? '${a.parDestinataire ? 'Le destinataire' : 'Le client'} t\'a noté ${a.note} sur 5.'
              : a.commentaire,
          route: '/livreur/mes-avis',
          couleur: AppColors.accent,
          icone: Icons.star_rounded,
          action: 'Voir mes avis',
        ));
      }
    }, onError: (_) {});
  }

  /// Prévient le livreur quand le destinataire « paie » depuis la page web.
  /// DÉMO : aucun argent n'est débité, et ce signal n'est pas une preuve de
  /// paiement. Il disparaîtra avec le vrai paiement (webhook, plan Blaze).
  void _surveillerPaiementsWeb(List<Mission> liste) {
    final actives = <String, Mission>{
      for (final m in liste)
        if (m.payeParDestinataire &&
            (m.statut == 'acceptee' || m.statut == 'colis_recupere'))
          m.id: m,
    };

    // Mission terminée ou annulée : on arrête d'écouter.
    for (final id in _paiementsWeb.keys.toList()) {
      if (!actives.containsKey(id)) _paiementsWeb.remove(id)?.cancel();
    }

    for (final m in actives.values) {
      if (_paiementsWeb.containsKey(m.id)) continue;
      bool? precedent; // première valeur = état de départ, sans notification
      _paiementsWeb[m.id] = _repo.paiementWebDemo(m.id).listen((paye) {
        final avant = precedent;
        precedent = paye;
        if (avant == null || avant || !paye) return;
        _signaler(_Evenement(
          missionId: m.id,
          categorie: 'Paiement',
          titre: 'Paiement du destinataire (démo)',
          texte:
              'Le destinataire a payé ${fcfa(m.montant)} sur son lien de suivi. Simulation : aucun argent reçu.',
          couleur: AppColors.info,
          icone: Icons.payments_rounded,
        ));
      }, onError: (_) {});
    }
  }

  List<_Evenement> _evenementsLivreur(Mission? ancien, Mission m) {
    final evenements = <_Evenement>[];

    // Nouvelle proposition (nouvelle mission, ou mission reproposée).
    if (m.statut == 'proposee' && ancien?.statut != 'proposee') {
      evenements.add(_Evenement(
        missionId: m.id,
        categorie: 'Nouvelle course',
        titre: 'Nouvelle course · ${fcfa(m.montant)}',
        texte: '${m.departAdresse} → ${m.arriveeAdresse}',
        route: '/livreur/mission-proposee',
        couleur: AppColors.primary,
        icone: Icons.delivery_dining_rounded,
        action: 'Voir la course',
      ));
    }

    // Le client a annulé une course proposée ou acceptée.
    if (ancien != null &&
        m.statut == 'annulee' &&
        (ancien.statut == 'proposee' || ancien.statut == 'acceptee')) {
      evenements.add(_Evenement(
        missionId: m.id,
        categorie: 'Course',
        titre: 'Course annulée',
        texte: 'Le client a annulé la course vers ${m.arriveeAdresse}.',
        couleur: AppColors.danger,
        icone: Icons.cancel_rounded,
      ));
    }

    // Le client a payé dans l'app.
    if (ancien != null && !ancien.paye && m.paye && !m.payeParDestinataire) {
      evenements.add(_Evenement(
        missionId: m.id,
        categorie: 'Paiement',
        titre: 'Paiement reçu',
        texte:
            'Le client a payé ${fcfa(m.montant)} pour la course vers ${m.arriveeAdresse}.',
        couleur: AppColors.success,
        icone: Icons.payments_rounded,
      ));
    }
    return evenements;
  }

  _Evenement? _evenementClient(Mission m) {
    switch (m.statut) {
      case 'acceptee':
        return _Evenement(
          missionId: m.id,
          categorie: 'Suivi',
          titre: 'Course acceptée',
          texte: 'Ton livreur se rend au point de collecte.',
          route: '/client/suivi',
          couleur: AppColors.success,
          icone: Icons.check_circle_rounded,
          action: 'Suivre',
        );
      case 'refusee':
        return _Evenement(
          missionId: m.id,
          categorie: 'Suivi',
          titre: 'Course refusée',
          texte: 'Le livreur n\'est pas disponible. Choisis-en un autre.',
          route: '/client/detail-mission',
          couleur: AppColors.danger,
          icone: Icons.cancel_rounded,
          action: 'Voir',
        );
      case 'colis_recupere':
        return _Evenement(
          missionId: m.id,
          categorie: 'Suivi',
          titre: 'Colis récupéré',
          texte: 'Ton colis est en route vers ${m.arriveeAdresse}.',
          route: '/client/suivi',
          couleur: AppColors.accent,
          icone: Icons.inventory_2_rounded,
          action: 'Suivre',
        );
      case 'livree':
        return _Evenement(
          missionId: m.id,
          categorie: 'Suivi',
          titre: 'Colis livré',
          texte: m.payeParDestinataire
              ? 'Le destinataire règle ${fcfa(m.montant)} au livreur.'
              : 'Touche pour régler ${fcfa(m.montant)}.',
          route: '/client/suivi',
          couleur: AppColors.success,
          icone: Icons.task_alt_rounded,
          action: m.payeParDestinataire ? 'Voir' : 'Payer',
        );
    }
    return null;
  }

  // ------------------------------------------------------------------
  // Affichage : toast si l'app est ouverte, sinon notification système
  // ------------------------------------------------------------------

  void _signaler(_Evenement e) {
    final ouverte =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    if (ouverte) {
      _toast(e);
    } else {
      _notificationSysteme(e);
    }
  }

  void _toast(_Evenement e) {
    try {
      toastification.showCustom(
        alignment: Alignment.topCenter,
        autoCloseDuration: const Duration(seconds: 6),
        builder: (context, item) => _ToastLivo(
          evenement: e,
          logo: _logo,
          onVoir: () {
            toastification.dismiss(item);
            if (e.route != null) ouvrir?.call(e.route!, e.missionId);
          },
          onFermer: () => toastification.dismiss(item),
        ),
      );
    } catch (_) {
      _notificationSysteme(e); // filet de sécurité
    }
  }

  Future<void> _notificationSysteme(_Evenement e) async {
    try {
      await _plugin.show(
        // Un identifiant par mission et par catégorie : une nouvelle étape
        // remplace la précédente au lieu de s'empiler.
        '${e.missionId}-${e.categorie}'.hashCode & 0x7fffffff,
        e.titre,
        e.texte,
        NotificationDetails(
          android: AndroidNotificationDetails(
            'missions',
            'Missions',
            channelDescription: 'Nouvelles courses, suivi et paiements',
            importance: Importance.high,
            priority: Priority.high,
            icon: 'ic_notification',
            largeIcon: const DrawableResourceAndroidBitmap('logo_livo'),
            color: AppColors.primary,
            subText: e.categorie,
            ticker: e.titre,
            styleInformation: BigTextStyleInformation(e.texte),
            actions: e.route == null
                ? null
                : [
                    AndroidNotificationAction('voir', e.action,
                        showsUserInterface: true),
                  ],
          ),
        ),
        payload: e.route == null ? null : '${e.route}|${e.missionId}',
      );
    } catch (_) {}
  }

  void _surClic(String? payload) {
    if (payload == null || !payload.contains('|')) return;
    final i = payload.indexOf('|');
    ouvrir?.call(payload.substring(0, i), payload.substring(i + 1));
  }
}

class _Evenement {
  final String missionId;
  final String categorie;
  final String titre;
  final String texte;
  final String? route;
  final Color couleur;
  final IconData icone;
  final String action;

  const _Evenement({
    required this.missionId,
    required this.categorie,
    required this.titre,
    required this.texte,
    required this.couleur,
    required this.icone,
    this.route,
    this.action = 'Voir',
  });
}

/// Toast aux couleurs de Livo, avec en-tête « Livo · catégorie · maintenant ».
class _ToastLivo extends StatelessWidget {
  final _Evenement evenement;
  final String logo;
  final VoidCallback onVoir;
  final VoidCallback onFermer;

  const _ToastLivo({
    required this.evenement,
    required this.logo,
    required this.onVoir,
    required this.onFermer,
  });

  @override
  Widget build(BuildContext context) {
    final e = evenement;
    const petit = TextStyle(fontSize: 11.5, color: AppColors.textSecondary);

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Material(
          color: Colors.transparent,
          child: GestureDetector(
            onTap: onVoir,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 520),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              padding: const EdgeInsets.fromLTRB(14, 10, 6, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // En-tête façon notification push.
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Image.asset(
                          logo,
                          width: 16,
                          height: 16,
                          errorBuilder: (_, __, ___) => const Icon(
                              Icons.local_shipping_rounded,
                              size: 16,
                              color: AppColors.primary),
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text('Livo',
                          style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary)),
                      Text('  ·  ${e.categorie}  ·  maintenant', style: petit),
                      const Spacer(),
                      InkWell(
                        onTap: onFermer,
                        borderRadius: BorderRadius.circular(12),
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(Icons.close_rounded,
                              size: 16, color: AppColors.textSecondary),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: e.couleur.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(e.icone, color: e.couleur, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(e.titre,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                    color: AppColors.textPrimary)),
                            const SizedBox(height: 2),
                            Text(e.texte,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 13,
                                    color: AppColors.textSecondary)),
                          ],
                        ),
                      ),
                      if (e.route != null)
                        TextButton(
                          onPressed: onVoir,
                          style: TextButton.styleFrom(
                            foregroundColor: e.couleur,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          child: Text(e.action,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
