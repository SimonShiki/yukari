import { createMemo, createSignal, For, Show } from 'solid-js';
import IconAddLine from '~icons/ri/add-line';
import IconBookmarkLine from '~icons/ri/bookmark-line';
import IconDeleteBinLine from '~icons/ri/delete-bin-line';
import IconEditLine from '~icons/ri/edit-line';
import IconGroupLine from '~icons/ri/group-line';
import IconKey2Line from '~icons/ri/key-2-line';
import type { PeerNode } from '../../../config-editor/model/types';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Button } from '../../common/Button';
import { Chip } from '../../common/Chip';
import { IconButton } from '../../common/IconButton';
import { Section } from '../../common/Section';
import styles from './ListRow.module.css';
import { PeerDialog } from './PeerDialog';
import { SharedNodesDialog } from './SharedNodesDialog';

export function PeersSection() {
    const { controller, strings } = useConfigEditor();
    const { state, upsertPeer, removePeer, addSharedNodes } = controller;

    const [peerDialogOpen, setPeerDialogOpen] = createSignal(false);
    const [editingPeer, setEditingPeer] = createSignal<PeerNode | null>(null);
    const [sharedDialogOpen, setSharedDialogOpen] = createSignal(false);

    const existingNames = createMemo(() => state.peers.map(p => p.name));
    const existingUrls = createMemo(() => new Set(state.peers.map(p => p.url)));

    const openAdd = () => {
        setEditingPeer(null);
        setPeerDialogOpen(true);
    };

    const openEdit = (peer: PeerNode) => {
        setEditingPeer(peer);
        setPeerDialogOpen(true);
    };

    return (
        <>
            <Section
                sectionId="sec-peers"
                title={strings().basic.peersTitle}
                description={strings().basic.peersDescription}
                icon={<IconGroupLine />}
                banner={
                    <Show when={state.peers.length === 0}>
                        <div class={styles.banner}>
                            <span>{strings().basic.noPeersWarning}</span>
                            <div class={styles.bannerActions}>
                                <Button
                                    variant="filled"
                                    size="compact"
                                    icon={<IconBookmarkLine />}
                                    onClick={() => setSharedDialogOpen(true)}
                                >
                                    {strings().basic.addSharedNode}
                                </Button>
                            </div>
                        </div>
                    </Show>
                }
                footer={
                    <>
                        <Button variant="tonal" icon={<IconAddLine />} onClick={openAdd}>
                            {strings().basic.addPeer}
                        </Button>
                        <Button
                            variant="outlined"
                            icon={<IconBookmarkLine />}
                            onClick={() => setSharedDialogOpen(true)}
                        >
                            {strings().basic.addSharedNode}
                        </Button>
                    </>
                }
            >
                <Show
                    when={state.peers.length > 0}
                    fallback={
                        <div class={styles.emptyRow}>
                            <IconGroupLine aria-hidden="true" />
                            <span>{strings().basic.noPeersConfigured}</span>
                        </div>
                    }
                >
                    <For each={state.peers}>
                        {peer => (
                            <div class={styles.entryRow}>
                                <div class={styles.entryMain}>
                                    <span class={styles.entryBadge} aria-hidden="true">
                                        <IconGroupLine />
                                    </span>
                                    <div class={styles.entryText}>
                                        <div class={styles.entryTitleRow}>
                                            <span class={styles.entryTitle}>{peer.name}</span>
                                            <Show when={peer.publicKey.trim().length > 0}>
                                                <Chip tone="primary" icon={<IconKey2Line />}>
                                                    {strings().basic.peerPinnedKey}
                                                </Chip>
                                            </Show>
                                        </div>
                                        <span class={styles.entrySub}>{peer.url}</span>
                                    </div>
                                </div>
                                <div class={styles.entryActions}>
                                    <IconButton label={strings().basic.editPeer} onClick={() => openEdit(peer)}>
                                        <IconEditLine />
                                    </IconButton>
                                    <IconButton
                                        label={strings().basic.deletePeer}
                                        danger
                                        onClick={() => removePeer(peer.uid)}
                                    >
                                        <IconDeleteBinLine />
                                    </IconButton>
                                </div>
                            </div>
                        )}
                    </For>
                </Show>
            </Section>

            <PeerDialog
                open={peerDialogOpen}
                editing={editingPeer}
                existingNames={existingNames}
                onClose={() => setPeerDialogOpen(false)}
                onSave={upsertPeer}
            />

            <SharedNodesDialog
                open={sharedDialogOpen}
                existingUrls={existingUrls}
                onClose={() => setSharedDialogOpen(false)}
                onAdd={addSharedNodes}
            />
        </>
    );
}
