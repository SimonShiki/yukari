import { useLocale } from '@kobalte/solidbase/client';
import type { ValidationError } from '../model/types';
import { EN_EDITOR_STRINGS } from './en';
import type { EditorStrings } from './types';
import { ZH_EDITOR_STRINGS } from './zh';

export type { EditorStrings, PresetCopy } from './types';

export function useEditorStrings(): () => EditorStrings {
    const locale = useLocale();
    return () => (locale.currentLocale().code.toLowerCase().startsWith('zh') ? ZH_EDITOR_STRINGS : EN_EDITOR_STRINGS);
}

export function formatValidationError(error: ValidationError | null, strings: EditorStrings): string | null {
    if (!error) {
        return null;
    }
    let message = strings.validation[error.key];
    if (error.params) {
        for (const [key, value] of Object.entries(error.params)) {
            message = message.replaceAll(`{${key}}`, value);
        }
    }
    return message;
}
