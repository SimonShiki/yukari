import 'dart:async';
import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import '../../../controllers/networks/network_instance_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../widgets/empty_state/empty_state.dart';
import 'log_entry/log_entry_list.dart';
import 'peer_card/credential_actions.dart';
import 'peer_card/peer_card.dart';
import 'peer_card/unmatched_credential_card.dart';

/// The peers of one running network, this device first.
class InstancePeersTab extends StatelessWidget {
  const InstancePeersTab({super.key, required this.controller});

  final NetworkInstanceController controller;

  @override
  Widget build(BuildContext context) => SignalBuilder(
    builder: (context) => switch (controller.peersViewState.value) {
      InstancePeersViewState.loading => const Center(
        child: M3ELoadingIndicator(),
      ),
      InstancePeersViewState.notRunning => EmptyState(
        icon: Icons.cloud_off_rounded,
        title: context.l10n.networkNotRunning,
        message: context.l10n.networkNotRunningDescription,
      ),
      InstancePeersViewState.error => SignalBuilder(
        builder: (context) => EmptyState(
          icon: Icons.error_outline_rounded,
          title: context.l10n.cardFailed,
          message: controller.errorMessage.value ?? '',
        ),
      ),
      InstancePeersViewState.empty => CustomScrollView(
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: Icons.group_outlined,
              title: context.l10n.networkNoPeers,
              message: context.l10n.networkNoPeersDescription,
            ),
          ),
        ],
      ),
      InstancePeersViewState.ready => CustomScrollView(
        slivers: [
          _PeersSliver(controller: controller),
          _UnmatchedCredentialsSliver(controller: controller),
        ],
      ),
    },
  );
}

class _PeersSliver extends StatelessWidget {
  const _PeersSliver({required this.controller});

  final NetworkInstanceController controller;

  @override
  Widget build(BuildContext context) => SignalBuilder(
    builder: (context) {
      final peers = controller.peerCards.value;
      if (peers.isEmpty) {
        return const SliverToBoxAdapter(child: SizedBox.shrink());
      }
      final hasUnmatched = controller.hasUnmatchedCredentials.value;
      final now = peers.any((peer) => peer.lease != null)
          ? controller.currentTime
          : null;
      final hasRouter = now != null && GoRouter.maybeOf(context) != null;
      return SliverLayoutBuilder(
        builder: (context, constraints) {
          // Keep the peers in an 840px max-width column on wide windows,
          // without losing laziness.
          final inset = math.max(0.0, (constraints.crossAxisExtent - 840) / 2);
          return SliverPadding(
            padding: EdgeInsets.fromLTRB(
              16 + inset,
              12,
              16 + inset,
              hasUnmatched ? 24 : 96,
            ),
            sliver: SliverM3ESegmentedList(
              itemCount: peers.length,
              itemBuilder: (context, index) {
                final peer = peers[index];
                final lease = peer.lease;
                if (lease == null || now == null) {
                  return PeerCard(data: peer);
                }
                final expired = lease.isExpiredAt(now);
                return SignalBuilder(
                  builder: (context) => PeerCard(
                    data: peer,
                    leaseExpired: expired,
                    leaseActionsBusy: controller.updatingCredentials.value,
                    onShowLeaseQr: hasRouter
                        ? () => openGuestCredentialQr(
                            context,
                            controller.id,
                            lease.credentialId,
                          )
                        : null,
                    onRenewLease: () => unawaited(
                      promptRenewCredential(
                        context,
                        controller,
                        lease.credentialId,
                      ),
                    ),
                    onEditLease: () => unawaited(
                      promptEditCredential(
                        context,
                        controller,
                        lease.credentialId,
                      ),
                    ),
                    onRevokeLease: () => unawaited(
                      promptRevokeCredential(
                        context,
                        controller,
                        lease.credentialId,
                        expired: expired,
                      ),
                    ),
                  ),
                );
              },
              padding: const EdgeInsets.all(12),
            ),
          );
        },
      );
    },
  );
}

class _UnmatchedCredentialsSliver extends StatelessWidget {
  const _UnmatchedCredentialsSliver({required this.controller});

