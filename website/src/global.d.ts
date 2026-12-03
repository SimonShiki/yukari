/// <reference types="vite/client" />
/// <reference types="@kobalte/solidbase/types" />

declare module 'virtual:yukari/search-index' {
    import type { SearchDocumentSection } from '~/search/types';
    export const searchIndex: SearchDocumentSection[];
}

declare module 'virtual:yukari/updates' {
    import type { UpdatesManifest } from '~/updates/types';
    export const updatesManifest: UpdatesManifest;
}
