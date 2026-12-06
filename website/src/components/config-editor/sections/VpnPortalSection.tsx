import { createSignal, For, Show } from 'solid-js';
import IconAddLine from '~icons/ri/add-line';
import IconDeleteBinLine from '~icons/ri/delete-bin-line';
import IconEditLine from '~icons/ri/edit-line';
import IconLockLine from '~icons/ri/lock-line';
import type { VpnPortalClient } from '../../../config-editor/model/types';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Button } from '../../common/Button';
import { Chip } from '../../common/Chip';
import { IconButton } from '../../common/IconButton';
import { Section } from '../../common/Section';
import { Switch } from '../../common/Switch';
import { TextField } from '../../common/TextField';
import styles from './ListRow.module.css';
import { VpnPortalClientDialog } from './VpnPortalClientDialog';

export function VpnPortalSection() {
    const { controller, strings } = useConfigEditor();
    const {
        state,
        setState,
        errors,
        showAllErrors,
        setVpnPortalEnabled,
        generateWireguardKey,
        upsertVpnPortalClient,
        removeVpnPortalClient
    } = controller;

    const [clientDialogOpen, setClientDialogOpen] = createSignal(false);
    const [editingClient, setEditingClient] = createSignal<VpnPortalClient | null>(null);

    return (
        <>
            <Section
                sectionId="sec-vpn-portal"
                title={strings().advanced.vpnPortalTitle}
                description={strings().advanced.vpnPortalDescription}
                icon={<IconLockLine />}
                collapsible
                footer={
                    <Button
                        variant="tonal"
                        icon={<IconAddLine />}
                        onClick={() => {
                            setEditingClient(null);
                            setClientDialogOpen(true);
                        }}
                    >
                        {strings().advanced.addVpnClient}
                    </Button>
                }
            >
                <Switch
                    id="et-vpn-portal-enabled"
                    icon={<IconLockLine />}
                    title={strings().advanced.enableVpnPortal}
                    subtitle={() => strings().advanced.enableVpnPortalSubtitle}
                    checked={() => state.vpnPortal.enabled}
                    onChange={setVpnPortalEnabled}
                />
                <TextField
                    id="et-wireguard-listen"
                    label={strings().advanced.wireguardListen}
                    helper={strings().advanced.wireguardListenHelper}
                    placeholder="0.0.0.0:22022"
                    value={() => state.vpnPortal.wireguardListen}
                    disabled={() => !state.vpnPortal.enabled}
                    onInput={val =>
                        setState(draft => {
                            draft.vpnPortal.configured = true;
                            draft.vpnPortal.wireguardListen = val;
                        })
                    }
                    error={errors.wireguardListen}
                    showErrorAlways={showAllErrors}
                    monospace
                />
                <TextField
                    id="et-wireguard-private-key"
                    label={strings().advanced.wireguardPrivateKey}
                    helper={strings().advanced.wireguardPrivateKeyHelper}
                    value={() => state.vpnPortal.wireguardPrivateKey}
                    disabled={() => !state.vpnPortal.enabled}
                    onInput={val =>
                        setState(draft => {
                            draft.vpnPortal.configured = true;
                            draft.vpnPortal.wireguardPrivateKey = val;
                        })
                    }
                    error={errors.wireguardPrivateKey}
                    showErrorAlways={showAllErrors}
                    obfuscated
                    showLabel={strings().advanced.showPrivateKey}
                    hideLabel={strings().advanced.hidePrivateKey}
                    generateLabel={strings().advanced.generateKeyPair}
                    onGenerate={generateWireguardKey}
                    monospace
                />

                <Show
                    when={state.vpnPortal.clients.length > 0}
                    fallback={
                        <div class={styles.emptyRow}>
                            <IconLockLine aria-hidden="true" />
                            <span>{strings().advanced.noVpnClients}</span>
                        </div>
                    }
                >
                    <For each={state.vpnPortal.clients}>
                        {client => (
                            <div class={styles.entryRow}>
                                <div class={styles.entryMain}>
                                    <span class={styles.entryBadge} aria-hidden="true">
                                        <IconLockLine />
                                    </span>
                                    <div class={styles.entryText}>
                                        <div class={styles.entryTitleRow}>
                                            <span class={styles.entryTitle}>{client.name}</span>
                                            <For each={client.groups}>{g => <Chip tone="outlined">{g}</Chip>}</For>
                                        </div>
                                        <span class={styles.entrySub}>{client.virtualIp}</span>
                                    </div>
                                </div>
                                <div class={styles.entryActions}>
                                    <IconButton
                                        label={strings().advanced.editVpnClient}
                                        onClick={() => {
                                            setEditingClient(client);
                                            setClientDialogOpen(true);
                                        }}
                                    >
                                        <IconEditLine />
                                    </IconButton>
                                    <IconButton
                                        label={strings().page.delete}
                                        danger
                                        onClick={() => removeVpnPortalClient(client.uid)}
                                    >
                                        <IconDeleteBinLine />
                                    </IconButton>
                                </div>
                            </div>
                        )}
                    </For>
                </Show>
            </Section>

            <VpnPortalClientDialog
                open={clientDialogOpen}
                editing={editingClient}
                onClose={() => setClientDialogOpen(false)}
                onSave={upsertVpnPortalClient}
            />
        </>
    );
}
