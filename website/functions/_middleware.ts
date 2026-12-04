interface PagesContext {
    request: Request;
    next: () => Promise<Response>;
}

const LOCALE_COOKIE = 'yukari-locale';
const COOKIE_RE = /(?:^|;\s*)yukari-locale=([^;]+)/;

function prefersChinese(header: string | null): boolean {
    if (!header) return false;
    let bestZh = -1;
    let bestEn = -1;
    for (const part of header.split(',')) {
        const [tagRaw, ...params] = part.trim().toLowerCase().split(';');
        const qParam = params.find(p => p.trim().startsWith('q='));
        const q = qParam ? Number.parseFloat(qParam.trim().slice(2)) : 1;
        if (Number.isNaN(q) || q <= 0) continue;
        if (tagRaw.startsWith('zh')) bestZh = Math.max(bestZh, q);
        else if (tagRaw.startsWith('en')) bestEn = Math.max(bestEn, q);
    }
    return bestZh > bestEn;
}

export function onRequest(context: PagesContext): Promise<Response> | Response {
    const { request } = context;

    if (COOKIE_RE.test(request.headers.get('cookie') ?? '')) {
        return context.next();
    }

    if (!prefersChinese(request.headers.get('accept-language'))) {
        return context.next();
    }

    const url = new URL(request.url);
    url.pathname = url.pathname === '/' ? '/zh' : `/zh${url.pathname}`;

    return new Response(null, {
        status: 302,
        headers: {
            'Location': url.toString(),
            'Set-Cookie': `${LOCALE_COOKIE}=zh; Path=/; Max-Age=31536000; SameSite=Lax`,
            'Vary': 'Accept-Language, Cookie'
        }
    });
}
