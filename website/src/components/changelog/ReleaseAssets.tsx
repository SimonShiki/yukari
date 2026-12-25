import { createMemo, createSignal, For, onCleanup, Show } from 'solid-js';
import IconArrowDownSLine from '~icons/ri/arrow-down-s-line';
import IconCheckLine from '~icons/ri/check-line';
import IconDownload2Line from '~icons/ri/download-2-line';
import IconFileCopyLine from '~icons/ri/file-copy-line';
import { applyDownloadProxy } from '../../solidbase-theme/utils/download';
import type { UpdateAsset } from '../../updates/types';
import { describeAssetPlatform, formatAssetSize, groupReleaseAssets, normalizeSha256 } from './assets';
import type { ChangelogStrings } from './i18n';
import styles from './ReleaseAssets.module.css';

export interface ReleaseAssetsProps {
    assets: readonly UpdateAsset[];
    defaultOpen?: boolean;
    useMirror: () => boolean;
    strings: () => ChangelogStrings;
    onNotify: (message: string) => void;
}

export function ReleaseAssets(props: ReleaseAssetsProps) {
    const [copiedName, setCopiedName] = createSignal<string | null>(null);
    let timer: ReturnType<typeof setTimeout> | undefined;

    onCleanup(() => {
        if (timer) {
            clearTimeout(timer);
        }
    });

    const groups = createMemo(() => groupReleaseAssets(props.assets, props.strings()));

    const copyChecksum = async (name: string, digest: string) => {
        try {
            await navigator.clipboard.writeText(digest);
            setCopiedName(name);
            props.onNotify(props.strings().copiedSha256);
            if (timer) {
                clearTimeout(timer);
            }
            timer = setTimeout(() => setCopiedName(null), 1800);
        } catch (error) {
            console.error('Failed to copy SHA-256 digest:', error);
            props.onNotify(props.strings().copyFailed);
        }
    };

    return (
        <Show when={props.assets.length > 0}>
            <details class={styles.disclosure} open={props.defaultOpen}>
                <summary class={styles.summary}>
                    <IconArrowDownSLine class={styles.chevron} aria-hidden="true" />
                    <span>{props.strings().downloadsSummary(props.assets.length)}</span>
                </summary>

                <div class={styles.groups}>
                    <For each={groups()}>
                        {group => (
                            <div>
                                <p class={styles.groupTitle}>{group.label}</p>
                                <ul class={styles.list}>
                                    <For each={group.assets}>
                                        {asset => {
                                            const sha256 = normalizeSha256(asset.digest);
                                            const platform = describeAssetPlatform(asset.name);
                                            const href = () => applyDownloadProxy(asset.url, props.useMirror());
                                            const isCopied = () => copiedName() === asset.name;

                                            return (
                                                <li class={styles.row}>
                                                    <div class={styles.meta}>
                                                        <a
                                                            href={href()}
                                                            target="_blank"
                                                            rel="noopener noreferrer"
                                                            class={styles.downloadLink}
                                                        >
                                                            <IconDownload2Line aria-hidden="true" />
                                                            <span>{asset.name}</span>
                                                        </a>
                                                        <span class={styles.subMeta}>
                                                            {[platform, formatAssetSize(asset.size)]
                                                                .filter(Boolean)
                                                                .join(' · ')}
                                                        </span>
                                                    </div>

                                                    <Show when={sha256}>
                                                        {hash => (
                                                            <div class={styles.rowActions}>
                                                                <button
                                                                    type="button"
                                                                    class={styles.shaButton}
                                                                    title={`sha256:${hash()}`}
                                                                    aria-label={`${props.strings().copySha256} ${asset.name}`}
                                                                    onClick={() => copyChecksum(asset.name, hash())}
                                                                >
                                                                    <Show
                                                                        when={isCopied()}
                                                                        fallback={
                                                                            <IconFileCopyLine aria-hidden="true" />
                                                                        }
                                                                    >
                                                                        <IconCheckLine aria-hidden="true" />
                                                                    </Show>
                                                                    <span>
                                                                        {isCopied()
                                                                            ? props.strings().copiedSha256
                                                                            : `${hash().slice(0, 10)}…`}
                                                                    </span>
                                                                </button>
                                                            </div>
                                                        )}
                                                    </Show>
                                                </li>
                                            );
                                        }}
                                    </For>
                                </ul>
                            </div>
                        )}
                    </For>
                </div>
            </details>
        </Show>
    );
}
