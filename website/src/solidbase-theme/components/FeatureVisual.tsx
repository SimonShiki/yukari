import { Match, Switch } from 'solid-js';
import AiAssistantVisual from './feature-visuals/AiAssistantVisual';
import CrossPlatformVisual from './feature-visuals/CrossPlatformVisual';
import EasyTierMeshVisual from './feature-visuals/EasyTierMeshVisual';
import FountainShareVisual from './feature-visuals/FountainShareVisual';
import NatTraversalVisual from './feature-visuals/NatTraversalVisual';
import styles from './FeatureVisual.module.css';

export type FeatureKind = 'cross-platform' | 'nat-traversal' | 'features' | 'qr-share' | 'ai-assistant';

interface FeatureVisualProps {
    kind: FeatureKind;
}

export default function FeatureVisual(props: FeatureVisualProps) {
    return (
        <div class={`${styles.stage} feature-stage`} aria-hidden="true">
            <Switch fallback={<CrossPlatformVisual />}>
                <Match when={props.kind === 'cross-platform'}>
                    <CrossPlatformVisual />
                </Match>
                <Match when={props.kind === 'nat-traversal'}>
                    <NatTraversalVisual />
                </Match>
                <Match when={props.kind === 'features'}>
                    <EasyTierMeshVisual />
                </Match>
                <Match when={props.kind === 'qr-share'}>
                    <FountainShareVisual />
                </Match>
                <Match when={props.kind === 'ai-assistant'}>
                    <AiAssistantVisual />
                </Match>
            </Switch>
        </div>
    );
}
