import { createContext, useContext } from 'solid-js';
import type { EditorStrings } from '../i18n';
import type { ConfigEditorController } from './editorStore';

export interface ConfigEditorContextValue {
    controller: ConfigEditorController;
    strings: () => EditorStrings;
}

export const ConfigEditorContext = createContext<ConfigEditorContextValue>();

export function useConfigEditor(): ConfigEditorContextValue {
    const ctx = useContext(ConfigEditorContext);
    if (!ctx) {
        throw new Error('useConfigEditor must be used inside ConfigEditorContext.Provider');
    }
    return ctx;
}
