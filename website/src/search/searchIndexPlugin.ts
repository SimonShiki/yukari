import { readdir, readFile } from 'node:fs/promises';
import { extname, join, relative, resolve } from 'node:path';
import type { Plugin } from 'vite';
import { extractSectionsFromMdx } from './extractSections.ts';
import type { SearchDocumentSection } from './types.ts';

const VIRTUAL_MODULE_ID = 'virtual:yukari/search-index';
const RESOLVED_VIRTUAL_MODULE_ID = `\0${VIRTUAL_MODULE_ID}`;
const MARKDOWN_EXTENSIONS = new Set(['.md', '.mdx']);

async function collectMarkdownFiles(dir: string): Promise<string[]> {
    const entries = await readdir(dir, { withFileTypes: true }).catch(() => []);
    const nested = await Promise.all(
        entries.map(async entry => {
            const fullPath = join(dir, entry.name);
            if (entry.isDirectory()) {
                return collectMarkdownFiles(fullPath);
            }
            return MARKDOWN_EXTENSIONS.has(extname(entry.name)) ? [fullPath] : [];
        })
    );
    return nested.flat().sort((a, b) => a.localeCompare(b));
}

function toRoutePath(routesDir: string, filePath: string): string {
    const normalized = relative(routesDir, filePath).replace(/\\/g, '/');
    const withoutExtension = normalized
        .replace(/\.(md|mdx)$/, '')
        .split('/')
        .map(segment => segment.replace(/^\(\d+\)/, ''))
        .join('/');

    if (withoutExtension === 'index') {
        return '/';
    }
    if (withoutExtension.endsWith('/index')) {
        return `/${withoutExtension.slice(0, -'/index'.length)}`;
    }
    return `/${withoutExtension}`;
}

function isNotFoundFile(routesDir: string, filePath: string): boolean {
    return relative(routesDir, filePath)
        .replace(/\\/g, '/')
        .split('/')
        .some(segment => segment.startsWith('[...404].'));
}

async function buildSearchIndex(root: string): Promise<{ sections: SearchDocumentSection[]; files: string[] }> {
    const routesDir = resolve(root, 'src/routes');
    const files = await collectMarkdownFiles(routesDir);
    const sections: SearchDocumentSection[] = [];

    for (const filePath of files) {
        if (isNotFoundFile(routesDir, filePath)) {
            continue;
        }
        const source = await readFile(filePath, 'utf8');
        const routePath = toRoutePath(routesDir, filePath);
        const locale: 'en' | 'zh' = routePath === '/zh' || routePath.startsWith('/zh/') ? 'zh' : 'en';
        sections.push(...extractSectionsFromMdx(source, routePath, locale));
    }

    return { sections, files };
}

export function yukariSearchPlugin(): Plugin {
    let root = '.';

    return {
        name: 'yukari:search-index',
        configResolved(config) {
            root = config.root;
        },
        resolveId(id) {
            if (id === VIRTUAL_MODULE_ID) {
                return RESOLVED_VIRTUAL_MODULE_ID;
            }
        },
        async load(id) {
            if (id !== RESOLVED_VIRTUAL_MODULE_ID) {
                return;
            }
            const { sections, files } = await buildSearchIndex(root);
            for (const file of files) {
                this.addWatchFile(file);
            }
            return `export const searchIndex = ${JSON.stringify(sections)};`;
        },
        handleHotUpdate(ctx) {
            if (!MARKDOWN_EXTENSIONS.has(extname(ctx.file))) {
                return;
            }
            const mod = ctx.server.moduleGraph.getModuleById(RESOLVED_VIRTUAL_MODULE_ID);
            if (mod) {
                ctx.server.moduleGraph.invalidateModule(mod);
                return [mod];
            }
        }
    };
}
