import IconBroadcastLine from '~icons/ri/broadcast-line';
import IconShareForwardLine from '~icons/ri/share-forward-line';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Section } from '../../common/Section';
import { Switch } from '../../common/Switch';
import { TextField } from '../../common/TextField';

export function RelaySection() {
    const { controller, strings } = useConfigEditor();
    const { state, setState, errors, showAllErrors } = controller;

    const broadcastConflict = () => !state.flags.enableUdpBroadcastRelay && state.flags.noTun;

    return (
        <Section
            sectionId="sec-relay"
            title={strings().advanced.relayTitle}
            description={strings().advanced.relayDescription}
            icon={<IconShareForwardLine />}
            collapsible
        >
            <TextField
                id="et-relay-whitelist"
                label={strings().advanced.relayWhitelist}
                helper={strings().advanced.relayWhitelistHelper}
                placeholder="*"
                value={() => state.flags.relayNetworkWhitelist}
                onInput={val =>
                    setState(draft => {
                        draft.flags.relayNetworkWhitelist = val;
                    })
                }
                monospace
            />
            <Switch
                id="et-relay-all-peer-rpc"
                icon={<IconShareForwardLine />}
                title={strings().advanced.relayAllPeerRpc}
                subtitle={() => strings().advanced.relayAllPeerRpcSubtitle}
                checked={() => state.flags.relayAllPeerRpc}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.relayAllPeerRpc = checked;
                    })
                }
            />
            <Switch
                id="et-disable-relay-data"
                icon={<IconShareForwardLine />}
                title={strings().advanced.disableRelayData}
                subtitle={() => strings().advanced.disableRelayDataSubtitle}
                checked={() => state.flags.disableRelayData}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.disableRelayData = checked;
                    })
                }
            />
            <Switch
                id="et-prefer-peer-relay"
                icon={<IconShareForwardLine />}
                title={strings().advanced.preferPeerRelay}
                subtitle={() => strings().advanced.preferPeerRelaySubtitle}
                checked={() => state.flags.preferPeerRelay}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.preferPeerRelay = checked;
                    })
                }
            />
            <Switch
                id="et-disable-relay-kcp"
                icon={<IconShareForwardLine />}
                title={strings().advanced.disableRelayKcp}
                subtitle={() => strings().advanced.disableRelayKcpSubtitle}
                checked={() => state.flags.disableRelayKcp}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.disableRelayKcp = checked;
                    })
                }
            />
            <Switch
                id="et-relay-foreign-kcp"
                icon={<IconShareForwardLine />}
                title={strings().advanced.relayForeignKcp}
                subtitle={() => strings().advanced.relayForeignKcpSubtitle}
                checked={() => state.flags.enableRelayForeignNetworkKcp}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.enableRelayForeignNetworkKcp = checked;
                    })
                }
            />
            <Switch
                id="et-disable-relay-quic"
                icon={<IconShareForwardLine />}
                title={strings().advanced.disableRelayQuic}
                subtitle={() => strings().advanced.disableRelayQuicSubtitle}
                checked={() => state.flags.disableRelayQuic}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.disableRelayQuic = checked;
                    })
                }
            />
            <Switch
                id="et-relay-foreign-quic"
                icon={<IconShareForwardLine />}
                title={strings().advanced.relayForeignQuic}
                subtitle={() => strings().advanced.relayForeignQuicSubtitle}
                checked={() => state.flags.enableRelayForeignNetworkQuic}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.enableRelayForeignNetworkQuic = checked;
                    })
                }
            />
            <Switch
                id="et-udp-broadcast-relay"
                icon={<IconBroadcastLine />}
                title={strings().advanced.udpBroadcastRelay}
                subtitle={() =>
                    broadcastConflict()
                        ? strings().advanced.udpBroadcastRelayNeedsTun
                        : strings().advanced.udpBroadcastRelaySubtitle
                }
                checked={() => state.flags.enableUdpBroadcastRelay}
                disabled={broadcastConflict}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.enableUdpBroadcastRelay = checked;
                    })
                }
            />
            <TextField
                id="et-foreign-relay-limit"
                label={strings().advanced.foreignRelayLimit}
                helper={strings().advanced.foreignRelayLimitHelper}
                inputMode="numeric"
                value={() => state.flags.foreignRelayBpsLimit}
                onInput={val =>
                    setState(draft => {
                        draft.flags.foreignRelayBpsLimit = val;
                    })
                }
                error={errors.foreignRelayLimit}
                showErrorAlways={showAllErrors}
                monospace
            />
        </Section>
    );
}
