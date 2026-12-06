import IconComputerLine from '~icons/ri/computer-line';
import IconServerLine from '~icons/ri/server-line';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Section } from '../../common/Section';
import { Switch } from '../../common/Switch';
import { TextField } from '../../common/TextField';

export function ServicesSection() {
    const { controller, strings } = useConfigEditor();
    const { state, setState, errors, showAllErrors } = controller;

    const noTunConflict = () => !state.flags.noTun && (state.flags.acceptDns || state.flags.enableUdpBroadcastRelay);

    return (
        <Section
            sectionId="sec-services"
            title={strings().advanced.servicesTitle}
            description={strings().advanced.servicesDescription}
            icon={<IconServerLine />}
        >
            <TextField
                id="et-socks5-proxy"
                label={strings().advanced.socks5Proxy}
                helper={strings().advanced.socks5ProxyHelper}
                placeholder="socks5://127.0.0.1:1080"
                value={() => state.socks5Proxy}
                onInput={val =>
                    setState(draft => {
                        draft.socks5Proxy = val;
                    })
                }
                error={errors.socks5Proxy}
                showErrorAlways={showAllErrors}
                monospace
            />
            <TextField
                id="et-tun-device-name"
                label={strings().advanced.tunDeviceName}
                helper={strings().advanced.tunDeviceNameHelper}
                value={() => state.flags.deviceName}
                onInput={val =>
                    setState(draft => {
                        draft.flags.deviceName = val;
                    })
                }
            />
            <TextField
                id="et-netns"
                label={strings().advanced.netNamespace}
                helper={strings().advanced.netNamespaceHelper}
                value={() => state.netNamespace}
                onInput={val =>
                    setState(draft => {
                        draft.netNamespace = val;
                    })
                }
            />
            <Switch
                id="et-no-tun"
                icon={<IconComputerLine />}
                title={strings().advanced.noTun}
                subtitle={() => (noTunConflict() ? strings().advanced.noTunNeedsTun : strings().advanced.noTunSubtitle)}
                checked={() => state.flags.noTun}
                disabled={noTunConflict}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.noTun = checked;
                    })
                }
            />
        </Section>
    );
}
