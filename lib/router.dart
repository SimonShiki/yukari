import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'pages/about/about_page.dart';
import 'pages/bookmarks/bookmarks_page.dart';
import 'pages/home/home_page.dart';
import 'pages/networks/editor_exit_guard.dart';
import 'pages/networks/network_creator_page.dart';
import 'pages/networks/network_instance_page.dart';
import 'pages/networks/networks_page.dart';
import 'pages/settings/app_proxy_page.dart';
import 'pages/settings/runtime_logs_page.dart';
import 'pages/settings/settings_page.dart';
import 'pages/settings/theming_page.dart';
import 'pages/share/qr_share_receive_page.dart';
import 'pages/share/qr_share_send_page.dart';
import 'share/share_document.dart';
import 'share/share_options.dart';
import 'share/share_routes.dart';
import 'signals/settings.dart';
import 'widgets/navigation/app_shell.dart';
import 'pages/networks/widgets/network_card/network_detail_page_route.dart';

/// The navigator above the shell, for routes that cover it full-screen.
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'root',
);

final GoRouter appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/',
  routes: [
    StatefulShellRoute(
      builder: (context, state, navigationShell) => navigationShell,
      navigatorContainerBuilder: (context, navigationShell, children) {
        // Swiping and the compact bottom bar belong to top-level destinations;
        // nested routes own the drag and reclaim the bottom viewport height.
        final location = GoRouterState.of(context).uri.path;
        final isTopPage = location == _topPageLocation(navigationShell);
        return AppShell(
          currentIndex: navigationShell.currentIndex,
          pages: children,
          transitions: settings.interface.pageTransitions,
          swipeEnabled: isTopPage,
          showBottomBar: isTopPage,
          padPagesForBottomBar: false,
          onDestinationSelected: (index) => navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          ),
        );
      },
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/',
              builder: (context, state) =>
                  const ShellBottomBarPadding(child: HomePage()),
              routes: [
                GoRoute(
                  path: 'about',
                  builder: (context, state) => const AboutPage(),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/networks',
              builder: (context, state) =>
                  const ShellBottomBarPadding(child: NetworksPage()),
              onExit: (context, state) =>
                  confirmLeavingPage(context, state.pageKey),
              routes: [
                GoRoute(
                  name: 'network-instance',
                  path: 'instance/:id',
                  pageBuilder: (context, state) =>
                      networkInstanceRoute(state: state),
                ),
                GoRoute(
                  name: 'network-logs',
                  path: 'instance/:id/logs',
                  pageBuilder: (context, state) => networkInstanceRoute(
                    state: state,
                    initialTab: InstanceTab.logs,
                  ),
                ),
                GoRoute(
                  name: 'network-edit',
                  path: 'edit/:id',
                  pageBuilder: (context, state) =>
                      networkEditorRoute(state: state),
                ),
                GoRoute(
                  name: 'network-create',
                  path: 'create',
                  builder: (context, state) => const NetworkCreatorPage(),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/bookmarks',
              builder: (context, state) =>
                  const ShellBottomBarPadding(child: BookmarksPage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/settings',
              builder: (context, state) =>
                  const ShellBottomBarPadding(child: SettingsPage()),
              routes: [
                // Kept inside the settings branch so desktop retains the
                // NavigationRail while compact layouts hide the bottom bar.
                GoRoute(
                  path: 'theming',
                  pageBuilder: (context, state) =>
                      const MaterialPage(child: ThemingPage()),
                ),
                GoRoute(
                  path: 'app-proxy',
                  pageBuilder: (context, state) =>
                      const MaterialPage(child: AppProxyPage()),
                ),
                GoRoute(
                  path: 'runtime-logs',
                  pageBuilder: (context, state) =>
                      const MaterialPage(child: RuntimeLogsPage()),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      path: shareSendRoutePattern,
      pageBuilder: (context, state) {
        final kind = ShareKind.values.asNameMap()[state.pathParameters['kind']];
        final mode = state.uri.queryParameters['mode'] == 'guest'
            ? ShareMode.guest
            : ShareMode.member;
        final credentialId = state.uri.queryParameters['credential'];
        return MaterialPage(
          key: ValueKey<String>(state.uri.toString()),
          child: QrShareSendPage(
            kind: kind ?? ShareKind.node,
            ids: kind == null
                ? const <String>[]
                : shareSendIds(state.pathParameters['id']),
            initialMode: mode,
            initialCredentialId: credentialId,
          ),
        );
      },
    ),
    GoRoute(
      path: shareReceivePath,
      pageBuilder: (context, state) => MaterialPage(
        key: ValueKey<String>(state.uri.path),
        child: const QrShareReceivePage(),
      ),
    ),
  ],
);

/// The location of the top page of the active branch.
String _topPageLocation(StatefulNavigationShell navigationShell) {
  final branch = navigationShell.route.branches[navigationShell.currentIndex];
  return branch.initialLocation ?? branch.defaultRoute!.path;
}
