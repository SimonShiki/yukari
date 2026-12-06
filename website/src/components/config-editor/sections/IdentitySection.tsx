import IconFingerprintLine from '~icons/ri/fingerprint-line';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Section } from '../../common/Section';
import { TextField } from '../../common/TextField';

export function IdentitySection() {
    const { controller, strings } = useConfigEditor();
    const { state, setState, errors, showAllErrors, generateSecret } = controller;

    return (
        <Section
            sectionId="sec-identity"
            title={strings().basic.identityTitle}
            description={strings().basic.identityDescription}
            icon={<IconFingerprintLine />}
        >
            <TextField
                id="et-network-name"
                label={strings().basic.networkName}
                helper={strings().basic.networkNameHelper}
                value={() => state.networkName}
                onInput={val =>
                    setState(draft => {
                        draft.networkName = val;
                    })
                }
                error={errors.networkName}
                showErrorAlways={showAllErrors}
                required
            />
            <TextField
                id="et-hostname"
                label={strings().basic.hostname}
                helper={strings().basic.hostnameHelper}
                maxLength={32}
                value={() => state.hostname}
                onInput={val =>
                    setState(draft => {
                        draft.hostname = val;
                    })
                }
                error={errors.hostname}
                showErrorAlways={showAllErrors}
            />
            <TextField
                id="et-network-secret"
                label={strings().basic.networkSecret}
                helper={strings().basic.networkSecretHelper}
                value={() => state.networkSecret}
                onInput={val =>
                    setState(draft => {
                        draft.networkSecret = val;
                    })
                }
                obfuscated
                showLabel={strings().basic.showSecret}
                hideLabel={strings().basic.hideSecret}
                generateLabel={strings().basic.generateSecret}
                onGenerate={generateSecret}
                monospace
            />
        </Section>
    );
}
