import { createMemo, For, Show } from 'solid-js';
import IconCheckLine from '~icons/ri/check-line';
import IconCodeSSlashLine from '~icons/ri/code-s-slash-line';
import IconDownload2Line from '~icons/ri/download-2-line';
import IconErrorWarningLine from '~icons/ri/error-warning-line';
import IconFileCopyLine from '~icons/ri/file-copy-line';
import IconInformationLine from '~icons/ri/information-line';
import { useConfigEditor } from '../../config-editor/store/context';
import { Button } from '../common/Button';
import { Chip } from '../common/Chip';
import styles from './TomlPreviewPane.module.css';

export function TomlPreviewPane() {
    const { controller, strings } = useConfigEditor();
    const { tomlOutput, errorEntries, unknownKeyCount, copyToml, downloadToml, jumpToField } = controller;

    const lineCount = createMemo(() => tomlOutput().split('\n').length);

    return (
        <aside class={styles.card} aria-label={strings().preview.title}>
            <div class={styles.header}>
                <div class={styles.titleGroup}>
                    <IconCodeSSlashLine class={styles.titleIcon} aria-hidden="true" />
                    <h2 class={styles.title}>{strings().preview.title}</h2>
                </div>
                <div class={styles.actions}>
                    <Button variant="outlined" size="compact" icon={<IconFileCopyLine />} onClick={copyToml}>
                        {strings().page.copyToml}
                    </Button>
                    <Button variant="filled" size="compact" icon={<IconDownload2Line />} onClick={downloadToml}>
                        {strings().page.downloadToml}
                    </Button>
                </div>
            </div>

            <div class={styles.statusRow}>
                <Show
                    when={errorEntries().length === 0}
                    fallback={
                        <Chip tone="error" icon={<IconErrorWarningLine />}>
                            {strings().preview.issuesBadge.replace('{count}', String(errorEntries().length))}
                        </Chip>
                    }
                >
                    <Chip tone="tonal" icon={<IconCheckLine />}>
                        {strings().preview.validBadge}
                    </Chip>
                </Show>

                <Show when={unknownKeyCount() > 0}>
                    <Chip tone="outlined" icon={<IconInformationLine />}>
                        {strings().page.unknownKeysPreserved.replace('{count}', String(unknownKeyCount()))}
                    </Chip>
                </Show>
            </div>

            <Show when={errorEntries().length > 0}>
                <div class={styles.errorList}>
                    <For each={errorEntries()}>
                        {entry => (
                            <button
                                type="button"
                                class={styles.errorItem}
                                onClick={() => jumpToField(entry.id, entry.tab, entry.sectionId)}
                            >
                                <span class={styles.errorField}>{entry.label}</span>
                                <span>{entry.message}</span>
                            </button>
                        )}
                    </For>
                </div>
            </Show>

            <pre class={styles.codeScroll}>
                <code>{tomlOutput()}</code>
            </pre>

            <div class={styles.footer}>
                <span>{strings().preview.lineCount.replace('{count}', String(lineCount()))}</span>
                <Show when={errorEntries().length === 0}>
                    <span>{strings().preview.noIssues}</span>
                </Show>
            </div>
        </aside>
    );
}
