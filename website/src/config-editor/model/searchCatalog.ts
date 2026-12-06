export interface ConfigSearchEntry {
    id: string;
    tab: 'basic' | 'advanced';
    sectionId: string;
    title: string;
    description: string;
    sectionTitle: string;
    key: string;
}

export interface ScoredConfigSearchEntry {
    entry: ConfigSearchEntry;
    score: number;
}

function toSearchKey(id: string): string {
    return id.replace(/^(?:et|sec)-/, '').replaceAll('-', '_');
}

export function collectSearchEntries(root: ParentNode): ConfigSearchEntry[] {
    const entries: ConfigSearchEntry[] = [];

    for (const section of root.querySelectorAll<HTMLElement>('[data-section-id]')) {
        const sectionId = section.dataset.sectionId ?? '';
        const sectionTitle = section.dataset.sectionTitle ?? '';
        if (!sectionId || !sectionTitle) {
            continue;
        }
        const sectionDesc = section.dataset.sectionDescription ?? '';
        const tab: 'basic' | 'advanced' =
            section.closest('[role="tabpanel"]')?.getAttribute('aria-labelledby') === 'tab-basic'
                ? 'basic'
                : 'advanced';

        entries.push({
            id: sectionId,
            tab,
            sectionId,
            title: sectionTitle,
            description: sectionDesc,
            sectionTitle,
            key: toSearchKey(sectionId)
        });

        for (const item of section.querySelectorAll<HTMLElement>('[data-search-item]')) {
            const id = item.dataset.searchItem ?? '';
            const title = item.dataset.searchTitle ?? '';
            if (!id || !title) {
                continue;
            }
            entries.push({
                id,
                tab,
                sectionId,
                title,
                description: item.dataset.searchDesc || sectionDesc,
                sectionTitle,
                key: toSearchKey(id)
            });
        }
    }

    return entries;
}

function scoreToken(entry: ConfigSearchEntry, token: string): number {
    const title = entry.title.toLowerCase();
    const key = entry.key.toLowerCase();
    const section = entry.sectionTitle.toLowerCase();
    const desc = entry.description.toLowerCase();

    let best = 0;

    if (title === token) {
        best = Math.max(best, 100);
    } else if (title.startsWith(token)) {
        best = Math.max(best, 80);
    } else if (title.includes(token)) {
        best = Math.max(best, 60);
    }

    if (key === token) {
        best = Math.max(best, 95);
    } else if (key.startsWith(token) || key.endsWith(`_${token}`)) {
        best = Math.max(best, 75);
    } else if (key.includes(token)) {
        best = Math.max(best, 55);
    }

    if (section.includes(token)) {
        best = Math.max(best, 35);
    }

    if (desc.includes(token)) {
        best = Math.max(best, 20);
    }

    return best;
}

export function searchConfigCatalog(
    catalog: readonly ConfigSearchEntry[],
    query: string,
    limit = 12
): ConfigSearchEntry[] {
    const tokens = query
        .trim()
        .toLowerCase()
        .split(/\s+/)
        .filter(Boolean);

    if (tokens.length === 0) {
        return [];
    }

    const fullQuery = tokens.join(' ');
    const scored: ScoredConfigSearchEntry[] = [];

    for (const entry of catalog) {
        let total = 0;
        let matchedAll = true;
        for (const token of tokens) {
            const score = scoreToken(entry, token);
            if (score === 0) {
                matchedAll = false;
                break;
            }
            total += score;
        }
        if (matchedAll) {
            const lowerTitle = entry.title.toLowerCase();
            if (lowerTitle === fullQuery) {
                total += 40;
            } else if (lowerTitle.startsWith(fullQuery)) {
                total += 15;
            }
            scored.push({ entry, score: total });
        }
    }

    scored.sort((a, b) => b.score - a.score || a.entry.title.length - b.entry.title.length);
    return scored.slice(0, limit).map(item => item.entry);
}
