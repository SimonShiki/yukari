import { type Element as SolidElement } from 'solid-js';
import Ripple from '../../solidbase-theme/components/Ripple';
import styles from './Chip.module.css';

export type ChipTone = 'tonal' | 'outlined' | 'primary' | 'error';

export interface ChipProps {
    tone?: ChipTone;
    icon?: SolidElement;
    children: SolidElement;
}

export interface AssistChipProps {
    tone?: ChipTone;
    icon?: SolidElement;
    title?: string;
    onClick: () => void;
    children: SolidElement;
}

export function Chip(props: ChipProps) {
    return (
        <span class={[styles.chip, styles[props.tone ?? 'tonal']]}>
            {props.icon}
            <span>{props.children}</span>
        </span>
    );
}

export function AssistChip(props: AssistChipProps) {
    return (
        <button
            type="button"
            title={props.title}
            class={[styles.chip, styles[props.tone ?? 'outlined'], styles.buttonChip]}
            onClick={() => props.onClick()}
        >
            <Ripple />
            <span class={styles.buttonChipContent}>
                {props.icon}
                <span>{props.children}</span>
            </span>
        </button>
    );
}
