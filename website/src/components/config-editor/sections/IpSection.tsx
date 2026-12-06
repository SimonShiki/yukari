import IconGlobalLine from '~icons/ri/global-line';
import IconRefreshLine from '~icons/ri/refresh-line';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Section } from '../../common/Section';
import { Switch } from '../../common/Switch';
import { TextField } from '../../common/TextField';

export function IpSection() {
    const { controller, strings } = useConfigEditor();
    const { state, setState, errors, showAllErrors } = controller;

    return (
        <Section
            sectionId="sec-ip"
            title={strings().basic.ipTitle}
            description={strings().basic.ipDescription}
            icon={<IconGlobalLine />}
        >
            <Switch
                id="et-dhcp"
                icon={<IconRefreshLine />}
                title={strings().basic.dhcp}
                subtitle={() => strings().basic.dhcpSubtitle}
                checked={() => state.dhcp}
                onChange={checked =>
                    setState(draft => {
                        draft.dhcp = checked;
                    })
                }
            />
            <TextField
                id="et-dhcp-ipv4-cidr"
                label={strings().basic.dhcpIpv4Cidr}
                helper={strings().basic.dhcpIpv4CidrHelper}
                placeholder="192.168.100.0/24"
                value={() => state.dhcpIpv4Cidr}
                disabled={() => !state.dhcp}
                onInput={val =>
                    setState(draft => {
                        draft.dhcpIpv4Cidr = val;
                    })
                }
                error={errors.dhcpIpv4Cidr}
                showErrorAlways={showAllErrors}
                monospace
            />
            <TextField
                id="et-ipv4"
                label={strings().basic.ipv4}
                helper={strings().basic.ipv4Helper}
                placeholder="10.144.144.1/24"
                value={() => state.ipv4}
                disabled={() => state.dhcp}
                onInput={val =>
                    setState(draft => {
                        draft.ipv4 = val;
                    })
                }
                error={errors.ipv4}
                showErrorAlways={showAllErrors}
                monospace
            />
            <Switch
                id="et-dhcpv6"
                icon={<IconRefreshLine />}
                title={strings().basic.dhcpv6}
                subtitle={() => strings().basic.dhcpv6Subtitle}
                checked={() => state.dhcpv6}
                onChange={checked =>
                    setState(draft => {
                        draft.dhcpv6 = checked;
                    })
                }
            />
            <TextField
                id="et-dhcp-ipv6-cidr"
                label={strings().basic.dhcpIpv6Cidr}
                helper={strings().basic.dhcpIpv6CidrHelper}
                placeholder="fd6b:8c2d:91e4::/64"
                value={() => state.dhcpIpv6Cidr}
                disabled={() => !state.dhcpv6}
                onInput={val =>
                    setState(draft => {
                        draft.dhcpIpv6Cidr = val;
                    })
                }
                error={errors.dhcpIpv6Cidr}
                showErrorAlways={showAllErrors}
                monospace
            />
            <TextField
                id="et-ipv6"
                label={strings().basic.ipv6}
                helper={strings().basic.ipv6Helper}
                placeholder="fd00::1/64"
                value={() => state.ipv6}
                disabled={() => state.dhcpv6}
                onInput={val =>
                    setState(draft => {
                        draft.ipv6 = val;
                    })
                }
                error={errors.ipv6}
                showErrorAlways={showAllErrors}
                monospace
            />
        </Section>
    );
}
