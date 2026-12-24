part of 'instances.dart';

bool _sameInstance(Instance a, Instance b) =>
    identical(a, b) ||
    (identical(a.network, b.network) &&
        a.status == b.status &&
        a.version == b.version &&
        a.errorMessage == b.errorMessage &&
        listEquals(a.events, b.events) &&
        _samePeer(a.myself, b.myself) &&
        a.peers.length == b.peers.length &&
        a.peers.indexed.every(
          (entry) => _samePeer(entry.$2, b.peers[entry.$1]),
        ));

bool _samePeer(Peer? a, Peer? b) =>
    identical(a, b) ||
    (a != null &&
        b != null &&
        a.id == b.id &&
        a.identityType == b.identityType &&
        a.hostname == b.hostname &&
        a.latency == b.latency &&
        a.rxBytes == b.rxBytes &&
        a.txBytes == b.txBytes &&
        a.rxPackets == b.rxPackets &&
        a.txPackets == b.txPackets &&
        a.secureAuthLevel == b.secureAuthLevel &&
        listEquals(a.protocols, b.protocols) &&
        a.natType == b.natType &&
        a.connectionType == b.connectionType &&
        a.virtualIpv4 == b.virtualIpv4 &&
        a.virtualIpv6 == b.virtualIpv6 &&
        a.fecActive == b.fecActive &&
        a.fecRecovered == b.fecRecovered &&
        a.remotePublicKey == b.remotePublicKey);
