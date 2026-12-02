import type { SearchDocumentSection } from './types';

interface ParsedFrontmatter {
    title?: string;
    description?: string;
    excluded: boolean;
    extraLines: string[];
    body: string;
}

function unquote(value: string): string {
    const trimmed = value.trim();
    if ((trimmed.startsWith('"') && trimmed.endsWith('"')) || (trimmed.startsWith("'") && trimmed.endsWith("'"))) {
        return trimmed.slice(1, -1);
    }
    return trimmed;
}

function parseFrontmatter(source: string): ParsedFrontmatter {
    const match = source.match(/^---\r?\n([\s\S]*?)\r?\n---\r?\n?([\s\S]*)$/);
    if (!match) {
        return { excluded: false, extraLines: [], body: source };
    }

    const yamlBlock = match[1] ?? '';
    const body = match[2] ?? '';
    const lines = yamlBlock.split(/\r?\n/);

    let title: string | undefined;
    let description: string | undefined;
    let excluded = false;
    const extraLines: string[] = [];
    let section: 'root' | 'hero' | 'hero-actions' | 'features' | 'other' = 'root';

    for (const rawLine of lines) {
        const trimmed = rawLine.trim();
        if (!trimmed || trimmed.startsWith('#')) {
            continue;
        }

        const indent = rawLine.length - rawLine.trimStart().length;
        if (indent === 0) {
            if (trimmed.startsWith('title:')) {
                title = unquote(trimmed.slice('title:'.length));
                section = 'root';
            } else if (trimmed.startsWith('description:')) {
                description = unquote(trimmed.slice('description:'.length));
                section = 'root';
            } else if (trimmed === 'search: false') {
                excluded = true;
                section = 'root';
            } else if (trimmed === 'hero:') {
                section = 'hero';
            } else if (trimmed === 'features:') {
                section = 'features';
            } else {
                section = 'other';
            }
            continue;
        }

        if (section === 'hero' || section === 'hero-actions') {
            if (indent <= 4 && trimmed === 'actions:') {
                section = 'hero-actions';
                continue;
            }
            if (section === 'hero-actions') {
                continue;
            }
            for (const key of ['text:', 'tagline:']) {
                if (trimmed.startsWith(key)) {
                    const value = unquote(trimmed.slice(key.length));
                    if (value) {
                        extraLines.push(value);
                    }
                }
            }
        } else if (section === 'features') {
            const cleanItem = trimmed.startsWith('- ') ? trimmed.slice(2).trim() : trimmed;
            if (cleanItem.startsWith('kind:') || cleanItem.startsWith('highlights:')) {
                continue;
            }
            let extracted: string | undefined;
            for (const key of ['eyebrow:', 'title:', 'details:']) {
                if (cleanItem.startsWith(key)) {
                    extracted = unquote(cleanItem.slice(key.length));
                    break;
                }
            }
            if (extracted === undefined && trimmed.startsWith('- ')) {
                extracted = unquote(cleanItem);
            }
            if (extracted) {
                extraLines.push(extracted);
            }
        }
    }

    return { title, description, excluded, extraLines, body };
}

function cleanMarkdownText(input: string): string {
    return input
        .replace(/!\[([^\]]*)\]\([^)]*\)/g, '$1')
        .replace(/\[([^\]]+)\]\([^)]*\)/g, '$1')
        .replace(/`([^`]+)`/g, '$1')
        .replace(/(\*\*|__|\*|_|~~)/g, '')
        .replace(/<[^>]+>/g, ' ')
        .replace(/&nbsp;/g, ' ')
        .replace(/\s+/g, ' ')
        .trim();
}

function createSlugger() {
    const occurrences = new Map<string, number>();

    return (heading: string): string => {
        const base = heading
            .trim()
            .toLowerCase()
            .replace(/[^\p{L}\p{N}_ -]/gu, '')
            .replace(/ /g, '-');

        const count = occurrences.get(base);
        if (count === undefined) {
            occurrences.set(base, 0);
            return base;
        }

        const nextCount = count + 1;
        occurrences.set(base, nextCount);
        return `${base}-${nextCount}`;
    };
}

export function extractSectionsFromMdx(
    source: string,
    routePath: string,
    locale: 'en' | 'zh'
): SearchDocumentSection[] {
    const frontmatter = parseFrontmatter(source);
    if (frontmatter.excluded) {
        return [];
    }

    const pageTitle = frontmatter.title ?? routePath;
    const slugify = createSlugger();
    const sections: SearchDocumentSection[] = [];

    let currentHeading = pageTitle;
    let currentAnchor: string | undefined;
    let buffer: string[] = [];

    if (frontmatter.description) {
        buffer.push(frontmatter.description);
    }
    buffer.push(...frontmatter.extraLines);

    const flush = () => {
        const content = cleanMarkdownText(buffer.join(' '));
        if (!content && currentAnchor === undefined && sections.length > 0) {
            buffer = [];
            return;
        }
        if (content || currentHeading !== pageTitle || sections.length === 0) {
            sections.push({
                id: `${routePath}${currentAnchor ?? ''}`,
                routePath,
                anchor: currentAnchor,
                locale,
                pageTitle,
                sectionTitle: currentHeading,
                content
            });
        }
        buffer = [];
    };

    let inFence = false;
    for (const line of frontmatter.body.split(/\r?\n/)) {
        const trimmed = line.trim();

        if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
            inFence = !inFence;
            continue;
        }

        if (!inFence && (trimmed.startsWith('import ') || trimmed.startsWith('export '))) {
            continue;
        }

        if (!inFence && trimmed.startsWith(':::')) {
            continue;
        }

        const headingMatch = inFence ? null : line.match(/^(#{1,4})\s+(.+?)\s*$/);
        if (headingMatch) {
            const level = headingMatch[1]?.length ?? 1;
            const headingText = cleanMarkdownText(headingMatch[2] ?? '');
            const slug = slugify(headingText);

            if (buffer.length > 0) {
                flush();
            }

            currentHeading = headingText || pageTitle;
            currentAnchor = level === 1 ? undefined : `#${slug}`;
            continue;
        }

        if (trimmed) {
            buffer.push(trimmed);
        }
    }

    flush();
    return sections;
}