  final NetworkInstanceController controller;

  @override
  Widget build(BuildContext context) => SignalBuilder(
    builder: (context) {
      final unmatched = controller.unmatchedCredentials.value;
      if (unmatched.isEmpty) {
        return const SliverToBoxAdapter(child: SizedBox.shrink());
      }
      final now = controller.currentTime;
      final hasRouter = GoRouter.maybeOf(context) != null;
      return SliverMainAxisGroup(
        slivers: [
          SliverLayoutBuilder(
            builder: (context, constraints) {
              final inset = math.max(
                0.0,
                (constraints.crossAxisExtent - 840) / 2,
              );
              return SliverPadding(
                padding: EdgeInsets.fromLTRB(32 + inset, 8, 32 + inset, 8),
                sliver: SliverToBoxAdapter(
                  child: Text(
                    context.l10n.credentialUnmatchedSection,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              );
            },
          ),
          SliverLayoutBuilder(
            builder: (context, constraints) {
              final inset = math.max(
                0.0,
                (constraints.crossAxisExtent - 840) / 2,
              );
              return SliverPadding(
                padding: EdgeInsets.fromLTRB(16 + inset, 0, 16 + inset, 96),
                sliver: SliverM3ESegmentedList(
                  itemCount: unmatched.length,
                  itemBuilder: (context, index) {
                    final cred = unmatched[index];
                    final expired =
                        cred.expiryUnix > 0 &&
                        cred.expiryUnix * 1000 <=
                            now.toUtc().millisecondsSinceEpoch;
                    return SignalBuilder(
                      builder: (context) => UnmatchedCredentialCard(
                        credential: cred,
                        now: now,
                        busy: controller.updatingCredentials.value,
                        onShowQr: hasRouter
                            ? () => openGuestCredentialQr(
                                context,
                                controller.id,
                                cred.id,
                              )
                            : null,
                        onRenew: () => unawaited(
                          promptRenewCredential(context, controller, cred.id),
                        ),
                        onEdit: () => unawaited(
                          promptEditCredential(context, controller, cred.id),
                        ),
                        onRevoke: () => unawaited(
                          promptRevokeCredential(
                            context,
                            controller,
                            cred.id,
                            expired: expired,
                          ),
                        ),
                      ),
                    );
                  },
                  padding: const EdgeInsets.all(12),
                ),
              );
            },
          ),
        ],
      );
    },
  );
}

/// The recorded events of one network, filtered by category.
class InstanceLogsTab extends StatelessWidget {
  const InstanceLogsTab({super.key, required this.controller});

  final NetworkInstanceController controller;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final category in LogFilter.values) _filterChip(category),
            ],
          ),
        ),
      ),
      Expanded(
        child: SignalBuilder(
          builder: (context) {
            final entries = controller.visibleLogs.value;
            if (entries.isEmpty) {
              return EmptyState(
                icon: Icons.article_outlined,
                title: context.l10n.networkNoEvents,
                message: context.l10n.networkNoEventsDescription,
              );
            }
            return LogEntryList(
              key: ValueKey(controller.filter.value),
              entries: entries,
              isExpanded: controller.entryExpanded,
              onToggle: controller.toggleExpanded,
            );
          },
        ),
      ),
    ],
  );

  Widget _filterChip(LogFilter category) => SignalBuilder(
    builder: (context) {
      final count = controller.count(category).value;
      final selected = category == controller.filter.value;
      return FilterChip(
        label: Text('${_label(context, category)} $count'),
        selected: selected,
        onSelected: count == 0 && !selected
            ? null
            : (_) => controller.selectFilter(category),
      );
    },
  );

  static String _label(BuildContext context, LogFilter category) =>
      switch (category) {
        LogFilter.all => context.l10n.networkFilterAll,
        LogFilter.errors => context.l10n.networkFilterErrors,
        LogFilter.peers => context.l10n.networkPeers,
        LogFilter.connections => context.l10n.networkFilterConnections,
        LogFilter.listeners => context.l10n.networkListeners,
      };
}
