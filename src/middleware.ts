import { NextResponse } from 'next/server';
import type { NextRequest } from 'next/server';

const GATE_TTL_SECONDS = 12 * 60 * 60; // 12 hours
const HOST_COOKIE_NAME = '__Host-q_adm_gate';
const DEV_COOKIE_NAME = 'q_adm_gate';
const NOT_FOUND_REWRITE_PATH = '/__404_not_found__';
const ROBOTS_NOINDEX = 'noindex, nofollow, noarchive';
const NO_STORE = 'no-store, no-cache, must-revalidate, proxy-revalidate';

const textEncoder = new TextEncoder();

function normalizeSlug(raw?: string): string {
    if (!raw) return '';
    const trimmed = raw.trim().replace(/^\/+|\/+$/g, '');
    if (!trimmed || trimmed.includes('/') || /\s/.test(trimmed)) return '';
    const lower = trimmed.toLowerCase();
    if (
        lower === 'admin' ||
        lower.startsWith('admin/') ||
        lower === 'api' ||
        lower === '_next' ||
        lower === 'monitoring'
    ) {
        return '';
    }
    return trimmed;
}

async function importHmacKey(secret: string): Promise<CryptoKey> {
    return crypto.subtle.importKey(
        'raw',
        textEncoder.encode(secret),
        { name: 'HMAC', hash: 'SHA-256' },
        false,
        ['sign', 'verify']
    );
}

function toBase64Url(bytes: Uint8Array): string {
    let binary = '';
    for (let i = 0; i < bytes.length; i += 1) {
        binary += String.fromCharCode(bytes[i]);
    }
    return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '');
}

function fromBase64Url(input: string): Uint8Array<ArrayBuffer> | null {
    if (!/^[A-Za-z0-9_-]+$/.test(input)) return null;
    try {
        const padded = input.replace(/-/g, '+').replace(/_/g, '/') +
            '='.repeat((4 - (input.length % 4)) % 4);
        const binary = atob(padded);
        const bytes = new Uint8Array(new ArrayBuffer(binary.length));
        for (let i = 0; i < binary.length; i += 1) {
            bytes[i] = binary.charCodeAt(i);
        }
        return bytes;
    } catch {
        return null;
    }
}

async function timingSafePathEqual(
    candidatePath: string,
    expectedPath: string,
    key: CryptoKey
): Promise<boolean> {
    const [sigA, sigB] = await Promise.all([
        crypto.subtle.sign('HMAC', key, textEncoder.encode(candidatePath)),
        crypto.subtle.sign('HMAC', key, textEncoder.encode(expectedPath)),
    ]);
    const bytesA = new Uint8Array(sigA);
    const bytesB = new Uint8Array(sigB);
    if (bytesA.length !== bytesB.length) return false;
    let diff = 0;
    for (let i = 0; i < bytesA.length; i += 1) {
        diff |= bytesA[i] ^ bytesB[i];
    }
    return diff === 0;
}

async function mintGateToken(key: CryptoKey): Promise<string> {
    const exp = Math.floor(Date.now() / 1000) + GATE_TTL_SECONDS;
    const nonceBytes = crypto.getRandomValues(new Uint8Array(8));
    let nonceHex = '';
    for (let i = 0; i < nonceBytes.length; i += 1) {
        nonceHex += nonceBytes[i].toString(16).padStart(2, '0');
    }
    const payload = `v1.${exp}.${nonceHex}`;
    const signature = await crypto.subtle.sign('HMAC', key, textEncoder.encode(payload));
    return `${payload}.${toBase64Url(new Uint8Array(signature))}`;
}

async function verifyGateToken(token: string | undefined, key: CryptoKey): Promise<boolean> {
    if (!token) return false;
    const parts = token.split('.');
    if (parts.length !== 4) return false;

    const [version, expStr, nonce, sigB64Url] = parts;
    if (version !== 'v1' || !/^\d+$/.test(expStr) || !nonce) return false;

    const exp = Number(expStr);
    if (!Number.isSafeInteger(exp) || exp <= Math.floor(Date.now() / 1000)) {
        return false;
    }

    const sigBytes = fromBase64Url(sigB64Url);
    if (!sigBytes || sigBytes.length !== 32) return false;

    const payload = `${version}.${expStr}.${nonce}`;
    return crypto.subtle.verify('HMAC', key, sigBytes, textEncoder.encode(payload));
}

