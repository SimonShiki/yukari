import 'dart:async';

import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/models.dart';

import '../../controllers/settings/app_proxy_controller.dart';
import '../../l10n/l10n.dart';
import '../../utils/design_tokens.dart';
import '../../widgets/empty_state/empty_state.dart';
import '../../widgets/snackbar/app_snackbar.dart';
import 'widgets/app_proxy_list_item.dart';
import 'widgets/app_proxy_menus.dart';
import 'widgets/app_proxy_restart_bar.dart';

/// Full-screen Android app picker for Allow / Deny per-app proxy mode.
class AppProxyPage extends StatefulWidget {
  const AppProxyPage({super.key, this.controller});

  final AppProxyController? controller;

  @override
  State<AppProxyPage> createState() => _AppProxyPageState();
}

class _AppProxyPageState extends State<AppProxyPage> {
  static const double _searchBarHeight = 72;

  late final AppProxyController _controller =
      widget.controller ?? AppProxyController(showMessage: showSnackBar);

  @override
  void initState() {
    super.initState();
    unawaited(_controller.load());
  }

  @override
  void dispose() {
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: SignalBuilder(
          builder: (context) => Text(
            _controller.mode.value == AppProxyMode.allow
                ? l10n.settingsAllowedApps
                : l10n.settingsDeniedApps,
          ),
        ),
        scrolledUnderElevation: 0,
        actions: [
          AppProxySortMenu(controller: _controller),
          AppProxyFilterMenu(controller: _controller),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(_searchBarHeight),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppLayout.readableMaxWidth,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: SearchBar(
                  controller: _controller.searchController,
                  hintText: l10n.appProxySearchHint,
                  leading: const Icon(Icons.search_rounded),
                  elevation: const WidgetStatePropertyAll<double>(0),
                  onChanged: _controller.setQuery,
                  trailing: [
                    SignalBuilder(
                      builder: (context) => _controller.hasQuery.value
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded),
                              tooltip: l10n.appProxySearchClear,
                              onPressed: _controller.clearQuery,
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: SignalBuilder(
          builder: (context) {
            if (_controller.loading.value && _controller.apps.value.isEmpty) {
              return const Center(child: M3ELoadingIndicator());
            }
            if (_controller.loadError.value && _controller.apps.value.isEmpty) {
              return EmptyState(
                icon: Icons.error_outline_rounded,
                title: l10n.appProxyLoadFailed,
                message: l10n.appProxyEmpty,
                action: M3EButton(
                  onPressed: _controller.load,
                  child: Text(l10n.commonRetry),
                ),
              );
            }
            final apps = _controller.filteredApps.value;
            if (apps.isEmpty) {
              return EmptyState(
                icon: _controller.apps.value.isEmpty
                    ? Icons.apps_outlined
                    : Icons.search_off_rounded,
                title: _controller.apps.value.isEmpty
                    ? l10n.appProxyEmpty
                    : l10n.appProxyNoResults,
                message: '',
              );
            }

            final mode = _controller.mode.value;
            final selected = _controller.selectedPackages.value;
            final colors = Theme.of(context).colorScheme;
            final selectedIndices = <int>{
              for (var i = 0; i < apps.length; i++)
                if (selected.contains(apps[i].packageName)) i,
            };

            final list = Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppLayout.readableMaxWidth,
                ),
                child: M3ESegmentedList.builder(
                  itemCount: apps.length,
                  listPadding: EdgeInsets.fromLTRB(
                    16,
                    12,
                    16,
                    MediaQuery.paddingOf(context).bottom + 24,
                  ),
                  padding: EdgeInsets.zero,
                  gap: 2,
                  outerRadius: AppRadii.segmentOuter,
                  innerRadius: AppRadii.extraSmall,
                  selectedRadius: AppRadii.large,
                  selectedIndices: selectedIndices,
                  selectedColor: mode == AppProxyMode.allow
                      ? colors.secondaryContainer
                      : colors.errorContainer,
                  showSelectionCheckmark: false,
                  onTap: (index) =>
                      _controller.toggleApp(apps[index].packageName),
                  itemBuilder: (context, index) {
                    final app = apps[index];
                    return AppProxyListItem(
                      key: ValueKey(app.packageName),
                      app: app,
                      mode: mode,
                      selected: selectedIndices.contains(index),
                      cachedIcon: _controller.cachedIcon,
                      loadIcon: _controller.loadIcon,
                    );
                  },
                ),
              ),
            );
            return SignalBuilder(
              builder: (context) => Padding(
                padding: EdgeInsets.only(
                  bottom: _controller.showRestartBar.value ? 72 : 0,
                ),
                child: list,
              ),
            );
          },
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: AppProxyRestartBar(
        visible: () => _controller.showRestartBar.value,
        applying: () => _controller.applying.value,
        onDiscard: _controller.discard,
        onSaveAndRestart: _controller.saveAndRestart,
      ),
    );
  }
}
