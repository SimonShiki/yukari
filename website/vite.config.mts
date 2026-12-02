import { createSolidBase, defineTheme } from '@kobalte/solidbase/config';
import { createFilesystemSidebar } from '@kobalte/solidbase/config/sidebar';
import defaultTheme from '@kobalte/solidbase/default-theme';
import solid from '@solidjs/vite-plugin';
import { defineConfig } from 'vite';

const theme = defineTheme({
    componentsPath: import.meta.resolve('./src/solidbase-theme'),
    extends: defaultTheme
});

const solidBase = createSolidBase(theme);

export default defineConfig({
    plugins: [
        solidBase.plugin({
            title: 'Yukari',
            description: 'A cross-platform decentralized networking app built on EasyTier',
            lang: 'en',
            editPath: 'https://github.com/SimonShiki/yukari/edit/trunk/website/:path',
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
            }
        }),
        solid(solidBase.startConfig())
    ]
});
