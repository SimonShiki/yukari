import { For, Match, Show, Switch } from 'solid-js';
import type { ReleaseBlock, ReleaseInline } from '../../updates/types';
import cardStyles from './ReleaseCard.module.css';

function InlineNodes(props: { nodes: readonly ReleaseInline[] }) {
    return (
        <For each={props.nodes}>
            {node => (
                <Switch>
                    <Match when={node.type === 'text' ? node : undefined}>{n => n().value}</Match>
                    <Match when={node.type === 'code' ? node : undefined}>{n => <code>{n().value}</code>}</Match>
                    <Match when={node.type === 'strong' ? node : undefined}>
                        {n => (
                            <strong>
                                <InlineNodes nodes={n().children} />
                            </strong>
                        )}
                    </Match>
                    <Match when={node.type === 'em' ? node : undefined}>
                        {n => (
                            <em>
                                <InlineNodes nodes={n().children} />
                            </em>
                        )}
                    </Match>
                    <Match when={node.type === 'link' ? node : undefined}>
                        {n => (
                            <a
                                href={n().href}
                                target={n().external ? '_blank' : undefined}
                                rel={n().external ? 'noopener noreferrer' : undefined}
                            >
                                {n().label}
                            </a>
                        )}
                    </Match>
                </Switch>
            )}
        </For>
    );
}

export function ReleaseNotes(props: { blocks: readonly ReleaseBlock[] }) {
    return (
        <Show when={props.blocks.length > 0}>
            <div class={cardStyles.notes}>
                <For each={props.blocks}>
                    {block => (
                        <Switch>
                            <Match when={block.type === 'heading' && block.level === 3 ? block : undefined}>
                                {b => (
                                    <h3>
                                        <InlineNodes nodes={b().children} />
                                    </h3>
                                )}
                            </Match>
                            <Match when={block.type === 'heading' && block.level === 4 ? block : undefined}>
                                {b => (
                                    <h4>
                                        <InlineNodes nodes={b().children} />
                                    </h4>
                                )}
                            </Match>
                            <Match when={block.type === 'heading' && block.level === 5 ? block : undefined}>
                                {b => (
                                    <h5>
                                        <InlineNodes nodes={b().children} />
                                    </h5>
                                )}
                            </Match>
                            <Match when={block.type === 'heading' ? block : undefined}>
                                {b => (
                                    <h6>
                                        <InlineNodes nodes={b().children} />
                                    </h6>
                                )}
                            </Match>
                            <Match when={block.type === 'paragraph' ? block : undefined}>
                                {b => (
                                    <p>
                                        <InlineNodes nodes={b().children} />
                                    </p>
                                )}
                            </Match>
                            <Match when={block.type === 'list' ? block : undefined}>
                                {b => (
                                    <ul>
                                        <For each={b().items}>
                                            {item => (
                                                <li>
                                                    <InlineNodes nodes={item} />
                                                </li>
                                            )}
                                        </For>
                                    </ul>
                                )}
                            </Match>
                            <Match when={block.type === 'blockquote' ? block : undefined}>
                                {b => (
                                    <blockquote>
                                        <p>
                                            <For each={b().lines}>
                                                {(line, idx) => (
                                                    <>
                                                        <Show when={idx() > 0}>
                                                            <br />
                                                        </Show>
                                                        <InlineNodes nodes={line} />
                                                    </>
                                                )}
                                            </For>
                                        </p>
                                    </blockquote>
                                )}
                            </Match>
                            <Match when={block.type === 'hr'}>
                                <hr />
                            </Match>
                        </Switch>
                    )}
                </For>
            </div>
        </Show>
    );
}
