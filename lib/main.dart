import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:toastification/toastification.dart';
import 'core/services/notifications_locales.dart';
import 'core/theme/app_theme.dart';
import 'firebase_options.dart';
import 'routes/app_router.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Généré par `flutterfire configure` (fichier lib/firebase_options.dart).
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } on FirebaseException catch (e) {
    if (e.code != 'duplicate-app') {
      rethrow;
    }
  }

  // Notifications locales + toasts (écoute les missions de l'utilisateur).
  await NotificationsLocales.instance.initialiser();

  runApp(const ProviderScope(child: LivoApp()));
}

class LivoApp extends ConsumerWidget {
  const LivoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);

    // Toucher un toast ou une notification ouvre l'écran de la mission.
    NotificationsLocales.ouvrir =
        (route, missionId) => router.push(route, extra: missionId);

    return ToastificationWrapper(
      child: MaterialApp.router(
        title: 'Livo',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        routerConfig: router,
        locale: const Locale('fr', 'BJ'),
        supportedLocales: const [Locale('fr', 'BJ')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
      ),
    );
  }
}
