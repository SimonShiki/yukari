import { createSolidBase, defineTheme } from '@kobalte/solidbase/config';
import { createFilesystemSidebar, type SidebarItem, type SidebarItemWithMeta } from '@kobalte/solidbase/config/sidebar';
import defaultTheme from '@kobalte/solidbase/default-theme';
import solid from '@solidjs/vite-plugin';
import { defineConfig, loadEnv } from 'vite';
import { yukariSearchPlugin } from './src/search/searchIndexPlugin.ts';
import { yukariUpdatesPlugin } from './src/updates/updatesPlugin.ts';

const theme = defineTheme({
    componentsPath: import.meta.resolve('./src/solidbase-theme'),
    extends: defaultTheme
});

const solidBase = createSolidBase(theme);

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

function createGuideSidebar(dir: string, sectionTitles: Record<string, string>): SidebarItem[] {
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

export default defineConfig(({ mode }) => {
    const env = loadEnv(mode, '.', 'SITE_URL');
    const siteUrl = env.SITE_URL?.trim() || '/';

    return {
        plugins: [
            yukariSearchPlugin(),
            yukariUpdatesPlugin(),
            solidBase.plugin({
                title: 'Yukari',
                description: 'A cross-platform decentralized networking app built on EasyTier',
                siteUrl,
                lang: 'en-US',
                llms: true,
                sitemap: true,
                robots: true,
                editPath: 'https://github.com/SimonShiki/yukari/edit/trunk/website/:path',
                routes: {
                    path: '/{locale}',
                    locale: {
                        default: 'en',
                        values: {
                            en: { path: '', label: 'English', lang: 'en-US' },
                            zh: { path: 'zh', label: '简体中文', lang: 'zh-CN' }
                        }
                    }
                },
                themeConfig: {
                    socialLinks: {
                        github: 'https://github.com/SimonShiki/yukari'
                    },
                    nav: [
                        {
                            text: 'Guide',
                            link: '/guide'
                        }
                    ],
                    sidebar: {
                        '/guide': createGuideSidebar('./src/routes/guide', {
                            'Getting Started': 'Getting started',
                            'Advanced': 'Advanced',
                            'Use Cases': 'Common use cases',
                            'Technical Details': 'Technical details'
                        })
                    }
                },
                overrides: [
                    {
                        locale: 'zh',
                        lang: 'zh-CN',
                        description: '基于 EasyTier 的跨平台去中心化组网应用',
                        themeConfig: {
                            nav: [
                                {
                                    text: '指南',
                                    link: '/guide'
                                }
                            ],
                            sidebar: {
                                '/guide': createGuideSidebar('./src/routes/zh/guide', {
                                    'Getting Started': '快速开始',
                                    'Advanced': '进阶使用',
                                    'Use Cases': '常见场景',
                                    'Technical Details': '技术原理'
                                })
                            },
                            text: {
                                editPage: '在 GitHub 上编辑此页',
                                copyPage: '复制页面',
                                copiedPage: '已复制',
                                copyFailedPage: '复制失败'
                            }
                        }
                    }
                ]
            }),
            solid(solidBase.startConfig())
        ]
    };
});
