import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:signals_flutter/signals_flutter.dart';

import 'l10n/l10n.dart';
import 'signals/locale.dart';
import 'signals/runtime_logger.dart';
import 'signals/settings.dart';
import 'signals/system_color.dart';
import 'signals/updates.dart';
import 'system/android_system_ui.dart';
import 'system/tray_controller.dart';
import 'router.dart';

import 'signals/app_proxy.dart' as app_proxy;
import 'signals/backend.dart';
import 'signals/bookmarks.dart' as bookmarks;
import 'signals/udp_broadcast_relay.dart';
import 'signals/networks.dart' as networks;
import 'storage/bookmark_store.dart';

import 'package:yukari_core/storage/app_proxy_store.dart';
import 'package:yukari_core/storage/network_store.dart';

import 'utils/theme_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load persistent data before running. The service reads the same store.
  final dataDir = (await getApplicationSupportDirectory()).path;
  await networks.init(NetworkStore.inDirectory(dataDir));
  networks.startExternalSync();
  await bookmarks.init(BookmarkStore.inDirectory(dataDir));
  await initSettings();
  await app_proxy.initAppProxy(AppProxyStore.inDirectory(dataDir));
  await initBackend(dataDir);
  initRuntimeLogger();
  initUdpBroadcastRelayAuto();
  initLocale();
  // The theme's platform colors must be known before the first frame paints.
  await initSystemColorSchemes();
  if (Platform.isAndroid) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    await AndroidSystemUi(
      backend: backend,
      backendKind: backendKind,
      backendStatus: backendStatus,
      serviceControl: serviceControl,
      navigate: appRouter.go,
    ).start();
  }
  launchSystemTray();

  runApp(const Yukari());
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(startAutoUpdateCheck());
  });
}

class Yukari extends StatefulWidget {
  const Yukari({super.key});

  @override
  State<Yukari> createState() => _YukariState();
}

class _YukariState extends State<Yukari> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      backend.peek().setAppForeground(false);
    }
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      backend.peek().setAppForeground(true);
      unawaited(initSystemColorSchemes());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      backend.peek().setAppForeground(false);
    }
  }

  @override
  void didChangePlatformBrightness() {
    unawaited(initSystemColorSchemes());
  }

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(
      builder: (context) {
        final theme = settings.theme;
        final mode = theme.mode.value;
        final palette = theme.palette.value;
        final variant = theme.variant.value;
        final useSystemColor = theme.useSystemColor.value;
        final lightSystem = systemLightColorScheme.value;
        final darkSystem = systemDarkColorScheme.value;
        ThemeData appTheme(
          Brightness brightness,
          ColorScheme? scheme, {
          double contrastLevel = 0.0,
        }) => buildTheme(
          brightness: brightness,
          mode: mode,
          palette: palette,
          variant: variant,
          useSystemColor: useSystemColor,
          systemScheme: scheme,
          contrastLevel: contrastLevel,
        );
        return MaterialApp.router(
          title: 'Yukari',
          theme: appTheme(Brightness.light, lightSystem),
          darkTheme: appTheme(Brightness.dark, darkSystem),
          highContrastTheme: appTheme(
            Brightness.light,
            lightSystem,
            contrastLevel: 1.0,
          ),
          highContrastDarkTheme: appTheme(
            Brightness.dark,
            darkSystem,
            contrastLevel: 1.0,
          ),
          themeMode: themeModeFor(mode),
          locale: appLocale.value,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            // material_ui's own, which its widgets look up; not the
            // flutter_localizations ones AppLocalizations lists.
            ...GlobalMaterialLocalizations.delegates,
          ],
          routerConfig: appRouter,
          builder: (context, child) {
            final iconBrightness =
                Theme.of(context).brightness == Brightness.dark
                ? Brightness.light
                : Brightness.dark;
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness: iconBrightness,
                systemNavigationBarColor: Colors.transparent,
                systemNavigationBarIconBrightness: iconBrightness,
                systemNavigationBarContrastEnforced: false,
              ),
              child: child ?? const SizedBox.shrink(),
            );
          },
          debugShowCheckedModeBanner: false,
        );
      },
    );
  }
}
