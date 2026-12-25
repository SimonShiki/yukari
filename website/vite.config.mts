import { createSolidBase, defineTheme } from '@kobalte/solidbase/config';
import defaultTheme from '@kobalte/solidbase/default-theme';
import solid from '@solidjs/vite-plugin';
import { defineConfig, loadEnv } from 'vite';
import { yukariSearchPlugin } from './src/search/searchIndexPlugin.ts';
import { yukariUpdatesPlugin } from './src/updates/updatesPlugin.ts';
import { createGuideSidebar } from './src/utils/sidebar.ts';

const theme = defineTheme({
    componentsPath: import.meta.resolve('./src/solidbase-theme'),
    extends: defaultTheme
});

const solidBase = createSolidBase(theme);

export default defineConfig(({ mode }) => {
    const env = loadEnv(mode, '.', 'SITE_URL');
    const siteUrl = env.SITE_URL?.trim();

    return {
        plugins: [
            yukariSearchPlugin(),
            yukariUpdatesPlugin(siteUrl),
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
                        },
                        {
                            text: 'Config Editor',
                            link: '/editor'
                        },
                        {
                            text: 'Changelog',
                            link: '/changelog'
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
                                },
                                {
                                    text: '配置编辑器',
                                    link: '/editor'
                                },
                                {
                                    text: '更新日志',
                                    link: '/changelog'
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
