const DEFAULT_LOCALE = 'en';
const LOCALES = ['en', 'zh'];
const COOKIE_NAME = 'yukari-locale';

function detectLocale(header: string | null): string {
    if (!header) return DEFAULT_LOCALE;
    let best = DEFAULT_LOCALE;
    let bestQ = 0;

    for (const part of header.split(',')) {
        const tag = part.split(';')[0].trim().toLowerCase();
        const qMatch = part.match(/;\s*q=([\d.]+)/i);
        const q = qMatch ? Number(qMatch[1]) : 1;
        if (!tag || !(q > bestQ)) continue;

        const match = LOCALES.find(l => l === tag || l === tag.split('-')[0]);
        if (match) {
            best = match;
            bestQ = q;
        }
    }

    return best;
}

interface PagesContext {
    request: Request;
    next: () => Promise<Response>;
}

export function onRequest({ request, next }: PagesContext) {
    const url = new URL(request.url);
    if (
        LOCALES.some(l => url.pathname === `/${l}` || url.pathname.startsWith(`/${l}/`)) ||
        /\.[a-z0-9]+$/i.test(url.pathname)
    ) {
        return next();
    }

    const cookie = request.headers.get('cookie')?.match(/(?:^|;\s*)yukari-locale=([^;]+)/)?.[1];
    const locale = cookie && LOCALES.includes(cookie) ? cookie : detectLocale(request.headers.get('accept-language'));

    if (locale === DEFAULT_LOCALE) return next();

    url.pathname = url.pathname === '/' ? `/${locale}` : `/${locale}${url.pathname}`;

    const headers = new Headers({ Location: url.toString(), Vary: 'Accept-Language, Cookie' });
    if (locale !== cookie) {
        headers.set('Set-Cookie', `${COOKIE_NAME}=${locale}; Path=/; Max-Age=31536000; SameSite=Lax`);
    }

    return new Response(null, { status: 302, headers });
}
