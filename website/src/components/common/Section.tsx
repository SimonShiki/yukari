import type { JSX } from '@solidjs/web';
import { Show } from 'solid-js';
import IconArrowDownSLine from '~icons/ri/arrow-down-s-line';
import styles from './Section.module.css';

export interface SectionProps {
    sectionId: string;
    title: string;
    description?: string;
    icon: JSX.Element;
    collapsible?: boolean;
    defaultOpen?: boolean;
    banner?: JSX.Element;
    footer?: JSX.Element;
    children: JSX.Element;
}

export function Section(props: SectionProps) {
    const content = () => (
        <div class={styles.body}>
            {props.banner}
            <div class={styles.segments}>{props.children}</div>
            <Show when={'footer' in props}>
                <div class={styles.footer}>{props.footer}</div>
            </Show>
        </div>
    );

    return (
        <Show
            when={props.collapsible}
            fallback={
                <section
                    class={styles.section}
                    data-section-id={props.sectionId}
                    data-section-title={props.title}
                    data-section-description={props.description}
                >
                    <div class={styles.header}>
                        <div class={styles.headerLeft}>
                            <span class={styles.headerIcon} aria-hidden="true">
                                {props.icon}
                            </span>
                            <div class={styles.headerText}>
                                <h2 class={styles.title}>{props.title}</h2>
                                <Show when={props.description}>
                                    <p class={styles.description}>{props.description}</p>
                                </Show>
                            </div>
                        </div>
                    </div>
                    {content()}
                </section>
            }
        >
            <details
                class={styles.details}
                data-section-id={props.sectionId}
                data-section-title={props.title}
                data-section-description={props.description}
                open={props.defaultOpen ?? false}
            >
                <summary class={styles.summary}>
                    <span class={styles.headerLeft}>
                        <span class={styles.headerIcon} aria-hidden="true">
                            {props.icon}
                        </span>
                        <span class={styles.headerText}>
                            <span class={styles.title}>{props.title}</span>
                            <Show when={props.description}>
                                <span class={styles.description}>{props.description}</span>
                            </Show>
                        </span>
                    </span>
                    <IconArrowDownSLine class={styles.chevron} aria-hidden="true" />
                </summary>
                {content()}
            </details>
        </Show>
    );
}
