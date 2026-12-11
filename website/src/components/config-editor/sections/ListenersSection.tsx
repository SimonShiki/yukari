import { createSignal, For, Show } from 'solid-js';
import IconAddLine from '~icons/ri/add-line';
import IconBroadcastLine from '~icons/ri/broadcast-line';
import IconDeleteBinLine from '~icons/ri/delete-bin-line';
import IconEditLine from '~icons/ri/edit-line';
import type { ListenerEntry } from '../../../config-editor/model/types';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Button } from '../../common/Button';
import { IconButton } from '../../common/IconButton';
import { Section } from '../../common/Section';
import { ListenerDialog } from './ListenerDialog';
import styles from './ListRow.module.css';

export interface ListenersSectionProps {
    list: 'listeners' | 'mappedListeners';
    sectionId: string;
    title: () => string;
    description: () => string;
    collapsible?: boolean;
}

export function ListenersSection(props: ListenersSectionProps) {
    const { controller, strings } = useConfigEditor();
    const { state, upsertListener, removeListener } = controller;

    const [dialogOpen, setDialogOpen] = createSignal(false);
    const [editing, setEditing] = createSignal<ListenerEntry | null>(null);

    const items = () => state[props.list];

    return (
        <>
            <Section
                sectionId={props.sectionId}
                title={props.title()}
                description={props.description()}
                icon={<IconBroadcastLine />}
                collapsible={props.collapsible}
                footer={
                    <>
                        <Show when={props.list === 'listeners'}>
                            <Button
                                variant="outlined"
                                size="compact"
                                onClick={() => upsertListener('listeners', 'tcp://0.0.0.0:11010')}
                            >
                                {strings().advanced.quickAddTcp}
                            </Button>
                            <Button
                                variant="outlined"
                                size="compact"
                                onClick={() => upsertListener('listeners', 'udp://0.0.0.0:11010')}
                            >
                                {strings().advanced.quickAddUdp}
                            </Button>
                        </Show>
                        <Button
                            variant="tonal"
                            icon={<IconAddLine />}
                            onClick={() => {
                                setEditing(null);
                                setDialogOpen(true);
                            }}
                        >
                            {strings().advanced.addListener}
                        </Button>
                    </>
                }
            >
                <Show
                    when={items().length > 0}
                    fallback={
                        <div class={styles.emptyRow}>
                            <IconBroadcastLine aria-hidden="true" />
                            <span>{strings().advanced.noListeners}</span>
                        </div>
                    }
                >
                    <For each={items()}>
                        {entry => (
                            <div class={styles.entryRow}>
                                <div class={styles.entryMain}>
                                    <span class={styles.entryBadge} aria-hidden="true">
                                        <IconBroadcastLine />
                                    </span>
                                    <div class={styles.entryText}>
                                        <span class={styles.entryTitle}>{entry.uri}</span>
                                    </div>
                                </div>
                                <div class={styles.entryActions}>
                                    <IconButton
                                        label={strings().advanced.editListener}
                                        onClick={() => {
                                            setEditing(entry);
                                            setDialogOpen(true);
                                        }}
                                    >
                                        <IconEditLine />
                                    </IconButton>
                                    <IconButton
                                        label={strings().advanced.deleteListener}
                                        danger
                                        onClick={() => removeListener(props.list, entry.uid)}
                                    >
                                        <IconDeleteBinLine />
                                    </IconButton>
                                </div>
                            </div>
                        )}
                    </For>
                </Show>
            </Section>

            <ListenerDialog
                open={dialogOpen}
                editing={editing}
                allowDynamicPort={props.list === 'listeners'}
                onClose={() => setDialogOpen(false)}
                onSave={(uri, uid) => upsertListener(props.list, uri, uid)}
            />
        </>
    );
}
