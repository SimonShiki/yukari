import { createSolidBase, defineTheme } from '@kobalte/solidbase/config';
import { createFilesystemSidebar } from '@kobalte/solidbase/config/sidebar';
import defaultTheme from '@kobalte/solidbase/default-theme';
import solid from '@solidjs/vite-plugin';
import { defineConfig, loadEnv } from 'vite';
import { yukariSearchPlugin } from './src/search/searchIndexPlugin.ts';

const theme = defineTheme({
    componentsPath: import.meta.resolve('./src/solidbase-theme'),
    extends: defaultTheme
});

const solidBase = createSolidBase(theme);

export default defineConfig(({ mode }) => {
    const env = loadEnv(mode, '.', 'SITE_URL');
    const siteUrl = env.SITE_URL?.trim() || 'https://yukari.example.com';

    return {
        plugins: [
            yukariSearchPlugin(),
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
                        '/guide': createFilesystemSidebar('./src/routes/guide')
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
                                '/guide': createFilesystemSidebar('./src/routes/zh/guide')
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
