import { createSignal, For, Show } from 'solid-js';
import IconAddCircleLine from '~icons/ri/add-circle-line';
import IconAddLine from '~icons/ri/add-line';
import IconCloseLine from '~icons/ri/close-line';
import IconDatabase2Line from '~icons/ri/database-2-line';
import IconDeleteBinLine from '~icons/ri/delete-bin-line';
import IconEditLine from '~icons/ri/edit-line';
import type { DnsRecord, DnsZone } from '../../../config-editor/model/types';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Button } from '../../common/Button';
import { Chip } from '../../common/Chip';
import { IconButton } from '../../common/IconButton';
import { Section } from '../../common/Section';
import { DnsRecordDialog } from './DnsRecordDialog';
import { DnsZoneDialog } from './DnsZoneDialog';
import styles from './ListRow.module.css';

export function DnsZonesSection() {
    const { controller, strings } = useConfigEditor();
    const { state, upsertDnsZone, removeDnsZone, upsertDnsRecord, removeDnsRecord } = controller;

    const [zoneDialogOpen, setZoneDialogOpen] = createSignal(false);
    const [editingZone, setEditingZone] = createSignal<DnsZone | null>(null);
    const [recordDialogOpen, setRecordDialogOpen] = createSignal(false);
    const [recordZoneUid, setRecordZoneUid] = createSignal('');
    const [editingRecord, setEditingRecord] = createSignal<DnsRecord | null>(null);

    const existingOrigins = () => state.dns.zones.map(z => z.origin);

    return (
        <Show when={state.flags.acceptDns || state.dns.zones.length > 0}>
            <Section
                sectionId="sec-dns-zones"
                title={strings().advanced.dnsZonesTitle}
                description={strings().advanced.dnsZonesDescription}
                icon={<IconDatabase2Line />}
                footer={
                    <Button
                        variant="tonal"
                        icon={<IconAddLine />}
                        onClick={() => {
                            setEditingZone(null);
                            setZoneDialogOpen(true);
                        }}
                    >
                        {strings().advanced.addDnsZone}
                    </Button>
                }
            >
                <Show
                    when={state.dns.zones.length > 0}
                    fallback={
                        <div class={styles.emptyRow} id="et-dns-zones" tabindex={-1}>
                            <IconDatabase2Line aria-hidden="true" />
                            <span>{strings().advanced.noDnsZones}</span>
                        </div>
                    }
                >
                    <For each={state.dns.zones}>
                        {zone => (
                            <div>
                                <div class={styles.entryRow}>
                                    <div class={styles.entryMain}>
                                        <span class={styles.entryBadge} aria-hidden="true">
                                            <IconDatabase2Line />
                                        </span>
                                        <div class={styles.entryText}>
                                            <span class={styles.entryTitle}>{zone.origin}</span>
                                            <Show when={zone.ttl}>
                                                <span class={styles.entrySub}>TTL {zone.ttl}s</span>
                                            </Show>
                                        </div>
                                    </div>
                                    <div class={styles.entryActions}>
                                        <IconButton
                                            label={strings().advanced.addDnsRecord}
                                            onClick={() => {
                                                setRecordZoneUid(zone.uid);
                                                setEditingRecord(null);
                                                setRecordDialogOpen(true);
                                            }}
                                        >
                                            <IconAddCircleLine />
                                        </IconButton>
                                        <IconButton
                                            label={strings().advanced.editDnsZone}
                                            onClick={() => {
                                                setEditingZone(zone);
                                                setZoneDialogOpen(true);
                                            }}
                                        >
                                            <IconEditLine />
                                        </IconButton>
                                        <IconButton
                                            label={strings().advanced.deleteDnsZone}
                                            danger
                                            onClick={() => removeDnsZone(zone.uid)}
                                        >
                                            <IconDeleteBinLine />
                                        </IconButton>
                                    </div>
                                </div>

                                <div class={styles.subList}>
                                    <Show
                                        when={zone.records.length > 0}
                                        fallback={
                                            <span class={styles.subRowSub}>{strings().advanced.noDnsRecords}</span>
                                        }
                                    >
                                        <For each={zone.records}>
                                            {rec => (
                                                <div class={styles.subRow}>
                                                    <div class={styles.subRowMain}>
                                                        <Chip tone="tonal">{rec.type}</Chip>
                                                        <div class={styles.subRowText}>
                                                            <span class={styles.subRowTitle}>{rec.name}</span>
                                                            <span class={styles.subRowSub}>
                                                                {rec.value}
                                                                {rec.ttl ? ` · TTL ${rec.ttl}s` : ''}
                                                            </span>
                                                        </div>
                                                    </div>
                                                    <div class={styles.entryActions}>
                                                        <IconButton
                                                            label={strings().advanced.editDnsRecord}
                                                            onClick={() => {
                                                                setRecordZoneUid(zone.uid);
                                                                setEditingRecord(rec);
                                                                setRecordDialogOpen(true);
                                                            }}
                                                        >
                                                            <IconEditLine />
                                                        </IconButton>
                                                        <IconButton
                                                            label={strings().advanced.deleteDnsRecord}
                                                            danger
                                                            onClick={() => removeDnsRecord(zone.uid, rec.uid)}
                                                        >
                                                            <IconCloseLine />
                                                        </IconButton>
                                                    </div>
                                                </div>
                                            )}
                                        </For>
                                    </Show>
                                </div>
                            </div>
                        )}
                    </For>
                </Show>
            </Section>

            <DnsZoneDialog
                open={zoneDialogOpen}
                editing={editingZone}
                existingOrigins={existingOrigins}
                onClose={() => setZoneDialogOpen(false)}
                onSave={upsertDnsZone}
            />

            <DnsRecordDialog
                open={recordDialogOpen}
                editing={editingRecord}
                onClose={() => setRecordDialogOpen(false)}
                onSave={(rec, uid) => upsertDnsRecord(recordZoneUid(), rec, uid)}
            />
        </Show>
    );
}
