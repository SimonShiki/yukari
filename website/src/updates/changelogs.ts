import { readFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import type { ChangelogLocale } from './types.ts';

const SAFE_VERSION_RE = /^[0-9A-Za-z][0-9A-Za-z._-]*$/;
const FRONTMATTER_RE = /^---\r?\n([\s\S]*?)\r?\n---\r?\n?/;
const BREAKING_FIELD_RE = /^breaking\s*:\s*(true|false)\s*$/im;

export interface ParsedChangelogFile {
    breaking: boolean;
    body: string;
}

export interface LocalChangelogBundle {
    breaking: boolean;
    en: string | null;
    zh: string | null;
}

export function isSafeVersionSegment(version: string): boolean {
    return SAFE_VERSION_RE.test(version) && !version.includes('..');
}

export function parseChangelogMarkdown(raw: string): ParsedChangelogFile {
    const normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    const match = FRONTMATTER_RE.exec(normalized);
    if (!match) {
        return { breaking: false, body: normalized.trim() };
    }
    const breakingMatch = BREAKING_FIELD_RE.exec(match[1]);
    return {
        breaking: breakingMatch?.[1].toLowerCase() === 'true',
        body: normalized.slice(match[0].length).trim()
    };
}

async function readLocaleFile(
    changelogsDir: string,
    version: string,
    locale: ChangelogLocale
): Promise<ParsedChangelogFile | null> {
    if (!isSafeVersionSegment(version)) {
        return null;
    }
    try {
        const raw = await readFile(resolve(changelogsDir, version, `${locale}.md`), 'utf8');
        const parsed = parseChangelogMarkdown(raw);
        return parsed.body.length > 0 ? parsed : null;
    } catch {
        return null;
    }
}

export async function loadLocalChangelog(changelogsDir: string, version: string): Promise<LocalChangelogBundle> {
    const [en, zh] = await Promise.all([
        readLocaleFile(changelogsDir, version, 'en'),
        readLocaleFile(changelogsDir, version, 'zh')
    ]);
    return {
        breaking: Boolean(en?.breaking || zh?.breaking),
        en: en?.body ?? null,
        zh: zh?.body ?? null
    };
}

export function resolveLocalizedChangelog(
    bundle: LocalChangelogBundle,
    githubNotes: string | null,
    locale: ChangelogLocale
): { markdown: string; isFallback: boolean } {
    const fallbackEn = bundle.en ?? githubNotes?.replaceAll('\r\n', '\n').trim() ?? '';
    if (locale === 'zh') {
        if (bundle.zh) {
            return { markdown: bundle.zh, isFallback: false };
        }
        return { markdown: fallbackEn, isFallback: fallbackEn.length > 0 };
    }
    return { markdown: fallbackEn, isFallback: false };
}
