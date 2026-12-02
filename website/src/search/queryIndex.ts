import type { SearchDocumentSection } from './types';

export interface TextSegment {
    text: string;
    matched: boolean;
}

export interface SearchHit {
    section: SearchDocumentSection;
    score: number;
    titleSegments: TextSegment[];
    snippetSegments: TextSegment[];
}

function escapeRegExp(value: string): string {
    return value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

function tokenizeQuery(query: string): string[] {
    const normalized = query.trim().toLowerCase();
    if (!normalized) {
        return [];
    }
    return [...new Set(normalized.split(/\s+/).filter(Boolean))];
}

function buildSnippet(content: string, terms: string[]): string {
    if (!content) {
        return '';
    }

    const lower = content.toLowerCase();
    let firstMatchIndex = -1;

    for (const term of terms) {
        const index = lower.indexOf(term);
        if (index !== -1 && (firstMatchIndex === -1 || index < firstMatchIndex)) {
            firstMatchIndex = index;
        }
    }

    const maxLength = 140;
    if (content.length <= maxLength) {
        return content;
    }

    if (firstMatchIndex === -1) {
        return `${content.slice(0, maxLength).trimEnd()}…`;
    }

    const start = Math.max(0, firstMatchIndex - 42);
    const end = Math.min(content.length, start + maxLength);
    const prefix = start > 0 ? '…' : '';
    const suffix = end < content.length ? '…' : '';
    return `${prefix}${content.slice(start, end).trim()}${suffix}`;
}

export function highlightMatches(text: string, terms: string[]): TextSegment[] {
    if (!text || terms.length === 0) {
        return text ? [{ text, matched: false }] : [];
    }

    const sortedTerms = [...terms].sort((a, b) => b.length - a.length);
    const pattern = new RegExp(`(${sortedTerms.map(escapeRegExp).join('|')})`, 'gi');
    const segments: TextSegment[] = [];
    let lastIndex = 0;

    for (const match of text.matchAll(pattern)) {
        const matchIndex = match.index ?? 0;
        const matchedText = match[0] ?? '';
        if (!matchedText) {
            continue;
        }
        if (matchIndex > lastIndex) {
            segments.push({ text: text.slice(lastIndex, matchIndex), matched: false });
        }
        segments.push({ text: matchedText, matched: true });
        lastIndex = matchIndex + matchedText.length;
    }

    if (lastIndex < text.length) {
        segments.push({ text: text.slice(lastIndex), matched: false });
    }

    return segments;
}

function scoreSection(section: SearchDocumentSection, normalizedQuery: string, terms: string[]): number {
    const pageTitle = section.pageTitle.toLowerCase();
    const sectionTitle = section.sectionTitle.toLowerCase();
    const content = section.content.toLowerCase();

    let score = 0;

    for (const term of terms) {
        const inPageTitle = pageTitle.includes(term);
        const inSectionTitle = sectionTitle.includes(term);
        const inContent = content.includes(term);

        if (!inPageTitle && !inSectionTitle && !inContent) {
            return 0;
        }

        if (inPageTitle) {
            score += pageTitle.startsWith(term) ? 14 : 10;
        }
        if (inSectionTitle) {
            score += sectionTitle.startsWith(term) ? 12 : 8;
        }
        if (inContent) {
            score += 3;
        }
    }

    if (terms.length > 1) {
        if (sectionTitle.includes(normalizedQuery)) {
            score += 12;
        } else if (content.includes(normalizedQuery)) {
            score += 6;
        }
    }

    return score;
}

export function searchSections(
    sections: SearchDocumentSection[],
    query: string,
    locale: 'en' | 'zh',
    limit = 12
): SearchHit[] {
    const normalizedQuery = query.trim().toLowerCase();
    const terms = tokenizeQuery(query);
    if (terms.length === 0) {
        return [];
    }

    const hits: SearchHit[] = [];

    for (const section of sections) {
        if (section.locale !== locale) {
            continue;
        }
        const score = scoreSection(section, normalizedQuery, terms);
        if (score <= 0) {
            continue;
        }
        const snippet = buildSnippet(section.content, terms);
        hits.push({
            section,
            score,
            titleSegments: highlightMatches(section.sectionTitle, terms),
            snippetSegments: highlightMatches(snippet, terms)
        });
    }

    return hits.sort((a, b) => b.score - a.score).slice(0, limit);
}
