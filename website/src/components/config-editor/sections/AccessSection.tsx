import IconLockLine from '~icons/ri/lock-line';
import IconShieldLine from '~icons/ri/shield-line';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Section } from '../../common/Section';
import { Switch } from '../../common/Switch';
import { TextField } from '../../common/TextField';

export function AccessSection() {
    const { controller, strings } = useConfigEditor();
    const { state, setState, errors, showAllErrors } = controller;

    return (
        <Section
            sectionId="sec-access"
            title={strings().advanced.accessTitle}
            description={strings().advanced.accessDescription}
            icon={<IconShieldLine />}
            collapsible
        >
            <Switch
                id="et-private-mode"
                icon={<IconLockLine />}
                title={strings().advanced.privateMode}
                subtitle={() => strings().advanced.privateModeSubtitle}
                checked={() => state.flags.privateMode}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.privateMode = checked;
                    })
                }
            />
            <TextField
                id="et-tcp-whitelist"
                label={strings().advanced.tcpWhitelist}
                helper={strings().advanced.tcpWhitelistHelper}
                placeholder={'80\n8000-9000'}
                value={() => state.tcpWhitelistText}
                onInput={val =>
                    setState(draft => {
                        draft.tcpWhitelistText = val;
                    })
                }
                error={errors.tcpWhitelist}
                showErrorAlways={showAllErrors}
                multiline
                rows={3}
                monospace
            />
            <TextField
                id="et-udp-whitelist"
                label={strings().advanced.udpWhitelist}
                helper={strings().advanced.udpWhitelistHelper}
                placeholder={'53\n5000-6000'}
                value={() => state.udpWhitelistText}
                onInput={val =>
                    setState(draft => {
                        draft.udpWhitelistText = val;
                    })
                }
                error={errors.udpWhitelist}
                showErrorAlways={showAllErrors}
                multiline
                rows={3}
                monospace
            />
            <TextField
                id="et-acl-toml"
                label={strings().advanced.aclToml}
                helper={strings().advanced.aclTomlHelper}
                placeholder={'# [[rules]]\n# action = "allow"'}
                value={() => state.aclTomlText}
                onInput={val =>
                    setState(draft => {
                        draft.aclTomlText = val;
                    })
                }
                error={errors.aclToml}
                showErrorAlways={showAllErrors}
                multiline
                rows={4}
                monospace
            />
        </Section>
    );
}
