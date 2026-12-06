import { Show } from 'solid-js';
import IconKey2Line from '~icons/ri/key-2-line';
import IconShieldKeyholeLine from '~icons/ri/shield-keyhole-line';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Section } from '../../common/Section';
import { Switch } from '../../common/Switch';
import { TextField } from '../../common/TextField';

export function SecuritySection() {
    const { controller, strings } = useConfigEditor();
    const { state, errors, showAllErrors, setSecureMode, generateKeyPair, setPrivateKey, copyText } = controller;

    return (
        <Section
            sectionId="sec-security"
            title={strings().advanced.securityTitle}
            description={strings().advanced.securityDescription}
            icon={<IconShieldKeyholeLine />}
        >
            <Switch
                id="et-secure-mode"
                icon={<IconKey2Line />}
                title={strings().advanced.secureMode}
                subtitle={() => strings().advanced.secureModeSubtitle}
                checked={() => state.secureMode.enabled}
                onChange={setSecureMode}
            />
            <Show when={state.secureMode.enabled}>
                <TextField
                    id="et-private-key"
                    label={strings().advanced.privateKey}
                    helper={strings().advanced.privateKeyHelper}
                    value={() => state.secureMode.localPrivateKey}
                    onInput={setPrivateKey}
                    error={errors.privateKey}
                    showErrorAlways={showAllErrors}
                    obfuscated
                    showLabel={strings().advanced.showPrivateKey}
                    hideLabel={strings().advanced.hidePrivateKey}
                    generateLabel={strings().advanced.generateKeyPair}
                    onGenerate={generateKeyPair}
                    monospace
                />
                <TextField
                    id="et-public-key"
                    label={strings().advanced.publicKey}
                    helper={strings().advanced.publicKeyHelper}
                    value={() => state.secureMode.localPublicKey}
                    onInput={() => {}}
                    readOnly
                    obfuscated
                    showLabel={strings().advanced.showPublicKey}
                    hideLabel={strings().advanced.hidePublicKey}
                    copyLabel={strings().advanced.copyPublicKey}
                    onCopy={() => {
                        copyText(state.secureMode.localPublicKey, strings().advanced.publicKeyCopied);
                    }}
                    monospace
                />
            </Show>
        </Section>
    );
}
