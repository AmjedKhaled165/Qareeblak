const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

process.env.JWT_SECRET = process.env.JWT_SECRET || 'unit-test-jwt-secret-key-min-32-chars';
process.env.DATABASE_URL = process.env.DATABASE_URL || 'postgresql://unit:test@127.0.0.1:5432/qareeblak_test';

const { parseStrictEntityId, clampPagination } = require('../utils/validation');
const errorHandler = require('../middleware/errorHandler');
const BaseRepository = require('../utils/BaseRepository');
const { loginSchema, registerSchema } = require('../validations/auth.validation');
const { createDeliveryOrderSchema, updateDeliveryOrderSchema } = require('../validations/delivery.validation');

const SERVER_ROOT = path.resolve(__dirname, '..');
const RUNTIME_DIRS = [
    'repositories',
    'services',
    'controllers',
    'routes',
    'socket',
    'middleware',
    'utils',
    'config',
    'workers',
];

function collectRuntimeJsFiles() {
    const files = [];
    for (const dir of RUNTIME_DIRS) {
        const fullDir = path.join(SERVER_ROOT, dir);
        if (!fs.existsSync(fullDir)) continue;
        const walk = (current) => {
            for (const entry of fs.readdirSync(current, { withFileTypes: true })) {
                const full = path.join(current, entry.name);
                if (entry.isDirectory()) {
                    walk(full);
                } else if (entry.isFile() && entry.name.endsWith('.js')) {
                    files.push(full);
                }
            }
        };
        walk(fullDir);
    }
    for (const topFile of ['index.js', 'db.js']) {
        const full = path.join(SERVER_ROOT, topFile);
        if (fs.existsSync(full)) files.push(full);
    }
    return files;
}

function createMockRes() {
    return {
        statusCode: 200,
        body: null,
        status(code) {
            this.statusCode = code;
            return this;
        },
        json(payload) {
            this.body = payload;
            return this;
        },
    };
}

// =====================================================================
// 1. Static SQL Audits Across server/ Runtime Code
// =====================================================================
test('static audit: zero SELECT *, alias.*, or RETURNING * in runtime server/ code', () => {
    const files = collectRuntimeJsFiles();
    const hits = [];
    const pattern = /\bSELECT\s+(?:\w+\.)?\*|\bRETURNING\s+\*/gi;

    for (const file of files) {
        const rel = path.relative(SERVER_ROOT, file);
        const lines = fs.readFileSync(file, 'utf8').split(/\r?\n/);
        lines.forEach((line, idx) => {
            const trimmed = line.trim();
            if (trimmed.startsWith('//') || trimmed.startsWith('*')) return;
            if (pattern.test(line)) {
                hits.push(`${rel}:${idx + 1}: ${trimmed}`);
            }
            pattern.lastIndex = 0;
        });
    }

    assert.deepEqual(hits, []);
});

test('static audit: zero SQL = NULL, != NULL, or <> NULL comparisons', () => {
    const files = collectRuntimeJsFiles();
    const hits = [];
    const pattern = /\b(?:WHERE|AND|OR|ON|CASE|WHEN|HAVING)\b[^;\n]*?(?:=|!=|<>)\s*NULL\b/i;

    for (const file of files) {
        const rel = path.relative(SERVER_ROOT, file);
        const lines = fs.readFileSync(file, 'utf8').split(/\r?\n/);
        lines.forEach((line, idx) => {
            const trimmed = line.trim();
            if (trimmed.startsWith('//') || trimmed.startsWith('*')) return;
            if (pattern.test(line)) {
                hits.push(`${rel}:${idx + 1}: ${trimmed}`);
            }
        });
    }

    assert.deepEqual(hits, []);
});

