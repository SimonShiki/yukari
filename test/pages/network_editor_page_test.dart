import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals.dart';
import 'package:yukari/controllers/networks/network_editor_controller.dart';
import 'package:yukari/widgets/form_section/form_segments.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari/pages/networks/editor_exit_guard.dart';
import 'package:yukari/pages/networks/network_editor_page.dart';
import 'package:yukari/pages/networks/widgets/advanced_flags_section.dart';
import 'package:yukari/pages/networks/widgets/advanced_relay_section.dart';
import 'package:yukari/pages/networks/widgets/advanced_security_section.dart';
import 'package:yukari/pages/networks/widgets/editor_fields.dart';
import 'package:yukari/signals/networks.dart' as saved;
import 'package:yukari/widgets/context_menu/m3e_menu_panel.dart';

import '../clipboard_support.dart';
import '../networks_fixture.dart';
import 'network_test_support.dart';

void main() {
  useDeterministicCursor();

  late NetworkEditorController controller;
  late BuildContext pageContext;

  Future<void> pumpEditor(
    WidgetTester tester, {
    String id = 'n1',
    ReadonlySignal<BackendKind>? backendKind,
  }) async {
    controller = NetworkEditorController(
      id: id,
      showMessage: (_) {},
      backendKind: backendKind,
    );
    addTearDown(controller.dispose);
    await pumpApp(
      tester,
      Builder(
        builder: (context) {
          pageContext = context;
          return NetworkEditorPage(id: id, controller: controller);
        },
      ),
    );
  }

  /// The `enabled`/`obscureText` flag of the field labelled [label].
  bool? flagOf(
    WidgetTester tester,
    String label,
    bool? Function(TextField) read,
  ) => read(
    tester.widget<TextField>(
      find.descendant(of: field(label), matching: find.byType(TextField)),
    ),
  );

  /// The trailing switch of the row titled [title].
  Switch switchOf(WidgetTester tester, String title) => tester.widget<Switch>(
    find.descendant(
      of: find.ancestor(
        of: find.text(title),
        matching: find.byType(SwitchSegment),
      ),
      matching: find.byType(Switch),
    ),
  );

  Future<void> savedTyping(
    WidgetTester tester,
    Finder finder,
    String text,
  ) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await saving(tester, () => tester.enterText(finder, text));
  }

  testWidgets('accepted text stays responsive and flushes when backgrounded', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);
    final hostname = field(strings.networkHostname);
    await tester.enterText(hostname, 'draft-host');
    await tester.pump();
    expect(controller.working.peek()!.hostname, 'draft-host');
    expect(saved.networks.peek()['n1']!.hostname, isNull);
    expect(find.text('draft-host'), findsOneWidget);

    addTearDown(
      () => WidgetsBinding.instance.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    await tester.runAsync(() async {
      WidgetsBinding.instance.handleAppLifecycleStateChanged(
        AppLifecycleState.inactive,
      );
      await saved.settled();
    });
    expect(
      (await tester.runAsync(() => persisted('n1')))!.hostname,
      'draft-host',
    );
  });

  testWidgets('shows the saved configuration', (tester) async {
    await tester.runAsync(
      () => seedWith({
        'n1': seededNetwork(
          hostname: 'me',
          dhcp: false,
          ipv4: '10.144.0.2/24',
          nodes: [
            Node(
              url: Uri(scheme: 'tcp', host: 'relay.example.com', port: 11010),
              name: 'peer-a',
            ),
          ],
        ),
      }),
    );
    await pumpEditor(tester);

    expect(find.text('alpha'), findsWidgets);
    expect(find.text('me'), findsOneWidget);
    expect(find.text('peer-a'), findsOneWidget);
    expect(find.text('10.144.0.2/24'), findsOneWidget);
    expect(flagOf(tester, strings.networkIpv4, (f) => f.enabled), isTrue);
    final nameField = tester.widget<TextField>(
      find.descendant(
        of: field(strings.networkName),
        matching: find.byType(TextField),
      ),
    );
    expect(nameField.decoration?.filled, isNot(true));
    expect(nameField.decoration?.border, isA<OutlineInputBorder>());
  });

  testWidgets('an unknown id shows the not-found state', (tester) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester, id: 'gone');

    expect(find.text(strings.networkMissing), findsWidgets);
    expect(find.text(strings.networkMissingDescription), findsOneWidget);
    expect(find.text(strings.commonGoBack), findsOneWidget);
  });

  testWidgets('deleting the open network shows the not-found state', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);
    expect(find.text(strings.networkMissing), findsNothing);

    await tester.runAsync(() => saved.deleteNetwork('n1'));
    await tester.pumpAndSettle();

    expect(find.text(strings.networkMissing), findsWidgets);
    expect(find.text(strings.networkMissingDescription), findsOneWidget);
  });

  testWidgets('renaming retitles the page', (tester) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);

    await saving(
      tester,
      () => tester.enterText(field(strings.networkName), 'renamed'),
    );

    expect(controller.working.value!.networkName, 'renamed');
    expect(find.text(strings.networkEditNamed('renamed')), findsOneWidget);
    expect(
      (await tester.runAsync(() => persisted('n1')))!.networkName,
      'renamed',
    );
  });

  testWidgets('an empty or duplicate name is rejected and never saved', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);

    await tester.enterText(field(strings.networkName), '   ');
    await tester.pumpAndSettle();
    expect(find.text(strings.validationNetworkEmpty), findsOneWidget);
    expect(controller.working.value!.networkName, 'alpha');

    await tester.enterText(field(strings.networkName), 'beta');
    await tester.pumpAndSettle();
    expect(find.text(strings.validationNetworkExists), findsOneWidget);
    expect(controller.working.value!.networkName, 'alpha');
    expect(find.text(strings.networkEditNamed('alpha')), findsOneWidget);
  });

  testWidgets('the DHCP switch saves and unlocks the IPv4 field', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);
    expect(flagOf(tester, strings.networkIpv4, (f) => f.enabled), isFalse);

    await saving(tester, () => tester.tap(find.text(strings.networkDhcp)));

    expect(controller.working.value!.dhcp, isFalse);
    expect(flagOf(tester, strings.networkIpv4, (f) => f.enabled), isTrue);

    await saving(
      tester,
      () => tester.enterText(field(strings.networkIpv4), '10.144.0.2/24'),
    );
    expect(controller.working.value!.ipv4, '10.144.0.2/24');
  });

  testWidgets('the DHCP subnet field round-trips a usable network', (
    tester,
  ) async {
    await tester.runAsync(
      () => seedWith({'n1': seededNetwork(dhcpIpv4Cidr: '192.168.100.0/24')}),
    );
    await pumpEditor(tester);

    expect(
      flagOf(tester, strings.networkDhcpIpv4Cidr, (f) => f.enabled),
      isTrue,
    );
    expect(
      tester
          .widget<TextFormField>(field(strings.networkDhcpIpv4Cidr))
          .controller!
          .text,
      '192.168.100.0/24',
    );

    await tester.enterText(
      field(strings.networkDhcpIpv4Cidr),
      '192.168.100.0/31',
    );
    await tester.pumpAndSettle();
    expect(find.text(strings.validationDhcpIpv4Cidr), findsOneWidget);
    expect(controller.working.value!.dhcpIpv4Cidr, '192.168.100.0/24');

    await saving(
      tester,
      () => tester.enterText(
        field(strings.networkDhcpIpv4Cidr),
        '192.168.100.0/24',
      ),
    );
    expect(controller.working.value!.dhcpIpv4Cidr, '192.168.100.0/24');
  });

  testWidgets('DHCPv6 switch enables subnet field and disables static IPv6', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);

    expect(
      flagOf(tester, strings.networkDhcpIpv6Cidr, (f) => f.enabled),
      isFalse,
    );
    expect(flagOf(tester, strings.networkIpv6, (f) => f.enabled), isTrue);

    await tapSaving(tester, find.text(strings.networkDhcpIpv6));
    expect(controller.working.value!.dhcpv6, isTrue);
    expect(
      flagOf(tester, strings.networkDhcpIpv6Cidr, (f) => f.enabled),
      isTrue,
    );
    expect(flagOf(tester, strings.networkIpv6, (f) => f.enabled), isFalse);

    await tester.ensureVisible(field(strings.networkDhcpIpv6Cidr));
    await tester.pumpAndSettle();
    await tester.enterText(
      field(strings.networkDhcpIpv6Cidr),
      'fd6b:8c2d:91e4::/127',
    );
    await tester.pumpAndSettle();
    expect(find.text(strings.validationDhcpIpv6Cidr), findsOneWidget);
    expect(controller.working.value!.dhcpIpv6Cidr, isNull);

    await typeInto(tester, strings.networkDhcpIpv6Cidr, 'fd42:1234::/64');
    expect(controller.working.value!.dhcpIpv6Cidr, 'fd42:1234::/64');
  });

  testWidgets('an invalid IPv4 is rejected, and fixing it saves', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);
    // DHCP keeps the address field disabled until it is turned off.
    await saving(tester, () => tester.tap(find.text(strings.networkDhcp)));

    await tester.enterText(field(strings.networkIpv4), 'nope');
    await tester.pumpAndSettle();
    expect(find.text(strings.validationIpv4Cidr), findsOneWidget);
    expect(controller.working.value!.ipv4, isNull);

    await saving(
      tester,
      () => tester.enterText(field(strings.networkIpv4), '10.144.0.2/24'),
    );
    expect(find.text(strings.validationIpv4Cidr), findsNothing);
    expect(controller.working.value!.ipv4, '10.144.0.2/24');
  });

  testWidgets('invalid input and its error survive a tab switch', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);
    await saving(tester, () => tester.tap(find.text(strings.networkDhcp)));

    await tester.enterText(field(strings.networkIpv4), 'nope');
    await tester.pumpAndSettle();
    expect(find.text(strings.validationIpv4Cidr), findsOneWidget);

    await switchTab(tester, strings.networkAdvanced);
    await switchTab(tester, strings.networkBasic);

    expect(find.text('nope'), findsOneWidget);
    expect(find.text(strings.validationIpv4Cidr), findsOneWidget);
  });

  testWidgets('an out-of-range MTU is rejected, and a valid one saves', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);

    await switchTab(tester, strings.networkAdvanced);
    await expandSection(tester, strings.advancedNetworkFlags);
    final mtu = field(strings.advancedMtuHelper);

    await tester.enterText(mtu, '100');
    await tester.pumpAndSettle();
    expect(
      find.text(strings.validationRange('MTU', '576', '65535')),
      findsOneWidget,
    );
    expect(controller.working.value!.flags.mtu, 1380);

    await savedTyping(tester, mtu, '1500');
    expect(controller.working.value!.flags.mtu, 1500);
  });

  testWidgets('a switch row toggles from the row', (tester) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);
    await switchTab(tester, strings.networkAdvanced);
    await expandSection(tester, strings.advancedNetworkFlags);

    final title = find.text(strings.advancedEnableEncryption);
    expect(title, findsOneWidget);

    final enabled = controller.working.value!.flags.enableEncryption;
    // The whole row is the tap target, not only the switch thumb.
    await tapSaving(tester, title);
    expect(controller.working.value!.flags.enableEncryption, isNot(enabled));
  });

  testWidgets('the DNS suffix appears only with Magic DNS, keeping the MTU', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);

    await switchTab(tester, strings.networkAdvanced);
    expect(find.text(strings.advancedDnsSuffix), findsNothing);

    await typeInto(tester, strings.advancedMtuHelper, '1400');
    expect(find.text(strings.advancedDnsSuffix), findsNothing);

    await tapSaving(tester, find.text(strings.advancedMagicDns));
    expect(find.text(strings.advancedDnsSuffix), findsOneWidget);
    expect(controller.working.value!.flags.acceptDns, isTrue);

    await tapSaving(tester, find.text(strings.advancedMagicDns));
    expect(find.text(strings.advancedDnsSuffix), findsNothing);
    expect(find.text('1400'), findsOneWidget);

    await tapSaving(tester, find.text(strings.advancedMagicDns));
    await typeInto(tester, strings.advancedDnsSuffix, 'corp.test.');
    expect(controller.working.value!.effectiveDnsDomain, 'corp.test.');
    await tapSaving(tester, find.text(strings.advancedMagicDns));
    await tapSaving(tester, find.text(strings.advancedMagicDns));
    expect(find.text('corp.test.'), findsOneWidget);
    await typeInto(tester, strings.advancedDnsSuffix, 'et.net.');
    expect(controller.working.value!.dns, isNull);
  });

  testWidgets('Magic DNS blocks No-TUN until it is turned off', (tester) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);
    await switchTab(tester, strings.networkAdvanced);

    await tapSaving(tester, find.text(strings.advancedMagicDns));
    expect(controller.working.value!.flags.acceptDns, isTrue);

    // The row says why it cannot move, and swallows the tap.
    expect(switchOf(tester, strings.advancedNoTun).onChanged, isNull);
    expect(find.text(strings.advancedNoTunNeedsTun), findsOneWidget);

    await tapSaving(tester, find.text(strings.advancedNoTun));
    expect(controller.working.value!.flags.noTun, isFalse);

    await tapSaving(tester, find.text(strings.advancedMagicDns));
    expect(controller.working.value!.flags.acceptDns, isFalse);
    expect(switchOf(tester, strings.advancedNoTun).onChanged, isNotNull);
    expect(find.text(strings.advancedMagicDnsNeedsTun), findsNothing);
    expect(find.text(strings.advancedNoTunSubtitle), findsOneWidget);

    await tapSaving(tester, find.text(strings.advancedNoTun));
    expect(controller.working.value!.flags.noTun, isTrue);
  });

  testWidgets('No-TUN blocks Magic DNS until it is turned off', (tester) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);
    await switchTab(tester, strings.networkAdvanced);

    await tapSaving(tester, find.text(strings.advancedNoTun));
    expect(controller.working.value!.flags.noTun, isTrue);

    expect(switchOf(tester, strings.advancedMagicDns).onChanged, isNull);
    expect(find.text(strings.advancedMagicDnsNeedsTun), findsOneWidget);

    await tapSaving(tester, find.text(strings.advancedMagicDns));
    expect(controller.working.value!.flags.acceptDns, isFalse);
    expect(find.text(strings.advancedDnsSuffix), findsNothing);

    await tapSaving(tester, find.text(strings.advancedNoTun));
    expect(controller.working.value!.flags.noTun, isFalse);
    expect(switchOf(tester, strings.advancedMagicDns).onChanged, isNotNull);

    await tapSaving(tester, find.text(strings.advancedMagicDns));
    expect(controller.working.value!.flags.acceptDns, isTrue);
    expect(find.text(strings.advancedDnsSuffix), findsOneWidget);
  });

  testWidgets('UDP broadcast relay blocks No-TUN until it is turned off', (
    tester,
  ) async {
    await tester.runAsync(
      () => seedWith({
        'n1': seededNetwork(
          flags: NetworkFlags()..enableUdpBroadcastRelay = true,
        ),
      }),
    );
    await pumpEditor(tester);
    await switchTab(tester, strings.networkAdvanced);

    expect(switchOf(tester, strings.advancedNoTun).onChanged, isNull);
    expect(find.text(strings.advancedNoTunNeedsTun), findsOneWidget);
    await expandSection(tester, strings.advancedRelay);
    await tapSaving(tester, find.text(strings.advancedUdpBroadcastRelay));
    expect(controller.working.value!.flags.enableUdpBroadcastRelay, isFalse);
    expect(switchOf(tester, strings.advancedNoTun).onChanged, isNotNull);

    await tapSaving(tester, find.text(strings.advancedNoTun));
    expect(controller.working.value!.flags.noTun, isTrue);
  });

  testWidgets('relay subtitle follows backend changes', (tester) async {
    if (!Platform.isLinux) return;
    await tester.runAsync(seedNetworks);
    final backendKind = signal(BackendKind.ffi);
    await pumpEditor(tester, backendKind: backendKind);
    if (controller.canCaptureBroadcasts) return;
    await switchTab(tester, strings.networkAdvanced);
    await expandSection(tester, strings.advancedRelay);

    expect(find.text(strings.advancedUdpBroadcastRelayLinux), findsOneWidget);
    backendKind.value = BackendKind.service;
    await tester.pumpAndSettle();

    expect(
      find.text(strings.advancedUdpBroadcastRelaySubtitle),
      findsOneWidget,
    );
  });

  testWidgets('a saved network with both on can still turn either one off', (
    tester,
  ) async {
    await tester.runAsync(
      () => seedWith({
        'n1': seededNetwork(
          flags: NetworkFlags()
            ..acceptDns = true
            ..noTun = true,
        ),
      }),
    );
    await pumpEditor(tester);
    await switchTab(tester, strings.networkAdvanced);

    // Neither row is dead, so either side can break the pair up.
    expect(switchOf(tester, strings.advancedMagicDns).onChanged, isNotNull);
    expect(switchOf(tester, strings.advancedNoTun).onChanged, isNotNull);

    await tapSaving(tester, find.text(strings.advancedMagicDns));
    expect(controller.working.value!.flags.acceptDns, isFalse);
    expect(controller.working.value!.flags.noTun, isTrue);

    await saving(tester, () async {
      controller.update((n) => n.flags.acceptDns = true);
    });
    expect(switchOf(tester, strings.advancedNoTun).onChanged, isNotNull);

    await tapSaving(tester, find.text(strings.advancedNoTun));
    expect(controller.working.value!.flags.noTun, isFalse);
    expect(controller.working.value!.flags.acceptDns, isTrue);
  });

  testWidgets('No-TUN updates only the broadcast relay row in its section', (
    tester,
  ) async {
    await tester.runAsync(
      () => seedWith({
        'n1': seededNetwork(
          flags: NetworkFlags()
            ..enableUdpBroadcastRelay = true
            ..noTun = true,
        ),
      }),
    );
    controller = NetworkEditorController(id: 'n1', showMessage: (_) {});
    addTearDown(controller.dispose);
    await pumpApp(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: AdvancedRelaySection(controller: controller),
        ),
      ),
    );
    await expandSection(tester, strings.advancedRelay);
    final title = find.text(strings.advancedUdpBroadcastRelay);
    final whitelist = field(strings.advancedRelayWhitelist);
    final whitelistBefore = tester.widget(whitelist);

    expect(
      find.text(strings.advancedUdpBroadcastRelayNeedsTun),
      findsOneWidget,
    );
    expect(
      switchOf(tester, strings.advancedUdpBroadcastRelay).onChanged,
      isNotNull,
    );
    await tapSaving(tester, title);
    expect(controller.working.value!.flags.enableUdpBroadcastRelay, isFalse);
    expect(
      switchOf(tester, strings.advancedUdpBroadcastRelay).onChanged,
      isNull,
    );

    await saving(tester, () async {
      controller.update((network) => network.flags.noTun = false);
    });
    expect(
      switchOf(tester, strings.advancedUdpBroadcastRelay).onChanged,
      isNotNull,
    );
    expect(find.text(strings.advancedUdpBroadcastRelayNeedsTun), findsNothing);
    expect(tester.widget(whitelist), same(whitelistBefore));
    await tapSaving(tester, title);
    expect(controller.working.value!.flags.enableUdpBroadcastRelay, isTrue);
  });

  testWidgets('only the uncommon sections start collapsed', (tester) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);

    await switchTab(tester, strings.networkAdvanced);
    // Sections 1-5 are always open.
    expect(find.text(strings.advancedSocks5Proxy), findsOneWidget);
    expect(find.text(strings.advancedSubnetProxy), findsOneWidget);
    expect(find.text(strings.advancedMtuHelper), findsOneWidget);
    expect(find.text(strings.advancedSecureMode), findsOneWidget);

    // P2P & NAT Traversal is collapsed until its title is tapped.
    expect(find.text(strings.advancedDisableP2p), findsNothing);
    await expandSection(tester, strings.advancedP2p);
    expect(find.text(strings.advancedDisableP2p), findsOneWidget);
  });

  testWidgets(
    'a change elsewhere rebuilds the flags and security sections not',
    (tester) async {
      await tester.runAsync(seedNetworks);
      controller = NetworkEditorController(id: 'n1', showMessage: (_) {});
      addTearDown(controller.dispose);
      // Alone, without a Form around them, so only their own subscriptions can
      // make them rebuild.
      await pumpApp(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                AdvancedFlagsSection(controller: controller),
                AdvancedSecuritySection(controller: controller),
              ],
            ),
          ),
        ),
      );

      final mtu = find.ancestor(
        of: find.text(strings.advancedMtuHelper),
        matching: find.byType(EditorTextField),
      );
      final security = find.ancestor(
        of: find.text(strings.advancedSecureMode),
        matching: find.byType(SwitchSegment),
      );
      final mtuBefore = tester.widget<EditorTextField>(mtu);
      final securityBefore = tester.widget<SwitchSegment>(security);

      await tester.runAsync(() async {
        controller.update((n) => n.flags.disableP2p = true);
        await saved.settled();
      });
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        identical(tester.widget<EditorTextField>(mtu), mtuBefore),
        isTrue,
        reason: 'the flags section rebuilt',
      );
      expect(
        identical(tester.widget<SwitchSegment>(security), securityBefore),
        isTrue,
        reason: 'the security section rebuilt',
      );

      // Toggling UDP FEC or Magic DNS mounts only its conditional fields.
      final encryption = find.ancestor(
        of: find.text(strings.advancedEnableEncryption),
        matching: find.byType(SwitchSegment),
      );
      final encryptionBefore = tester.widget<SwitchSegment>(encryption);
      await tester.runAsync(() async {
        controller.update((n) => n.flags.enableUdpFec = true);
        await saved.settled();
      });
      await tester.pump();
      expect(find.byKey(const ValueKey('enableUdpFecKcp')), findsOneWidget);
      expect(find.byKey(const ValueKey('enableUdpFecQuic')), findsOneWidget);
      expect(
        identical(tester.widget<SwitchSegment>(encryption), encryptionBefore),
        isTrue,
      );
      expect(identical(tester.widget<EditorTextField>(mtu), mtuBefore), isTrue);

      await tester.runAsync(() async {
        controller.update((n) => n.flags.acceptDns = true);
        await saved.settled();
      });
      await tester.pump();
      expect(find.byKey(const ValueKey('dnsSuffix')), findsOneWidget);
      expect(
        identical(tester.widget<SwitchSegment>(encryption), encryptionBefore),
        isTrue,
      );
      expect(identical(tester.widget<EditorTextField>(mtu), mtuBefore), isTrue);
    },
  );

  testWidgets('secure mode generates a key pair and can hide it again', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);

    await switchTab(tester, strings.networkAdvanced);
    await expandSection(tester, strings.advancedSecurity);
    expect(find.text(strings.advancedPrivateKey), findsNothing);

    await tapSaving(tester, find.text(strings.advancedSecureMode));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();

    expect(controller.working.value!.secureMode!.enabled, isTrue);
    expect(controller.working.value!.secureMode!.localPublicKey, isNotNull);
    expect(
      flagOf(tester, strings.advancedPrivateKey, (f) => f.obscureText),
      isTrue,
    );

    await tester.tap(find.byTooltip(strings.advancedShowPrivateKey));
    await tester.pumpAndSettle();

    expect(
      flagOf(tester, strings.advancedPrivateKey, (f) => f.obscureText),
      isFalse,
    );
  });

  testWidgets('an invalid private key never reaches the model', (tester) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);

    await switchTab(tester, strings.networkAdvanced);
    await expandSection(tester, strings.advancedSecurity);
    await tapSaving(tester, find.text(strings.advancedSecureMode));
    final generated = controller.working.value!.secureMode!.localPrivateKey;

    await tester.enterText(field(strings.advancedPrivateKey), 'not-a-key');
    await tester.pumpAndSettle();

    expect(find.text(strings.validationPrivateKey), findsOneWidget);
    expect(controller.working.value!.secureMode!.localPrivateKey, generated);
  });

  testWidgets('subnet proxy lines are saved once valid', (tester) async {
    await tester.runAsync(
      () => seedWith({
        'n1': seededNetwork(
          proxyNetworks: [
            ProxyNetwork(cidr: '10.0.0.0/24', allow: const ['10.0.0.1']),
          ],
        ),
      }),
    );
    await pumpEditor(tester);

    await switchTab(tester, strings.networkAdvanced);
    await expandSection(tester, strings.advancedRouting);
    expect(find.text('10.0.0.0/24'), findsOneWidget);

    await typeInto(
      tester,
      strings.advancedSubnetProxy,
      '10.0.0.0/24->10.1.0.0/24',
    );

    final proxy = controller.working.value!.proxyNetworks.single;
    expect(proxy.cidr, '10.0.0.0/24');
    expect(proxy.mappedCidr, '10.1.0.0/24');
    // The rewritten line keeps the allow list the CIDR already had.
    expect(proxy.allow, ['10.0.0.1']);
  });

  testWidgets('enabling the VPN portal generates a key and an address', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);

    await switchTab(tester, strings.networkAdvanced);
    await expandSection(tester, strings.advancedVpnPortal);

    await tapSaving(tester, find.text(strings.advancedEnableVpnPortal));

    final portal = controller.working.value!.vpnPortal!;
    expect(portal.enabled, isTrue);
    expect(portal.wireguardPrivateKey, isNotNull);
    expect(find.text('0.0.0.0:22022'), findsWidgets);
  });

  testWidgets('the tuning rows pick algorithms from a menu', (tester) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);
    await switchTab(tester, strings.networkAdvanced);
    await expandSection(tester, strings.advancedTuning);

    // The closed rows show the chosen algorithm's name as trailing text.
    expect(find.text('AES-128-GCM'), findsOneWidget);
    expect(find.text(strings.advancedCompressionNone), findsOneWidget);

    await tapVisible(tester, find.text('AES-128-GCM'));
    final menu = find.byType(M3EMenuPanel);
    expect(menu, findsOneWidget);
    // Every algorithm is offered once and the current one is checkmarked.
    expect(
      find.descendant(of: menu, matching: find.text('ChaCha20-Poly1305')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: menu, matching: find.byIcon(Icons.check_rounded)),
      findsOneWidget,
    );

    // Picking one saves it and closes the menu.
    await tapSaving(tester, find.text('ChaCha20-Poly1305'));
    // The tap ran in the real zone, so flush its microtasks before pumping.
    await tester.runAsync(() async {});
    await tester.pumpAndSettle();
    expect(menu, findsNothing);
    expect(
      controller.working.value!.flags.encryptionAlgorithm,
      EncryptionAlgorithm.chacha20,
    );
    expect(find.text('ChaCha20-Poly1305'), findsOneWidget);

    await tester.runAsync(() async {
      controller.update(
        (n) => n.flags.compressionAlgorithm = CompressionAlgorithm.zstd,
      );
      await saved.settled();
    });
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Zstandard'), findsOneWidget);
    expect(find.text('ChaCha20-Poly1305'), findsOneWidget);

    await tapVisible(tester, find.text('Zstandard'));
    expect(
      find.descendant(
        of: find.byType(M3EMenuPanel),
        matching: find.text('LZO'),
      ),
      findsOneWidget,
    );
    await tapSaving(tester, find.text('LZO'));
    await tester.runAsync(() async {});
    await tester.pumpAndSettle();
    expect(
      controller.working.value!.flags.compressionAlgorithm,
      CompressionAlgorithm.lzo,
    );
  });

  testWidgets('UDP FEC switch reveals KCP and QUIC sub-toggles', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);
    await switchTab(tester, strings.networkAdvanced);

    expect(find.text(strings.advancedUdpFecKcp), findsNothing);
    expect(find.text(strings.advancedUdpFecQuic), findsNothing);

    await tapSaving(tester, find.text(strings.advancedUdpFec));
    expect(controller.working.value!.flags.enableUdpFec, isTrue);
    expect(find.text(strings.advancedUdpFecKcp), findsOneWidget);
    expect(find.text(strings.advancedUdpFecQuic), findsOneWidget);

    await tapSaving(tester, find.text(strings.advancedUdpFecKcp));
    await tapSaving(tester, find.text(strings.advancedUdpFecQuic));
    expect(controller.working.value!.flags.enableUdpFecKcp, isTrue);
    expect(controller.working.value!.flags.enableUdpFecQuic, isTrue);
  });

  testWidgets('a peer and a listener can be deleted', (tester) async {
    await tester.runAsync(
      () => seedWith({
        'n1': seededNetwork(
          nodes: [
            Node(
              url: Uri(scheme: 'tcp', host: 'relay.example.com', port: 11010),
              name: 'peer-a',
            ),
          ],
          listeners: ['tcp://0.0.0.0:11010'],
        ),
      }),
    );
    await pumpEditor(tester);

    await tapSaving(tester, find.byTooltip(strings.networkDeletePeer));
    expect(find.text('peer-a'), findsNothing);
    expect(controller.nodes.value, isEmpty);

    await switchTab(tester, strings.networkAdvanced);
    await tapSaving(tester, find.byTooltip(strings.networkDeleteListener));

    expect(find.text('tcp://0.0.0.0:11010'), findsNothing);
    expect(controller.listeners.value, isEmpty);
  });

  testWidgets('an untouched editor never asks on a tab switch', (tester) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);

    await switchTab(tester, strings.networkAdvanced);
    await switchTab(tester, strings.networkBasic);

    expect(find.text(strings.networkDiscardTitle), findsNothing);
    // Nothing was touched, so there is no invalid input to discard.
    expect(hasInvalidInput(editorGuardKey('n1')), isFalse);
  });

  testWidgets('the public key is read-only and copyable', (tester) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);
    await switchTab(tester, strings.networkAdvanced);
    await tapSaving(tester, find.text(strings.advancedSecureMode));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    final publicKey = controller.working.value!.secureMode!.localPublicKey!;
    expect(publicKey, isNotEmpty);

    final publicKeyField = tester.widget<TextField>(
      find.descendant(
        of: field(strings.advancedPublicKey),
        matching: find.byType(TextField),
      ),
    );
    expect(publicKeyField.readOnly, isTrue);
    expect(publicKeyField.enabled, isTrue);
    expect(publicKeyField.controller!.text, publicKey);
    expect(find.byTooltip(strings.advancedShowPublicKey), findsOneWidget);

    final copied = mockClipboard();

    await tester.tap(find.byTooltip(strings.advancedCopyPublicKey));
    await tester.pumpAndSettle();

    expect(copied, contains(publicKey));
    expect(find.text(strings.advancedPublicKeyCopied), findsOneWidget);
  });

  testWidgets('valid edits leave silently', (tester) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);
    await typeInto(tester, strings.networkName, 'renamed');

    final result = confirmLeavingPage(pageContext, editorGuardKey('n1'));
    await tester.pumpAndSettle();

    expect(find.text(strings.networkDiscardTitle), findsNothing);
    expect(await result, isTrue);
  });

  testWidgets('invalid input asks, and can keep editing', (tester) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);
    await tester.enterText(field(strings.networkName), '');
    await tester.pumpAndSettle();

    final result = confirmLeavingPage(pageContext, editorGuardKey('n1'));
    await tester.pumpAndSettle();
    expect(find.text(strings.networkDiscardTitle), findsOneWidget);

    // Keeping the edits is the cancel action, and discarding is destructive.
    expect(
      find.widgetWithText(TextButton, strings.networkKeepEditing),
      findsOneWidget,
    );
    final confirm = find.widgetWithText(FilledButton, strings.networkDiscard);
    final button = tester.widget<FilledButton>(confirm);
    final scheme = Theme.of(tester.element(confirm)).colorScheme;
    expect(button.style?.backgroundColor?.resolve({}), scheme.error);
    expect(button.style?.foregroundColor?.resolve({}), scheme.onError);

    await tester.tap(find.text(strings.networkKeepEditing));
    await tester.pumpAndSettle();

    expect(await result, isFalse);
    expect(find.text(strings.networkBasic), findsOneWidget);
  });

  testWidgets('invalid input on the other tab blocks too', (tester) async {
    await tester.runAsync(seedNetworks);
    await pumpEditor(tester);
    await switchTab(tester, strings.networkAdvanced);
    await tester.enterText(field(strings.advancedSocks5Proxy), 'nope');
    await tester.pumpAndSettle();
    expect(find.text(strings.validationSocks), findsOneWidget);
    await switchTab(tester, strings.networkBasic);
    expect(find.text(strings.validationSocks), findsNothing);

    final result = confirmLeavingPage(pageContext, editorGuardKey('n1'));
    await tester.pumpAndSettle();
    expect(find.text(strings.networkDiscardTitle), findsOneWidget);

    await tester.tap(find.text(strings.networkDiscard));
    await tester.pumpAndSettle();

    expect(await result, isTrue);
  });

  testWidgets('shows listener conflict in dialog and on existing rows', (
    tester,
  ) async {
    await tester.runAsync(
      () => seedWith({
        'n1': seededNetwork(listeners: ['tcp://0.0.0.0:11010']),
        'n2': Network()
          ..networkName = 'beta'
          ..listeners = ['tcp://0.0.0.0:11010', 'tcp://0.0.0.0:11011'],
      }),
    );
    await pumpEditor(tester);
    await switchTab(tester, strings.networkAdvanced);

    // Existing listener in n1 conflicts with beta's 11010.
    expect(
      find.text(strings.validationListenerConflictOther('beta')),
      findsOneWidget,
    );

    // Adding a new listener pre-fills the next free port (11012).
    final addButton = find.text(
      strings.networkAddListeners(strings.networkListeners),
    );
    await tester.ensureVisible(addButton);
    await tester.tap(addButton);
    await tester.pumpAndSettle();
    expect(find.text('11012'), findsOneWidget);

    // Entering 11011 (taken by beta) blocks saving with the conflict error.
    await tester.enterText(field(strings.networkPort), '11011');
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.commonSave));
    await tester.pumpAndSettle();
    expect(
      find.text(strings.validationListenerConflictOther('beta')),
      findsNWidgets(2),
    );

    await tester.tap(find.text(strings.commonCancel));
    await tester.pumpAndSettle();
  });

  testWidgets('editing a listener port does not flicker a conflict error', (
    tester,
  ) async {
    await tester.runAsync(
      () => seedWith({
        'n1': seededNetwork(listeners: ['quic://0.0.0.0:13013']),
      }),
    );
    await pumpEditor(tester);
    await switchTab(tester, strings.networkAdvanced);

    final row = find.text('quic://0.0.0.0:13013');
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();

    await tester.enterText(field(strings.networkPort), '11013');
    await tester.pump();
    await tester.tap(find.text(strings.commonSave));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text(strings.validationListenerConflictSelf), findsNothing);

    await tester.runAsync(() async {
      await controller.flush();
      await saved.settled();
    });
    await tester.pumpAndSettle();
    expect(controller.listeners.value, ['quic://0.0.0.0:11013']);
  });

  testWidgets(
    'Advanced tab search filters, auto-expands matches, and shows customized count badges reactively',
    (tester) async {
      await tester.runAsync(seedNetworks);
      await pumpEditor(tester);
      await switchTab(tester, strings.networkAdvanced);

      // P2P starts collapsed with no customized badge.
      expect(find.text(strings.advancedDisableP2p), findsNothing);
      expect(find.text(strings.advancedCustomizedCount(1)), findsNothing);

      final mtuBefore = tester.widget<EditorTextField>(
        find.ancestor(
          of: find.text(strings.advancedMtuHelper),
          matching: find.byType(EditorTextField),
        ),
      );

      // Mutating a collapsed section updates its badge without rebuilding MTU.
      await saving(tester, () async {
        controller.update((n) => n.flags.disableP2p = true);
      });
      expect(find.text(strings.advancedCustomizedCount(1)), findsOneWidget);
      expect(
        identical(
          tester.widget<EditorTextField>(
            find.ancestor(
              of: find.text(strings.advancedMtuHelper),
              matching: find.byType(EditorTextField),
            ),
          ),
          mtuBefore,
        ),
        isTrue,
      );

      // Searching auto-expands matching collapsed sections.
      final search = find.descendant(
        of: find.byType(SearchBar),
        matching: find.byType(TextField),
      );
      await tester.enterText(search, 'p2p');
      await tester.pumpAndSettle();
      expect(find.text(strings.advancedDisableP2p), findsOneWidget);

      // Zero matches shows dedicated empty state.
      await tester.enterText(search, 'zzzzzz-no-match');
      await tester.pumpAndSettle();
      expect(find.text(strings.advancedFilterNoResults), findsOneWidget);

      // Clearing search restores collapsed default state.
      await tester.tap(find.byTooltip(strings.bookmarksSearchClear));
      await tester.pumpAndSettle();
      expect(find.text(strings.advancedFilterNoResults), findsNothing);
      expect(find.text(strings.advancedDisableP2p), findsNothing);
    },
  );
}
