import { createSignal, For, Show } from 'solid-js';
import IconAddLine from '~icons/ri/add-line';
import IconDeleteBinLine from '~icons/ri/delete-bin-line';
import IconEditLine from '~icons/ri/edit-line';
import IconRouterLine from '~icons/ri/router-line';
import IconShareForwardLine from '~icons/ri/share-forward-line';
import { formatProxyNetwork } from '../../../config-editor/model/lineFormats';
import type { ProxyNetwork } from '../../../config-editor/model/types';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Button } from '../../common/Button';
import { Chip } from '../../common/Chip';
import { IconButton } from '../../common/IconButton';
import { Section } from '../../common/Section';
import { Switch } from '../../common/Switch';
import { TextField } from '../../common/TextField';
import styles from './ListRow.module.css';
import { ProxyNetworkDialog } from './ProxyNetworkDialog';

export function RoutingSection() {
    const { controller, strings } = useConfigEditor();
    const { state, setState, errors, showAllErrors, upsertProxyNetwork, removeProxyNetwork } = controller;

    const [dialogOpen, setDialogOpen] = createSignal(false);
    const [editing, setEditing] = createSignal<ProxyNetwork | null>(null);

    return (
        <>
            <Section
                sectionId="sec-routing"
                title={strings().advanced.routingTitle}
                description={strings().advanced.routingDescription}
                icon={<IconRouterLine />}
                footer={
                    <Button
                        variant="tonal"
                        icon={<IconAddLine />}
                        onClick={() => {
                            setEditing(null);
                            setDialogOpen(true);
                        }}
                    >
                        {strings().advanced.addSubnetProxy}
                    </Button>
                }
            >
                <Show
                    when={state.proxyNetworks.length > 0}
                    fallback={
                        <div class={styles.emptyRow}>
                            <IconRouterLine aria-hidden="true" />
                            <span>{strings().advanced.noSubnetProxies}</span>
                        </div>
                    }
                >
                    <For each={state.proxyNetworks}>
                        {proxy => (
                            <div class={styles.entryRow}>
                                <div class={styles.entryMain}>
                                    <span class={styles.entryBadge} aria-hidden="true">
                                        <IconRouterLine />
                                    </span>
                                    <div class={styles.entryText}>
                                        <div class={styles.entryTitleRow}>
                                            <span class={styles.entryTitle}>{formatProxyNetwork(proxy)}</span>
                                            <For each={proxy.allow}>
                                                {group => <Chip tone="outlined">{group}</Chip>}
                                            </For>
                                        </div>
                                    </div>
                                </div>
                                <div class={styles.entryActions}>
                                    <IconButton
                                        label={strings().advanced.editSubnetProxy}
                                        onClick={() => {
                                            setEditing(proxy);
                                            setDialogOpen(true);
                                        }}
                                    >
                                        <IconEditLine />
                                    </IconButton>
                                    <IconButton
                                        label={strings().page.delete}
                                        danger
                                        onClick={() => removeProxyNetwork(proxy.uid)}
                                    >
                                        <IconDeleteBinLine />
                                    </IconButton>
                                </div>
                            </div>
                        )}
                    </For>
                </Show>

                <Switch
                    id="et-enable-exit-node"
                    icon={<IconShareForwardLine />}
                    title={strings().advanced.enableExitNode}
                    subtitle={() => strings().advanced.enableExitNodeSubtitle}
                    checked={() => state.flags.enableExitNode}
                    onChange={checked =>
                        setState(draft => {
                            draft.flags.enableExitNode = checked;
                        })
                    }
                />
                <TextField
                    id="et-manual-routes"
                    label={strings().advanced.manualRoutes}
                    helper={strings().advanced.manualRoutesHelper}
                    placeholder="192.168.0.0/16"
                    value={() => state.routesText}
                    onInput={val =>
                        setState(draft => {
                            draft.routesText = val;
                        })
                    }
                    error={errors.routes}
                    showErrorAlways={showAllErrors}
                    multiline
                    rows={3}
                    monospace
                />
                <TextField
                    id="et-exit-nodes"
                    label={strings().advanced.exitNodes}
                    helper={strings().advanced.exitNodesHelper}
                    placeholder="10.144.144.1"
                    value={() => state.exitNodesText}
                    onInput={val =>
                        setState(draft => {
                            draft.exitNodesText = val;
                        })
                    }
                    error={errors.exitNodes}
                    showErrorAlways={showAllErrors}
                    multiline
                    rows={3}
                    monospace
                />
                <Switch
                    id="et-system-forwarding"
                    icon={<IconRouterLine />}
                    title={strings().advanced.systemForwarding}
                    subtitle={() => strings().advanced.systemForwardingSubtitle}
                    checked={() => state.flags.proxyForwardBySystem}
                    onChange={checked =>
                        setState(draft => {
                            draft.flags.proxyForwardBySystem = checked;
                        })
                    }
                />
                <TextField
                    id="et-port-forwards"
                    label={strings().advanced.portForwarding}
                    helper={strings().advanced.portForwardingHelper}
                    placeholder="udp://0.0.0.0:12345/10.144.144.2:23456"
                    value={() => state.portForwardsText}
                    onInput={val =>
                        setState(draft => {
                            draft.portForwardsText = val;
                        })
                    }
                    error={errors.portForwards}
                    showErrorAlways={showAllErrors}
                    multiline
                    rows={3}
                    monospace
                />
            </Section>

            <ProxyNetworkDialog
                open={dialogOpen}
                editing={editing}
                onClose={() => setDialogOpen(false)}
                onSave={upsertProxyNetwork}
            />
        </>
    );
}