test('static audit: zero unguarded runtime UPDATE or DELETE without WHERE', () => {
    const files = collectRuntimeJsFiles();
    const hits = [];
    const stmtPattern = /\b(UPDATE\s+[a-z_][a-z0-9_]*\s+SET|DELETE\s+FROM\s+[a-z_][a-z0-9_]*)\b/i;

    for (const file of files) {
        const rel = path.relative(SERVER_ROOT, file);
        const lines = fs.readFileSync(file, 'utf8').split(/\r?\n/);
        for (let i = 0; i < lines.length; i++) {
            const trimmed = lines[i].trim();
            if (trimmed.startsWith('//') || trimmed.startsWith('*')) continue;
            if (!stmtPattern.test(lines[i])) continue;

            // Look ahead up to 14 lines for the closing WHERE clause in multi-line SQL
            const windowText = lines.slice(i, i + 15).join(' ');
            if (!/\bWHERE\b/i.test(windowText)) {
                hits.push(`${rel}:${i + 1}: ${trimmed}`);
            }
        }
    }

    assert.deepEqual(hits, []);
});

test('static audit: zero unsafe Prisma raw calls and zero req.body/query/params interpolation in SQL', () => {
    const files = collectRuntimeJsFiles();
    const hits = [];
    const prismaRawUnsafe = /\$(?:queryRawUnsafe|executeRawUnsafe)/;
    const reqInterpolationInSql = /(?:SELECT|INSERT|UPDATE|DELETE|WHERE|ORDER\s+BY|LIMIT|OFFSET)[^`]*\$\{[^}]*\breq\.(?:body|query|params)\b/is;

    for (const file of files) {
        const rel = path.relative(SERVER_ROOT, file);
        const content = fs.readFileSync(file, 'utf8');
        if (prismaRawUnsafe.test(content)) {
            hits.push(`${rel}: unsafe Prisma raw call`);
        }
        if (reqInterpolationInSql.test(content)) {
            hits.push(`${rel}: direct req.* interpolation inside SQL template literal`);
        }
    }

    assert.deepEqual(hits, []);
});

// =====================================================================
// 2. SQL Injection Payload & Strict Type Validation Tests
// =====================================================================
test('parseStrictEntityId rejects SQLi payloads, floats, and negative values cleanly', () => {
    const payloads = [
        "' OR '1'='1' --",
        "admin'--",
        '1; DROP TABLE users;--',
        '1 OR 1=1',
        '1 UNION SELECT password FROM users--',
        '12.34',
        '-5',
        '0',
        '1e5',
        'null',
        '',
        null,
        undefined,
    ];

    for (const payload of payloads) {
        assert.equal(parseStrictEntityId(payload, ['user', 'order', 'booking']), null, `Expected null for ${payload}`);
    }

    assert.equal(parseStrictEntityId('42', ['user']), 42);
    assert.equal(parseStrictEntityId(99, ['order']), 99);
});

test('clampPagination bounds limits/pages safely before SQL LIMIT/OFFSET', () => {
    assert.deepEqual(clampPagination({ page: '-5', limit: '999999' }, { defaultLimit: 25, maxLimit: 100 }), {
        page: 1,
        limit: 100,
        offset: 0,
    });
    assert.deepEqual(clampPagination({ page: "1; DROP TABLE users", limit: "abc" }, { defaultLimit: 50, maxLimit: 100 }), {
        page: 1,
        limit: 50,
        offset: 0,
    });
    assert.deepEqual(clampPagination({ page: '3', limit: '20' }, { defaultLimit: 50, maxLimit: 100 }), {
        page: 3,
        limit: 20,
        offset: 40,
    });
});

test('BaseRepository rejects SQL injection in tableName and selectColumns', async () => {
    assert.throws(() => new BaseRepository('users; DROP TABLE users--', 'u:', ['id']));
    assert.throws(() => new BaseRepository('users', 'u:', ['id, password FROM users--']));

    const repo = new BaseRepository('users', 'u:', ['id', 'name']);
    await assert.rejects(() => repo.findById(1, 0, ['id; DROP TABLE users--']));
});

test('Zod validation schemas reject SQLi in constrained login, registration, and order fields', () => {
    // Email login/register rejects SQLi strings not forming valid emails
    assert.throws(() => registerSchema.parse({
        name: 'Test',
        email: "' OR '1'='1' --",
        password: 'StrongPass!2026',
        phone: '01012345678',
    }));

    assert.throws(() => loginSchema.parse({
        identifier: '',
        password: '123',
    }));

    // Literal strings pass schema only as safe bound parameter values (never SQL syntax)
    const literalAttempt = loginSchema.parse({
        identifier: "admin'--",
        password: "' OR '1'='1' --",
    });
    assert.equal(literalAttempt.identifier, "admin'--");

    // Non-numeric / SQLi deliveryFee or phone rejected before DB
    assert.throws(() => createDeliveryOrderSchema.parse({
        customerName: 'Test',
        customerPhone: '1 OR 1=1',
        deliveryAddress: 'Assiut',
        deliveryFee: "10; DROP TABLE delivery_orders--",
    }));

    assert.throws(() => updateDeliveryOrderSchema.parse({
        status: "pending' OR '1'='1",
    }));
});

// =====================================================================
// 3. Raw PostgreSQL Error Masking Tests
// =====================================================================
test('errorHandler maps PostgreSQL SQLSTATE codes cleanly and leaks zero schema/query details', () => {
    const prevEnv = process.env.NODE_ENV;
    try {
        process.env.NODE_ENV = 'production';

        const makeReq = (id) => ({ id, method: 'POST', originalUrl: '/api/orders', ip: '127.0.0.1' });

        // 23505 -> 409 conflict without leaking table/key/value
        const uniqueErr = new Error('duplicate key value violates unique constraint "users_email_key"');
        uniqueErr.code = '23505';
        uniqueErr.detail = 'Key (email)=(victim@example.com) already exists.';
        uniqueErr.constraint = 'users_email_key';
        uniqueErr.table = 'users';
        const res23505 = createMockRes();
        errorHandler(uniqueErr, makeReq('pg1'), res23505, () => {});
        assert.equal(res23505.statusCode, 409);
        assert.equal(JSON.stringify(res23505.body).includes('users_email_key'), false);
        assert.equal(JSON.stringify(res23505.body).includes('victim@example.com'), false);

        // 23503 -> 400 foreign key error without leaking table
        const fkErr = new Error('insert or update on table "bookings" violates foreign key constraint "bookings_provider_id_fkey"');
        fkErr.code = '23503';
        fkErr.table = 'bookings';
        fkErr.constraint = 'bookings_provider_id_fkey';
        const res23503 = createMockRes();
        errorHandler(fkErr, makeReq('pg2'), res23503, () => {});
        assert.equal(res23503.statusCode, 400);
        assert.equal(JSON.stringify(res23503.body).includes('bookings'), false);

        // 22P02 -> 400 invalid input syntax
        const syntaxErr = new Error('invalid input syntax for type integer: "DROP TABLE"');
        syntaxErr.code = '22P02';
        const res22p02 = createMockRes();
        errorHandler(syntaxErr, makeReq('pg3'), res22p02, () => {});
        assert.equal(res22p02.statusCode, 400);
        assert.equal(JSON.stringify(res22p02.body).includes('integer'), false);

        // 23502 -> 400 not null violation without leaking column
        const notNullErr = new Error('null value in column "price" of relation "bookings" violates not-null constraint');
        notNullErr.code = '23502';
        notNullErr.column = 'price';
        notNullErr.table = 'bookings';
        const res23502 = createMockRes();
        errorHandler(notNullErr, makeReq('pg4'), res23502, () => {});
        assert.equal(res23502.statusCode, 400);
        assert.equal(JSON.stringify(res23502.body).includes('price'), false);

        // Unhandled 42P01 -> 500 generic Arabic message + REF ID, zero relation/table/SQL leakage
        const relErr = new Error('relation "internal_secret_ledger" does not exist');
        relErr.code = '42P01';
        relErr.schema = 'public';
        relErr.table = 'internal_secret_ledger';
        const res42p01 = createMockRes();
        errorHandler(relErr, makeReq('pg5'), res42p01, () => {});
        assert.equal(res42p01.statusCode, 500);
        assert.match(res42p01.body.refId, /^REF-/);
        assert.equal(JSON.stringify(res42p01.body).includes('internal_secret_ledger'), false);
        assert.equal(JSON.stringify(res42p01.body).includes('relation'), false);
    } finally {
        process.env.NODE_ENV = prevEnv;
    }
});
