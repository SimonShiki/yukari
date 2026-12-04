import { createFilesystemSidebar, type SidebarItem, type SidebarItemWithMeta } from '@kobalte/solidbase/config/sidebar';

const SECTION_ORDER: Record<string, number> = {
    'getting-started': 1,
    'advanced': 2,
    'use-cases': 3,
    'technical-details': 4
};

function getBaseName(filePath: string): string {
    return filePath.replace(/\\/g, '/').split('/').pop() ?? '';
}

function getFileStem(filePath: string): string {
    return getBaseName(filePath).replace(/\.[^.]+$/, '');
}

function isVisibleItem(item: SidebarItemWithMeta): boolean {
    if (getFileStem(item.filePath).startsWith('(_)')) {
        return false;
    }
    if ('items' in item) {
        return (item.items as SidebarItemWithMeta[]).some(isVisibleItem);
    }
    return item.matterData?.excludeFromSidebar !== true;
}

function getItemOrder(item: SidebarItemWithMeta): number {
    if ('items' in item) {
        return SECTION_ORDER[getBaseName(item.filePath)] ?? 999;
    }
    if (getFileStem(item.filePath) === 'index') {
        return 0;
    }
    const order = item.matterData?.order;
    return typeof order === 'number' ? order : 999;
}

export function createGuideSidebar(dir: string, sectionTitles: Record<string, string>): SidebarItem[] {
    const collator = new Intl.Collator(undefined, { numeric: true });
    const items = createFilesystemSidebar(dir, {
        filter: isVisibleItem,
        sort: (a, b) => {
            const diff = getItemOrder(a) - getItemOrder(b);
            if (diff !== 0) {
                return diff;
            }
            return collator.compare(a.filePath, b.filePath);
        }
    });

    return items.map(item => {
        if ('items' in item && item.title in sectionTitles) {
            return { ...item, title: sectionTitles[item.title] };
        }
        return item;
    });
}
