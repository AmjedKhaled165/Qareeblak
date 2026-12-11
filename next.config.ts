import { withSentryConfig } from '@sentry/nextjs';
import type { NextConfig } from "next";

const isProd = process.env.NODE_ENV === 'production';
const sentryDsn = process.env.NEXT_PUBLIC_SENTRY_DSN || process.env.SENTRY_DSN;

const nextConfig: NextConfig = {
  poweredByHeader: false,
  // Allow explicit opt-out for CI/Docker, but validate by default.
  typescript: {
    ignoreBuildErrors: process.env.NEXT_DISABLE_TYPECHECK === '1',
  },
  eslint: {
    ignoreDuringBuilds: true,
  },

  // ⚡ PERFORMANCE OPTIMIZATIONS

  // Enable standalone only for container/CI builds to avoid Windows symlink EPERM.
  output: process.env.BUILD_STANDALONE === 'true' ? 'standalone' : undefined,

  // Compiler optimizations
  compiler: {
    removeConsole: process.env.NODE_ENV === 'production' ? {
      exclude: ['error', 'warn']
    } : false,
  },

  // Image optimization
  images: {
    formats: ['image/avif', 'image/webp'],
    deviceSizes: [640, 750, 828, 1080, 1200],
    imageSizes: [16, 32, 48, 64, 96, 128, 256, 384],
    minimumCacheTTL: 60,
    dangerouslyAllowSVG: false,
    contentDispositionType: 'attachment',
    remotePatterns: [
      ...(isProd ? [] : [{ protocol: 'http' as const, hostname: 'localhost' }]),
      { protocol: 'https' as const, hostname: 'qareeblak.com' },
      { protocol: 'https' as const, hostname: 'www.qareeblak.com' },
      { protocol: 'https' as const, hostname: 'api.qareeblak.com' },
      { protocol: 'https' as const, hostname: 'res.cloudinary.com' },
      { protocol: 'https' as const, hostname: '**.blob.core.windows.net' },
      { protocol: 'https' as const, hostname: 'lh3.googleusercontent.com' },
      { protocol: 'https' as const, hostname: 'images.unsplash.com' },
    ],
  },

  // Compression
  compress: true,

  // Production source maps (disable for faster builds)
  productionBrowserSourceMaps: false,

  // React strict mode for catching bugs
  reactStrictMode: true,

  // Experimental features for better performance
  experimental: {
    optimizePackageImports: ['lucide-react', 'date-fns', 'framer-motion'],
  },

  // API rewrites — uses INTERNAL_API_URL in Docker (container-to-container), falls back to localhost for dev
  async rewrites() {
    const rawApiBase = process.env.INTERNAL_API_URL || process.env.NEXT_PUBLIC_API_URL || 'http://localhost:5000';
    const apiBase = rawApiBase.replace(/\/api\/?$/, '');
    return [
      {
        source: '/api/:path*',
        destination: `${apiBase}/api/:path*`,
      },
    ];
  },

  // Security & Caching headers (re-enabled with proper configuration)
  async headers() {
    const isDev = !isProd;

    // Build the CSP string — permissive in dev, strict in production
    const cspDirectives = [
      "default-src 'self'",
      // unsafe-inline needed for Next.js inline styles, unsafe-eval for framer-motion in dev
      isDev
        ? "script-src 'self' 'unsafe-inline' 'unsafe-eval' blob: https://apis.google.com https://static.cloudflareinsights.com"
        : "script-src 'self' 'unsafe-inline' blob: https://apis.google.com https://static.cloudflareinsights.com",
      "style-src 'self' 'unsafe-inline' https://fonts.googleapis.com",
      "font-src 'self' data: https://fonts.gstatic.com",
      "worker-src 'self' blob:",
      "img-src 'self' data: blob: https:",
      "media-src 'self' blob:",
      // WebSocket + API + Firebase endpoints
      `connect-src 'self' ${isDev ? 'ws: wss: http://127.0.0.1:5000 http://localhost:5000 ' : ''}wss://qareeblak.com wss://www.qareeblak.com wss://api.qareeblak.com https://qareeblak.com https://www.qareeblak.com https://api.qareeblak.com https://wa.qareeblak.com https://firebaseapp.com https://firebase.googleapis.com https://identitytoolkit.googleapis.com https://securetoken.googleapis.com https://cloudflareinsights.com`,
      // Google OAuth popup
      "frame-src 'self' https://accounts.google.com https://qareeblak.firebaseapp.com https://qareeblak-810d3.firebaseapp.com https://qareeblak-assiut.firebaseapp.com",
      "frame-ancestors 'none'",
      "object-src 'none'",
      "base-uri 'self'",
      "form-action 'self'",
      ...(isDev ? [] : ["upgrade-insecure-requests"]),
    ].join('; ');

    return [
      // Long-lived cache for static assets (hashed filenames ensure no stale cache)
      {
        source: '/:all*(svg|jpg|jpeg|png|gif|ico|webp|avif)',
        headers: [
          { key: 'Cache-Control', value: 'public, max-age=31536000, immutable' },
        ],
      },
      {
        source: '/_next/static/:path*',
        headers: [
          { key: 'Cache-Control', value: 'public, max-age=31536000, immutable' },
        ],
      },
      // Security headers for all pages
      {
        source: '/(.*)',
        headers: [
          { key: 'Content-Security-Policy', value: cspDirectives },
          { key: 'X-Frame-Options', value: 'DENY' },
          { key: 'X-Content-Type-Options', value: 'nosniff' },
          { key: 'Referrer-Policy', value: 'strict-origin-when-cross-origin' },
          { key: 'Permissions-Policy', value: 'camera=(), microphone=(), geolocation=(self)' },
          {
            key: 'Strict-Transport-Security',
            value: 'max-age=63072000; includeSubDomains; preload',
          },
        ],
      },
    ];
  },
};

export default withSentryConfig(nextConfig, {
  // For all available options, see:
  // https://www.npmjs.com/package/@sentry/webpack-plugin#options

  org: "qareeblak",

  project: "qareeblak-backend",

  // Only print logs for uploading source maps in CI
  silent: !process.env.CI,

  // For all available options, see:
  // https://docs.sentry.io/platforms/javascript/guides/nextjs/manual-setup/

  // Upload a larger set of source maps for prettier stack traces (increases build time)
  widenClientFileUpload: true,

  // Route browser requests to Sentry through a Next.js rewrite to circumvent ad-blockers.
  // This can increase your server load as well as your hosting bill.
  // Note: Check that the configured route will not match with your Next.js middleware, otherwise reporting of client-
  // side errors will fail.
  tunnelRoute: isProd && sentryDsn ? "/monitoring" : undefined,

  webpack: {
    // Enables automatic instrumentation of Vercel Cron Monitors. (Does not yet work with App Router route handlers.)
    // See the following for more information:
    // https://docs.sentry.io/product/crons/
    // https://vercel.com/docs/cron-jobs
    automaticVercelMonitors: true,

    // Tree-shaking options for reducing bundle size
    treeshake: {
      // Automatically tree-shake Sentry logger statements to reduce bundle size
      removeDebugLogging: true,
    },
  },
});
