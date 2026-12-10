import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/statut_mission.dart';
import '../../../data/providers.dart';
import '../../../data/repositories/compte_repository.dart';
import '../../../domain/entities/utilisateur.dart';

/// Notifications du compte (utilisateurs/{uid}/notifications).
/// Elles seront créées par les Cloud Functions (plan Blaze) à chaque
/// étape d'une mission, avec un push FCM en parallèle.
class NotificationsScreen extends ConsumerWidget {
  final RoleUtilisateur role;
  const NotificationsScreen({super.key, required this.role});

  (IconData, Color) _style(String type) => switch (type) {
        'mission' => (Icons.local_shipping_rounded, AppColors.statutProposee),
        'paiement' => (Icons.payments_rounded, AppColors.info),
        'avis' => (Icons.star_rounded, AppColors.accent),
        'document' => (Icons.verified_rounded, AppColors.primary),
        _ => (Icons.notifications_rounded, AppColors.primary),
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(notificationsProvider);
    final liste = async.maybeWhen(
        data: (l) => l, orElse: () => const <NotificationLivo>[]);
    final nonLues = liste.where((n) => !n.lu).map((n) => n.id).toList();
    final uid = ref.watch(uidConnecteProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Notifications'),
        backgroundColor: AppColors.background,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
        actions: [
          if (nonLues.isNotEmpty && uid != null)
            TextButton(
              onPressed: () => ref
                  .read(compteRepositoryProvider)
                  .toutMarquerLu(uid, nonLues)
                  .catchError((_) {}),
              child: const Text('Tout lire'),
            ),
        ],
      ),
      body: SafeArea(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const Center(
              child: Text('Chargement impossible. Vérifie ta connexion.')),
          data: (notifications) => notifications.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.08),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.notifications_off_outlined,
                              size: 32, color: AppColors.primary),
                        ),
                        const SizedBox(height: 16),
                        Text('Aucune notification',
                            style: Theme.of(context).textTheme.bodyLarge),
                        const SizedBox(height: 4),
                        Text('Tu es à jour !',
                            style: Theme.of(context).textTheme.bodyMedium),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                  itemCount: notifications.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final n = notifications[i];
                    final (icone, couleur) = _style(n.type);
                    return _CarteNotification(
                      notification: n,
                      icone: icone,
                      couleur: couleur,
                      onTap: (n.lu || uid == null)
                          ? null
                          : () => ref
                              .read(compteRepositoryProvider)
                              .marquerLue(uid, n.id)
                              .catchError((_) {}),
                    );
                  },
                ),
        ),
      ),
    );
  }
}

class _CarteNotification extends StatelessWidget {
  final NotificationLivo notification;
  final IconData icone;
  final Color couleur;
  final VoidCallback? onTap;

  const _CarteNotification(
      {required this.notification,
      required this.icone,
      required this.couleur,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final lue = notification.lu;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: lue
              ? AppColors.surface
              : AppColors.primary.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
              color: lue
                  ? AppColors.border
                  : AppColors.primary.withValues(alpha: 0.25)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: couleur.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icone, color: couleur, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(notification.titre,
                            style: TextStyle(
                                fontWeight:
                                    lue ? FontWeight.w600 : FontWeight.w700)),
                      ),
                      if (!lue)
                        Container(
                          width: 9,
                          height: 9,
                          decoration: const BoxDecoration(
                              color: AppColors.danger, shape: BoxShape.circle),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(notification.message,
                      style: Theme.of(context).textTheme.bodyMedium),
                  const SizedBox(height: 6),
                  Text(ilYa(notification.creeLe),
                      style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
