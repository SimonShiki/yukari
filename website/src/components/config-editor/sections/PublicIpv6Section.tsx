import IconGlobalLine from '~icons/ri/global-line';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Section } from '../../common/Section';
import { Switch } from '../../common/Switch';
import { TextField } from '../../common/TextField';

export function PublicIpv6Section() {
    const { controller, strings } = useConfigEditor();
    const { state, setState, errors, showAllErrors } = controller;

    return (
        <Section
            sectionId="sec-public-ipv6"
            title={strings().advanced.publicIpv6Title}
            description={strings().advanced.publicIpv6Description}
            icon={<IconGlobalLine />}
            collapsible
        >
            <Switch
                id="et-ipv6-public-auto"
                icon={<IconGlobalLine />}
                title={strings().advanced.autoPublicIpv6}
                subtitle={() => strings().advanced.autoPublicIpv6Subtitle}
                checked={() => state.ipv6PublicAddressAuto}
                onChange={checked =>
                    setState(draft => {
                        draft.ipv6PublicAddressAuto = checked;
                    })
                }
            />
            <Switch
                id="et-ipv6-public-provider"
                icon={<IconGlobalLine />}
                title={strings().advanced.sharePublicIpv6}
                subtitle={() => strings().advanced.sharePublicIpv6Subtitle}
                checked={() => state.ipv6PublicAddressProvider}
                onChange={checked =>
                    setState(draft => {
                        draft.ipv6PublicAddressProvider = checked;
                    })
                }
            />
            <TextField
                id="et-ipv6-public-prefix"
                label={strings().advanced.sharedSubnet}
                helper={strings().advanced.sharedSubnetHelper}
                placeholder="2001:db8::/64"
                value={() => state.ipv6PublicAddressPrefix}
                onInput={val =>
                    setState(draft => {
                        draft.ipv6PublicAddressPrefix = val;
                    })
                }
                error={errors.ipv6PublicPrefix}
                showErrorAlways={showAllErrors}
                monospace
            />
        </Section>
    );
}
