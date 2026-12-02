declare module 'node:fs/promises' {
    export interface Dirent {
        name: string;
        isDirectory(): boolean;
    }

    export function readdir(path: string, options: { withFileTypes: true }): Promise<Dirent[]>;
    export function readFile(path: string, encoding: 'utf8'): Promise<string>;
}

declare module 'node:path' {
    export function extname(path: string): string;
    export function join(...paths: string[]): string;
    export function relative(from: string, to: string): string;
    export function resolve(...paths: string[]): string;
}
