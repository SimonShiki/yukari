import { createEffect, createSignal, Show } from 'solid-js';
import IconErrorWarningLine from '~icons/ri/error-warning-line';
import IconUpload2Line from '~icons/ri/upload-2-line';
import { useConfigEditor } from '../../config-editor/store/context';
import { Button } from '../common/Button';
import { Dialog } from '../common/Dialog';
import { TextField } from '../common/TextField';
import styles from './ImportTomlDialog.module.css';

export interface ImportTomlDialogProps {
    open: () => boolean;
    onClose: () => void;
}

export function ImportTomlDialog(props: ImportTomlDialogProps) {
    const { controller, strings } = useConfigEditor();
    const [text, setText] = createSignal('');
    const [parseError, setParseError] = createSignal<string | null>(null);
    const [dragging, setDragging] = createSignal(false);
    let fileInputRef: HTMLInputElement | undefined;

    createEffect(
        () => props.open(),
        isOpen => {
            if (isOpen) {
                setParseError(null);
                setDragging(false);
            }
        }
    );

    const loadFile = (file: File | undefined) => {
        if (!file) {
            return;
        }
        file.text().then(
            content => {
                setText(content);
                setParseError(null);
            },
            () => {}
        );
    };

    const handleApply = () => {
        const trimmed = text().trim();
        if (!trimmed) {
            setParseError(strings().importDialog.emptyError);
            return;
        }
        try {
            controller.importToml(trimmed);
            setText('');
            setParseError(null);
            props.onClose();
        } catch (err) {
            const msg = err instanceof Error ? err.message : String(err);
            setParseError(strings().importDialog.parseError.replace('{error}', msg));
        }
    };

    return (
        <Dialog
            id="import-toml-dialog"
            open={props.open}
            onClose={props.onClose}
            closeLabel={strings().page.close}
            title={strings().importDialog.title}
            description={strings().importDialog.description}
            actions={
                <>
                    <Button variant="text" onClick={props.onClose}>
                        {strings().page.cancel}
                    </Button>
                    <Button variant="filled" onClick={handleApply}>
                        {strings().importDialog.apply}
                    </Button>
                </>
            }
        >
            <div
                class={{
                    [styles.dropZone]: true,
                    [styles.dropZoneActive]: dragging()
                }}
                onDragOver={e => {
                    e.preventDefault();
                    setDragging(true);
                }}
                onDragLeave={() => setDragging(false)}
                onDrop={e => {
                    e.preventDefault();
                    setDragging(false);
                    const file = e.dataTransfer?.files?.[0];
                    loadFile(file);
                }}
            >
                <input
                    ref={fileInputRef}
                    type="file"
                    accept=".toml,.txt,text/plain"
                    class={styles.hiddenFile}
                    onChange={e => {
                        const file = e.currentTarget.files?.[0];
                        loadFile(file);
                        e.currentTarget.value = '';
                    }}
                />
                <Button variant="tonal" icon={<IconUpload2Line />} onClick={() => fileInputRef?.click()}>
                    {strings().importDialog.chooseFile}
                </Button>
                <span class={styles.dropHint}>{strings().importDialog.dropHint}</span>
            </div>

            <div class={styles.fieldWrap}>
                <TextField
                    id="import-toml-textarea"
                    label={strings().importDialog.textareaLabel}
                    placeholder={strings().importDialog.textareaPlaceholder}
                    value={text}
                    onInput={val => {
                        setText(val);
                        setParseError(null);
                    }}
                    multiline
                    rows={10}
                    monospace
                />
            </div>

            <Show when={parseError()}>
                {errMsg => (
                    <div class={styles.errorBanner} role="alert">
                        <IconErrorWarningLine aria-hidden="true" />
                        <span>{errMsg()}</span>
                    </div>
                )}
            </Show>
        </Dialog>
    );
}
