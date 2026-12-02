/// <reference types="vite/client" />
/// <reference types="@kobalte/solidbase/types" />

declare module 'virtual:yukari/search-index' {
    import type { SearchDocumentSection } from '~/search/types';
    export const searchIndex: SearchDocumentSection[];
}
