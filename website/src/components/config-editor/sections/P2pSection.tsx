import IconLinksLine from '~icons/ri/links-line';
import IconRadarLine from '~icons/ri/radar-line';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Section } from '../../common/Section';
import { Switch } from '../../common/Switch';

export function P2pSection() {
    const { controller, strings } = useConfigEditor();
    const { state, setState } = controller;

    return (
        <Section
            sectionId="sec-p2p"
            title={strings().advanced.p2pTitle}
            description={strings().advanced.p2pDescription}
            icon={<IconRadarLine />}
            collapsible
        >
            <Switch
                id="et-disable-p2p"
                icon={<IconLinksLine />}
                title={strings().advanced.disableP2p}
                subtitle={() => strings().advanced.disableP2pSubtitle}
                checked={() => state.flags.disableP2p}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.disableP2p = checked;
                    })
                }
            />
            <Switch
                id="et-p2p-only"
                icon={<IconLinksLine />}
                title={strings().advanced.p2pOnly}
                subtitle={() => strings().advanced.p2pOnlySubtitle}
                checked={() => state.flags.p2pOnly}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.p2pOnly = checked;
                    })
                }
            />
            <Switch
                id="et-lazy-p2p"
                icon={<IconLinksLine />}
                title={strings().advanced.lazyP2p}
                subtitle={() => strings().advanced.lazyP2pSubtitle}
                checked={() => state.flags.lazyP2p}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.lazyP2p = checked;
                    })
                }
            />
            <Switch
                id="et-need-p2p"
                icon={<IconLinksLine />}
                title={strings().advanced.needP2p}
                subtitle={() => strings().advanced.needP2pSubtitle}
                checked={() => state.flags.needP2p}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.needP2p = checked;
                    })
                }
            />
            <Switch
                id="et-disable-udp-hole-punching"
                icon={<IconRadarLine />}
                title={strings().advanced.disableUdpHolePunching}
                subtitle={() => strings().advanced.disableUdpHolePunchingSubtitle}
                checked={() => state.flags.disableUdpHolePunching}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.disableUdpHolePunching = checked;
                    })
                }
            />
            <Switch
                id="et-disable-tcp-hole-punching"
                icon={<IconRadarLine />}
                title={strings().advanced.disableTcpHolePunching}
                subtitle={() => strings().advanced.disableTcpHolePunchingSubtitle}
                checked={() => state.flags.disableTcpHolePunching}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.disableTcpHolePunching = checked;
                    })
                }
            />
            <Switch
                id="et-disable-sym-hole-punching"
                icon={<IconRadarLine />}
                title={strings().advanced.disableSymmetricHolePunching}
                subtitle={() => strings().advanced.disableSymmetricHolePunchingSubtitle}
                checked={() => state.flags.disableSymmetricHolePunching}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.disableSymmetricHolePunching = checked;
                    })
                }
            />
            <Switch
                id="et-disable-upnp"
                icon={<IconRadarLine />}
                title={strings().advanced.disableUpnp}
                subtitle={() => strings().advanced.disableUpnpSubtitle}
                checked={() => state.flags.disableUpnp}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.disableUpnp = checked;
                    })
                }
            />
            <Switch
                id="et-bind-device"
                icon={<IconLinksLine />}
                title={strings().advanced.bindDevice}
                subtitle={() => strings().advanced.bindDeviceSubtitle}
                checked={() => state.flags.bindDevice}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.bindDevice = checked;
                    })
                }
            />
        </Section>
    );
}
