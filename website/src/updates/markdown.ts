import type { ReleaseBlock, ReleaseInline } from './types.ts';

const EMOJI_SHORTCODES: Record<string, string> = {
    rotating_light: '🚨',
    sparkles: '✨',
    hammer_and_wrench: '🛠️',
    wrench: '🔧',
    bug: '🐛',
    rocket: '🚀',
    lock: '🔒',
    memo: '📝',
    zap: '⚡',
    fire: '🔥',
    package: '📦',
    warning: '⚠️',
    boom: '💥',
    recycle: '♻️',
    art: '🎨',
    globe_with_meridians: '🌐',
    shield: '🛡️',
    white_check_mark: '✅',
    arrow_up: '⬆️',
    bulb: '💡',
    test_tube: '🧪'
};

const SAFE_URL_RE = /^(?:https?:\/\/|\/(?!\/)|#)/i;
const HEADING_RE = /^(#{1,4})\s+(.*)$/;
const LIST_ITEM_RE = /^\s*[-*]\s+(.*)$/;
const BLOCKQUOTE_RE = /^>\s?(.*)$/;
const HR_RE = /^(?:---|\*\*\*|___)\s*$/;
const INLINE_TOKEN_RE =
    /`([^`]+)`|\[([^\]]+)\]\(((?:[^()\s]+|\([^()\s]*\))+)\)|\*\*([^*]+)\*\*|\*([^*\n]+)\*|:([a-z0-9_+-]+):/gi;

function parseInline(raw: string): ReleaseInline[] {
    const nodes: ReleaseInline[] = [];
    let lastIndex = 0;

    for (const match of raw.matchAll(INLINE_TOKEN_RE)) {
        const index = match.index ?? 0;
        if (index > lastIndex) {
            nodes.push({ type: 'text', value: raw.slice(lastIndex, index) });
        }

        const [full, code, linkLabel, linkHref, bold, italic, shortcode] = match;
        if (code !== undefined) {
            nodes.push({ type: 'code', value: code });
        } else if (linkLabel !== undefined && linkHref !== undefined) {
            if (SAFE_URL_RE.test(linkHref)) {
                nodes.push({
                    type: 'link',
                    href: linkHref,
                    external: /^https?:\/\//i.test(linkHref),
                    label: linkLabel
                });
            } else {
                nodes.push({ type: 'text', value: linkLabel });
            }
        } else if (bold !== undefined) {
            nodes.push({ type: 'strong', children: parseInline(bold) });
        } else if (italic !== undefined) {
            nodes.push({ type: 'em', children: parseInline(italic) });
        } else if (shortcode !== undefined) {
            const emoji = EMOJI_SHORTCODES[shortcode.toLowerCase()];
            nodes.push({ type: 'text', value: emoji ?? full });
        }

        lastIndex = index + full.length;
    }

    if (lastIndex < raw.length) {
        nodes.push({ type: 'text', value: raw.slice(lastIndex) });
    }
    return nodes;
}

/**
 * Parses a safe subset of Markdown release notes into structured AST blocks so
 * the UI renders native JSX without innerHTML. Links are restricted to http(s),
 * root-relative paths, or same-page fragments.
 */
export function parseReleaseMarkdown(source: string | null, headingOffset = 2): ReleaseBlock[] {
    if (!source) {
        return [];
    }
    const lines = source.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
    const blocks: ReleaseBlock[] = [];
    let listItems: string[] = [];
    let quoteLines: string[] = [];
    let paragraphLines: string[] = [];

    const flushList = () => {
        if (listItems.length === 0) {
            return;
        }
        blocks.push({ type: 'list', items: listItems.map(parseInline) });
        listItems = [];
    };

    const flushQuote = () => {
        if (quoteLines.length === 0) {
            return;
        }
        blocks.push({ type: 'blockquote', lines: quoteLines.map(parseInline) });
        quoteLines = [];
    };

    const flushParagraph = () => {
        if (paragraphLines.length === 0) {
            return;
        }
        blocks.push({ type: 'paragraph', children: parseInline(paragraphLines.join(' ')) });
        paragraphLines = [];
    };

    const flushAll = () => {
        flushList();
        flushQuote();
        flushParagraph();
    };

    for (const line of lines) {
        const trimmed = line.trim();
        if (trimmed.length === 0) {
            flushAll();
            continue;
        }

        const headingMatch = HEADING_RE.exec(line);
        if (headingMatch) {
            flushAll();
            const level = Math.min(6, Math.max(3, headingMatch[1].length + headingOffset)) as 3 | 4 | 5 | 6;
            blocks.push({ type: 'heading', level, children: parseInline(headingMatch[2].trim()) });
            continue;
        }

        if (HR_RE.test(trimmed)) {
            flushAll();
            blocks.push({ type: 'hr' });
            continue;
        }

        const listMatch = LIST_ITEM_RE.exec(line);
        if (listMatch) {
            flushQuote();
            flushParagraph();
            listItems.push(listMatch[1].trim());
            continue;
        }

        const quoteMatch = BLOCKQUOTE_RE.exec(line);
        if (quoteMatch) {
            flushList();
            flushParagraph();
            quoteLines.push(quoteMatch[1].trim());
            continue;
        }

        flushList();
        flushQuote();
        paragraphLines.push(trimmed);
    }

    flushAll();
    return blocks;
}
