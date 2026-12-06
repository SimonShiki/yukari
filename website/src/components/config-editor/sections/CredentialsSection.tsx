import { createSignal, For, Show } from 'solid-js';
import IconAddLine from '~icons/ri/add-line';
import IconDeleteBinLine from '~icons/ri/delete-bin-line';
import IconEditLine from '~icons/ri/edit-line';
import IconSecurePaymentLine from '~icons/ri/secure-payment-line';
import type { ManagedCredential } from '../../../config-editor/model/types';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Button } from '../../common/Button';
import { Chip } from '../../common/Chip';
import { IconButton } from '../../common/IconButton';
import { Section } from '../../common/Section';
import { TextField } from '../../common/TextField';
import styles from './ListRow.module.css';
import { ManagedCredentialDialog } from './ManagedCredentialDialog';

export function CredentialsSection() {
    const { controller, strings } = useConfigEditor();
    const { state, setState, upsertCredential, removeCredential } = controller;

    const [dialogOpen, setDialogOpen] = createSignal(false);
    const [editing, setEditing] = createSignal<ManagedCredential | null>(null);

    return (
        <>
            <Section
                sectionId="sec-credentials"
                title={strings().advanced.credentialsTitle}
                description={strings().advanced.credentialsDescription}
                icon={<IconSecurePaymentLine />}
                collapsible
                footer={
                    <Button
                        variant="tonal"
                        icon={<IconAddLine />}
                        onClick={() => {
                            setEditing(null);
                            setDialogOpen(true);
                        }}
                    >
                        {strings().advanced.addCredential}
                    </Button>
                }
            >
                <TextField
                    id="et-credential-file"
                    label={strings().advanced.credentialFile}
                    helper={strings().advanced.credentialFileHelper}
                    value={() => state.credentialFile}
                    onInput={val =>
                        setState(draft => {
                            draft.credentialFile = val;
                        })
                    }
                    monospace
                />

                <Show
                    when={state.managedCredentials.length > 0}
                    fallback={
                        <div class={styles.emptyRow}>
                            <IconSecurePaymentLine aria-hidden="true" />
                            <span>{strings().advanced.noCredentials}</span>
                        </div>
                    }
                >
                    <For each={state.managedCredentials}>
                        {cred => (
                            <div class={styles.entryRow}>
                                <div class={styles.entryMain}>
                                    <span class={styles.entryBadge} aria-hidden="true">
                                        <IconSecurePaymentLine />
                                    </span>
                                    <div class={styles.entryText}>
                                        <div class={styles.entryTitleRow}>
                                            <span class={styles.entryTitle}>{cred.id}</span>
                                            <For each={cred.groups}>{g => <Chip tone="outlined">{g}</Chip>}</For>
                                        </div>
                                        <span class={styles.entrySub}>
                                            exp={cred.expiryUnix || '0'}
                                            {cred.allowRelay ? ' · relay' : ''}
                                            {cred.reusable ? ' · reusable' : ''}
                                        </span>
                                    </div>
                                </div>
                                <div class={styles.entryActions}>
                                    <IconButton
                                        label={strings().advanced.editCredential}
                                        onClick={() => {
                                            setEditing(cred);
                                            setDialogOpen(true);
                                        }}
                                    >
                                        <IconEditLine />
                                    </IconButton>
                                    <IconButton
                                        label={strings().page.delete}
                                        danger
                                        onClick={() => removeCredential(cred.uid)}
                                    >
                                        <IconDeleteBinLine />
                                    </IconButton>
                                </div>
                            </div>
                        )}
                    </For>
                </Show>
            </Section>

            <ManagedCredentialDialog
                open={dialogOpen}
                editing={editing}
                onClose={() => setDialogOpen(false)}
                onSave={upsertCredential}
            />
        </>
    );
}