function rewriteNotFound(request: NextRequest): NextResponse {
    const notFoundUrl = request.nextUrl.clone();
    notFoundUrl.pathname = NOT_FOUND_REWRITE_PATH;
    notFoundUrl.search = '';
    const response = NextResponse.rewrite(notFoundUrl);
    response.headers.set('Cache-Control', NO_STORE);
    response.headers.set('X-Robots-Tag', ROBOTS_NOINDEX);
    return response;
}

export async function middleware(request: NextRequest) {
    const { pathname } = request.nextUrl;
    const isProd = process.env.NODE_ENV === 'production';
    const adminSlug = normalizeSlug(process.env.ADMIN_PORTAL_SLUG);
    const adminSecret = (process.env.ADMIN_GATE_SECRET || '').trim();

    const forwardedProto = request.headers
        .get('x-forwarded-proto')
        ?.split(',')[0]
        ?.trim()
        .toLowerCase();
    const useHostCookie =
        isProd || forwardedProto === 'https' || request.nextUrl.protocol === 'https:';
    const cookieName = useHostCookie ? HOST_COOKIE_NAME : DEV_COOKIE_NAME;

    let hmacKey: CryptoKey | null = null;
    if (adminSlug && adminSecret) {
        hmacKey = await importHmacKey(adminSecret);

        // Secret stealth portal entry: /<ADMIN_PORTAL_SLUG> -> mint signed HttpOnly cookie & redirect to /admin
        const normalizedPath = pathname.length > 1 ? pathname.replace(/\/+$/, '') : pathname;
        if (await timingSafePathEqual(normalizedPath, `/${adminSlug}`, hmacKey)) {
            const token = await mintGateToken(hmacKey);
            const adminUrl = request.nextUrl.clone();
            adminUrl.pathname = '/admin';
            adminUrl.search = '';

            const redirectResponse = NextResponse.redirect(adminUrl, 302);
            redirectResponse.cookies.set({
                name: cookieName,
                value: token,
                httpOnly: true,
                sameSite: 'lax',
                path: '/',
                maxAge: GATE_TTL_SECONDS,
                secure: useHostCookie,
            });
            redirectResponse.headers.set('Cache-Control', NO_STORE);
            redirectResponse.headers.set('X-Robots-Tag', ROBOTS_NOINDEX);
            return redirectResponse;
        }
    }

    const lowerPath = pathname.toLowerCase();
    const isAdminRoute = lowerPath === '/admin' || lowerPath.startsWith('/admin/');

    if (isAdminRoute) {
        if (!adminSlug || !adminSecret || !hmacKey) {
            // Fail CLOSED in production (and in dev if slug is set without a secret)
            if (isProd || (adminSlug && !adminSecret)) {
                return rewriteNotFound(request);
            }
        } else {
            const gateCookie =
                request.cookies.get(HOST_COOKIE_NAME)?.value ||
                (!isProd ? request.cookies.get(DEV_COOKIE_NAME)?.value : undefined);
            const isValid = await verifyGateToken(gateCookie, hmacKey);
            if (!isValid) {
                return rewriteNotFound(request);
            }
        }
    }

    const response = NextResponse.next();

    // ── Force UTF-8 charset on all page responses ──────────────────────
    // Fixes Arabic text rendering as garbled characters (mojibake) on
    // deployed servers where the reverse proxy / CDN may strip or omit
    // the charset from Content-Type headers.
    // The matcher below already excludes static assets, _next, and API routes.
    if (!pathname.startsWith('/api/') && !pathname.startsWith('/monitoring') && !request.headers.get('rsc')) {
        response.headers.set('Content-Type', 'text/html; charset=utf-8');
    }

    // Secure all authorized /admin routes
    if (isAdminRoute) {
        // Enforce strict Security Headers & anti-indexing on all Admin routes
        response.headers.set('X-Frame-Options', 'DENY'); // Protect against Clickjacking
        response.headers.set('X-Content-Type-Options', 'nosniff'); // Protect against MIME sniffing
        response.headers.set('Referrer-Policy', 'strict-origin-when-cross-origin');
        response.headers.set('Permissions-Policy', 'camera=(), microphone=(), geolocation=()');
        response.headers.set('Cache-Control', NO_STORE);
        response.headers.set('X-Robots-Tag', ROBOTS_NOINDEX);
    }

    return response;
}

export const config = {
    matcher: [
        // Match all page routes (not static files, images, fonts, or API routes)
        '/((?!_next/static|_next/image|api/|monitoring|favicon.ico|.*\\.(?:svg|png|jpg|jpeg|gif|webp|avif|ico|woff|woff2|ttf|eot|mp3|mp4|json|js|css|map)$).*)',
    ],
};
