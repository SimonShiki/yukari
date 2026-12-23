import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yukari/models/peer_card_data.dart';
import 'package:yukari/pages/networks/widgets/peer_card/peer_card.dart';
import 'package:yukari/widgets/context_menu/m3e_context_menu.dart';
import 'package:yukari_core/models/models.dart';

import '../pages/network_test_support.dart';

void main() {
  final fixedNow = DateTime.utc(2026, 12, 23, 12, 0);
  final nowUnix = fixedNow.millisecondsSinceEpoch ~/ 1000;

  Peer credentialPeer({String id = '2'}) => Peer(
    id: id,
    identityType: IdentityType.credential,
    hostname: 'guest-node',
    latency: 12000,
    rxBytes: 0,
    txBytes: 0,
    rxPackets: 0,
    txPackets: 0,
    secureAuthLevel: SecureAuthLevel.peerVerified,
    protocols: const [NodeProtocol.tcp],
    natType: NatType.fullCone,
    connectionType: PeerConnectionType.direct,
    virtualIpv4: '10.144.0.5',
  );

  PeerTagTone? leaseTone(WidgetTester tester, String label) {
    final text = tester.widget<Text>(find.text(label));
    final colors = Theme.of(tester.element(find.text(label))).colorScheme;
    if (text.style?.color == colors.onTertiaryContainer) {
      return PeerTagTone.caution;
    }
    if (text.style?.color == colors.onSecondaryContainer) {
      return PeerTagTone.positive;
    }
    return PeerTagTone.neutral;
  }

  testWidgets('renders neutral lease tag (>1h) and full tooltip on tap', (
    tester,
  ) async {
    final cred = ManagedCredential(
      id: 'guest-1',
      secret: 'secret',
      expiryUnix: nowUnix + 2 * 3600 + 15 * 60,
      groups: ['guest', 'dev'],
      allowRelay: true,
      allowedProxyCidrs: ['192.168.10.0/24'],
      reusable: false,
    );
    final data = PeerCardData.fromPeer(
      credentialPeer(),
      strings,
      credential: cred,
      now: fixedNow,
    );

    await pumpApp(tester, Scaffold(body: PeerCard(data: data)));

    final label = strings.peerLeaseRemaining('guest-1', '2h15m');
    expect(find.text(label), findsOneWidget);
    expect(leaseTone(tester, label), PeerTagTone.neutral);
    expect(find.byType(M3EContextMenu), findsNothing);

    await tester.tap(find.text(label));
    await tester.pumpAndSettle();

    expect(find.textContaining('Groups: guest, dev'), findsOneWidget);
    expect(find.textContaining('Usage: One-time'), findsOneWidget);
    expect(find.textContaining('Relay: Allowed'), findsOneWidget);
    expect(
      find.textContaining('Allowed proxy CIDRs: 192.168.10.0/24'),
      findsOneWidget,
    );
  });

  testWidgets('uses caution tone when lease is under 1h or expired', (
    tester,
  ) async {
    final soon = PeerCardData.fromPeer(
      credentialPeer(),
      strings,
      credential: ManagedCredential(
        id: 'soon',
        secret: 's',
        expiryUnix: nowUnix + 30 * 60,
      ),
      now: fixedNow,
    );
    final expired = PeerCardData.fromPeer(
      credentialPeer(id: '3'),
      strings,
      credential: ManagedCredential(
        id: 'old',
        secret: 's',
        expiryUnix: nowUnix - 60,
      ),
      now: fixedNow,
    );

    await pumpApp(
      tester,
      Scaffold(
        body: Column(
          children: [
            PeerCard(data: soon),
            PeerCard(data: expired),
          ],
        ),
      ),
    );

    expect(
      leaseTone(tester, strings.peerLeaseRemaining('soon', '30m')),
      PeerTagTone.caution,
    );
    expect(
      leaseTone(tester, strings.peerLeaseExpired('old')),
      PeerTagTone.caution,
    );
  });

  testWidgets('opens M3EContextMenu from button and secondary click', (
    tester,
  ) async {
    var renewed = 0;
    var edited = 0;
    var revoked = 0;
    final data = PeerCardData.fromPeer(
      credentialPeer(),
      strings,
      credential: ManagedCredential(
        id: 'guest-menu',
        secret: 's',
        expiryUnix: nowUnix + 7200,
      ),
      now: fixedNow,
    );

    await pumpApp(
      tester,
      Scaffold(
        body: PeerCard(
          data: data,
          onRenewLease: () => renewed++,
          onEditLease: () => edited++,
          onRevokeLease: () => revoked++,
        ),
      ),
    );

    expect(find.byType(M3EContextMenu), findsOneWidget);
    await tester.tap(find.byTooltip(strings.cardMoreOptions('guest-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.credentialRenew));
    await tester.pumpAndSettle();
    expect(renewed, 1);

    await tester.tapAt(
      tester.getCenter(find.text('guest-node')),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.credentialEditPermissions));
    await tester.pumpAndSettle();
    expect(edited, 1);

    await tester.tap(find.byTooltip(strings.cardMoreOptions('guest-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.credentialRevoke));
    await tester.pumpAndSettle();
    expect(revoked, 1);
  });

  testWidgets('does not mount M3EContextMenu without lease metadata', (
    tester,
  ) async {
    final data = PeerCardData.fromPeer(credentialPeer(), strings);

    await pumpApp(
      tester,
      Scaffold(
        body: PeerCard(
          data: data,
          onRenewLease: () {},
          onEditLease: () {},
          onRevokeLease: () {},
        ),
      ),
    );

    expect(find.byType(M3EContextMenu), findsNothing);
    expect(find.text(strings.peerCredential), findsOneWidget);
  });
}
