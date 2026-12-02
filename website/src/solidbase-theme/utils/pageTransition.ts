export type PageTransitionDirection = 'forward' | 'backward' | 'lateral';

export interface SidebarLinkNode {
    title?: string;
    link: string;
}

export interface SidebarFlatLink {
    title: string;
    link: string;
}

export interface SidebarGroupNode {
    base?: string;
    items: readonly SidebarNode[];
}

export type SidebarNode = SidebarLinkNode | SidebarGroupNode;

export interface SidebarSectionInput {
    prefix: string;
    items: readonly SidebarNode[];
}

export interface ResolveDirectionInput {
    fromPath: string;
    toPath: string;
    sidebarPaths?: readonly string[];
    fromDepth?: number | null;
    toDepth?: number | null;
}

export const PAGE_TRANSITION_DURATION_MS = 220;
export const PAGE_TRANSITION_EASING = 'cubic-bezier(0.05, 0.7, 0.1, 1)';

/** Normalize a route pathname relative to Vite's base URL without trailing slashes. */
export function normalizePath(pathname: string, base = '/'): string {
    const cleanBase = base.replace(/\/+$/, '');
    let path = pathname.trim() || '/';

    if (cleanBase && cleanBase !== '/' && (path === cleanBase || path.startsWith(`${cleanBase}/`))) {
        path = path.slice(cleanBase.length) || '/';
    }

    if (!path.startsWith('/')) {
        path = `/${path}`;
    }

    if (path.length > 1) {
        path = path.replace(/\/+$/, '') || '/';
    }

    return path;
}

function joinSidebarPath(prefix: string, link: string): string {
    if (prefix === '/') {
        return link;
    }
    if (link === '/') {
        return prefix;
    }
    const cleanPrefix = prefix.replace(/\/+$/, '');
    const cleanLink = link.startsWith('/') ? link : `/${link}`;
    return `${cleanPrefix}${cleanLink}`;
}

function collectSidebarEntries(
    prefix: string,
    items: readonly SidebarNode[],
    base: string,
    out: SidebarFlatLink[]
): void {
    for (const item of items) {
        if ('link' in item) {
            if (!item.link.includes('//')) {
                out.push({
                    title: item.title ?? '',
                    link: normalizePath(joinSidebarPath(prefix, item.link), base)
                });
            }
            continue;
        }
        const childPrefix = `${prefix === '/' ? '' : prefix}${item.base ?? ''}` || '/';
        collectSidebarEntries(childPrefix, item.items, base, out);
    }
}

/** Flatten SolidBase sidebar sections into ordered normalized route paths. */
export function flattenSidebarLinks(sidebar?: SidebarSectionInput, base = '/'): string[] {
    if (!sidebar) {
        return [];
    }
    const result: SidebarFlatLink[] = [];
    collectSidebarEntries(sidebar.prefix, sidebar.items, base, result);
    return result.map(entry => entry.link);
}

/** Resolve previous and next sidebar links relative to a locale-stripped route path. */
export function resolvePrevNextLinks(
    sidebar: SidebarSectionInput | undefined,
    routePath: string
): { prev?: SidebarFlatLink; next?: SidebarFlatLink } {
    if (!sidebar) {
        return {};
    }
    const entries: SidebarFlatLink[] = [];
    collectSidebarEntries(sidebar.prefix, sidebar.items, '/', entries);
    const normalizedCurrent = normalizePath(routePath, '/');
    const idx = entries.findIndex(entry => entry.link === normalizedCurrent);
    if (idx === -1) {
        return {};
    }
    return {
        prev: entries[idx - 1],
        next: entries[idx + 1]
    };
}

function countPathSegments(path: string): number {
    if (path === '/') {
        return 0;
    }
    return path.split('/').filter(Boolean).length;
}

/** Determine whether a route transition moves forward, backward, or laterally. */
export function resolvePageDirection(input: ResolveDirectionInput): PageTransitionDirection {
    const { fromPath, toPath, sidebarPaths = [], fromDepth = null, toDepth = null } = input;

    if (fromPath === toPath) {
        return 'lateral';
    }

    const fromIndex = sidebarPaths.indexOf(fromPath);
    const toIndex = sidebarPaths.indexOf(toPath);
    if (fromIndex !== -1 && toIndex !== -1 && fromIndex !== toIndex) {
        return toIndex > fromIndex ? 'forward' : 'backward';
    }

    if (fromPath === '/' && toPath !== '/') {
        return 'forward';
    }
    if (toPath === '/' && fromPath !== '/') {
        return 'backward';
    }

    const fromSegments = countPathSegments(fromPath);
    const toSegments = countPathSegments(toPath);
    if (fromSegments !== toSegments) {
        return toSegments > fromSegments ? 'forward' : 'backward';
    }

    if (fromDepth !== null && toDepth !== null && toDepth < fromDepth) {
        return 'backward';
    }

    return 'lateral';
}

/** Build compositor-only MD3 keyframes for the resolved transition direction. */
export function getTransitionKeyframes(direction: PageTransitionDirection): Keyframe[] {
    switch (direction) {
        case 'forward':
            return [
                { opacity: 0, transform: 'translate3d(16px, 0, 0)' },
                { opacity: 1, transform: 'translate3d(0, 0, 0)' }
            ];
        case 'backward':
            return [
                { opacity: 0, transform: 'translate3d(-16px, 0, 0)' },
                { opacity: 1, transform: 'translate3d(0, 0, 0)' }
            ];
        case 'lateral':
            return [
                { opacity: 0, transform: 'translate3d(0, 8px, 0) scale(0.992)' },
                { opacity: 1, transform: 'translate3d(0, 0, 0) scale(1)' }
            ];
    }
}
