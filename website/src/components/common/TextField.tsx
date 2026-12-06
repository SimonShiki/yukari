import { createSignal, Show } from 'solid-js';
import IconErrorWarningLine from '~icons/ri/error-warning-line';
import IconEyeLine from '~icons/ri/eye-line';
import IconEyeOffLine from '~icons/ri/eye-off-line';
import IconFileCopyLine from '~icons/ri/file-copy-line';
import IconSparkling2Line from '~icons/ri/sparkling-2-line';
import { IconButton } from './IconButton';
import styles from './TextField.module.css';

export interface TextFieldProps {
    id: string;
    label: string;
    value: () => string;
    onInput: (value: string) => void;
    error?: () => string | null;
    showErrorAlways?: () => boolean;
    helper?: string;
    placeholder?: string;
    disabled?: () => boolean;
    readOnly?: boolean;
    multiline?: boolean;
    rows?: number;
    maxLength?: number;
    inputMode?: 'text' | 'numeric' | 'url';
    obfuscated?: boolean;
    showLabel?: string;
    hideLabel?: string;
    copyLabel?: string;
    onCopy?: () => void;
    generateLabel?: string;
    onGenerate?: () => void;
    monospace?: boolean;
    required?: boolean;
    technical?: boolean;
}

export function TextField(props: TextFieldProps) {
    const [touched, setTouched] = createSignal(false);
    const [hidden, setHidden] = createSignal(() => Boolean(props.obfuscated));

    const isDisabled = () => Boolean(props.disabled?.());
    const errorMessage = () => (isDisabled() ? null : (props.error?.() ?? null));
    const showError = () => Boolean(errorMessage()) && (touched() || Boolean(props.showErrorAlways?.()));

    const describedBy = () => {
        const ids: string[] = [];
        if (props.helper) {
            ids.push(`${props.id}-helper`);
        }
        if (showError()) {
            ids.push(`${props.id}-error`);
        }
        return ids.length > 0 ? ids.join(' ') : undefined;
    };

    const isTechnical = () => props.technical !== false;

    const handleBlur = () => {
        setTouched(true);
    };

    return (
        <div
            class={styles.field}
            data-search-item={props.id}
            data-search-title={props.label}
            data-search-desc={props.helper}
        >
            <div
                class={{
                    [styles.controlWrap]: true,
                    [styles.controlWrapInvalid]: showError(),
                    [styles.controlWrapDisabled]: isDisabled()
                }}
            >
                <label class={styles.floatingLabel} for={props.id}>
                    <span>{props.label}</span>
                    <Show when={props.required}>
                        <span class={styles.requiredMark} aria-hidden="true">
                            *
                        </span>
                    </Show>
                </label>

                <fieldset aria-hidden="true" class={styles.notchedOutline}>
                    <legend class={styles.notch}>
                        <span>
                            {props.label}
                            <Show when={props.required}> *</Show>
                        </span>
                    </legend>
                </fieldset>

                <Show
                    when={props.multiline && !props.obfuscated}
                    fallback={
                        <input
                            id={props.id}
                            name={props.id}
                            type="text"
                            class={{
                                [styles.input]: true,
                                [styles.monospace]: Boolean(props.monospace),
                                [styles.masked]: Boolean(props.obfuscated && hidden())
                            }}
                            value={props.value()}
                            placeholder={props.placeholder}
                            disabled={isDisabled()}
                            readonly={props.readOnly}
                            required={props.required}
                            maxlength={props.maxLength}
                            inputmode={props.inputMode}
                            autocomplete="off"
                            data-lpignore="true"
                            data-1p-ignore="true"
                            data-bwignore="true"
                            data-form-type="other"
                            autocorrect={isTechnical() ? 'off' : undefined}
                            autocapitalize={isTechnical() ? 'none' : undefined}
                            spellcheck={isTechnical() ? 'false' : undefined}
                            aria-invalid={showError() ? 'true' : 'false'}
                            aria-describedby={describedBy()}
                            onInput={e => props.onInput(e.currentTarget.value)}
                            onBlur={handleBlur}
                        />
                    }
                >
                    <textarea
                        id={props.id}
                        name={props.id}
                        rows={props.rows ?? 3}
                        class={{
                            [styles.textarea]: true,
                            [styles.monospace]: Boolean(props.monospace)
                        }}
                        value={props.value()}
                        placeholder={props.placeholder}
                        disabled={isDisabled()}
                        readonly={props.readOnly}
                        required={props.required}
                        autocomplete="off"
                        data-lpignore="true"
                        data-1p-ignore="true"
                        data-bwignore="true"
                        data-form-type="other"
                        autocorrect={isTechnical() ? 'off' : undefined}
                        autocapitalize={isTechnical() ? 'none' : undefined}
                        spellcheck={isTechnical() ? 'false' : undefined}
                        aria-invalid={showError() ? 'true' : 'false'}
                        aria-describedby={describedBy()}
                        onInput={e => props.onInput(e.currentTarget.value)}
                        onBlur={handleBlur}
                    />
                </Show>

                <Show when={props.onCopy || props.obfuscated || props.onGenerate}>
                    <div class={styles.actions}>
                        <Show when={props.onCopy}>
                            <IconButton label={props.copyLabel ?? 'Copy'} onClick={() => props.onCopy?.()}>
                                <IconFileCopyLine />
                            </IconButton>
                        </Show>
                        <Show when={props.obfuscated}>
                            <IconButton
                                label={hidden() ? (props.showLabel ?? 'Show') : (props.hideLabel ?? 'Hide')}
                                pressed={!hidden()}
                                onClick={() => setHidden(prev => !prev)}
                            >
                                <Show when={hidden()} fallback={<IconEyeOffLine />}>
                                    <IconEyeLine />
                                </Show>
                            </IconButton>
                        </Show>
                        <Show when={props.onGenerate}>
                            <IconButton label={props.generateLabel ?? 'Generate'} onClick={() => props.onGenerate?.()}>
                                <IconSparkling2Line />
                            </IconButton>
                        </Show>
                    </div>
                </Show>
            </div>

            <Show when={props.helper}>
                <span id={`${props.id}-helper`} class={styles.helper}>
                    {props.helper}
                </span>
            </Show>

            <Show when={showError()}>
                <div id={`${props.id}-error`} class={styles.error}>
                    <IconErrorWarningLine class={styles.errorIcon} aria-hidden="true" />
                    <span>{errorMessage()}</span>
                </div>
            </Show>
        </div>
    );
}
