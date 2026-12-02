export interface SearchDocumentSection {
    id: string;
    routePath: string;
    anchor?: string;
    locale: 'en' | 'zh';
    pageTitle: string;
    sectionTitle: string;
    content: string;
}
