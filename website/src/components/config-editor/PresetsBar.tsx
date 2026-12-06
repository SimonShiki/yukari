import { For, type Element as SolidElement } from 'solid-js';
import IconFlashlightLine from '~icons/ri/flashlight-line';
import IconHome4Line from '~icons/ri/home-4-line';
import IconRouterLine from '~icons/ri/router-line';
import IconServerLine from '~icons/ri/server-line';
import IconShieldKeyholeLine from '~icons/ri/shield-keyhole-line';
import IconSpeedUpLine from '~icons/ri/speed-up-line';
import {
    OPTIMIZER_DEFINITIONS,
    PRESET_DEFINITIONS,
    type OptimizerId,
    type PresetId
} from '../../config-editor/model/presets';
import { useConfigEditor } from '../../config-editor/store/context';
import Ripple from '../../solidbase-theme/components/Ripple';
import { AssistChip, Chip } from '../common/Chip';
import styles from './PresetsBar.module.css';

function presetIcon(id: PresetId): SolidElement {
    switch (id) {
        case 'home-device':
            return <IconHome4Line />;
        case 'shared-node':
            return <IconServerLine />;
        case 'lan-gateway':
            return <IconRouterLine />;
        case 'low-latency':
            return <IconFlashlightLine />;
        case 'high-bandwidth':
            return <IconSpeedUpLine />;
        case 'high-security':
            return <IconShieldKeyholeLine />;
    }
}

function optimizerIcon(id: OptimizerId): SolidElement {
    switch (id) {
        case 'opt-latency':
            return <IconFlashlightLine />;
        case 'opt-bandwidth':
            return <IconSpeedUpLine />;
        case 'opt-security':
            return <IconShieldKeyholeLine />;
        case 'opt-private-relay':
            return <IconServerLine />;
    }
}

export function PresetsBar() {
    const { controller, strings } = useConfigEditor();
    const { activePresetId, preserveIdentity, setPreserveIdentity, applyPreset, applyOptimizer } = controller;

    return (
        <section class={styles.container} aria-labelledby="presets-heading">
            <div class={styles.topRow}>
                <div class={styles.headingGroup}>
                    <h2 id="presets-heading" class={styles.heading}>
                        {strings().presets.heading}
                    </h2>
                    <p class={styles.description}>{strings().presets.description}</p>
                </div>

                <label class={styles.preserveToggle} title={strings().presets.preserveIdentityHint}>
                    <input
                        type="checkbox"
                        checked={preserveIdentity()}
                        onChange={e => setPreserveIdentity(e.currentTarget.checked)}
                    />
                    <span>{strings().presets.preserveIdentity}</span>
                </label>
            </div>

            <div class={styles.presetGrid}>
                <For each={PRESET_DEFINITIONS}>
                    {preset => {
                        const copy = () => strings().presets.items[preset.id];
                        const isActive = () => activePresetId() === preset.id;
                        return (
                            <button
                                type="button"
                                class={{
                                    [styles.presetCard]: true,
                                    [styles.presetCardActive]: isActive()
                                }}
                                onClick={() => applyPreset(preset.id)}
                            >
                                <Ripple />
                                <span class={styles.presetInner}>
                                    <span class={styles.presetHeader}>
                                        {presetIcon(preset.id)}
                                        <span>{copy().title}</span>
                                    </span>
                                    <p class={styles.presetSummary}>{copy().summary}</p>
                                    <span class={styles.presetBadges}>
                                        <For each={copy().badges}>
                                            {badge => <Chip tone={isActive() ? 'tonal' : 'outlined'}>{badge}</Chip>}
                                        </For>
                                    </span>
                                </span>
                            </button>
                        );
                    }}
                </For>
            </div>

            <div class={styles.optimizersRow}>
                <span class={styles.optimizersLabel}>{strings().presets.optimizersHeading}</span>
                <For each={OPTIMIZER_DEFINITIONS}>
                    {opt => {
                        const copy = () => strings().presets.optimizers[opt.id];
                        return (
                            <AssistChip
                                icon={optimizerIcon(opt.id)}
                                title={copy().hint}
                                onClick={() => applyOptimizer(opt.id)}
                            >
                                {copy().label}
                            </AssistChip>
                        );
                    }}
                </For>
            </div>
        </section>
    );
}
