const fs = require('fs');
const path = require('path');
const admin = require('firebase-admin');
const logger = require('./logger');

let _hasServiceAccountCredential = false;

const loadServiceAccountFromFile = () => {
    const targetPath = process.env.FIREBASE_SERVICE_ACCOUNT_PATH || path.join(__dirname, '../config/firebase-service-account.json');
    try {
        if (!fs.existsSync(targetPath)) return null;
        const raw = fs.readFileSync(targetPath, 'utf8');
        const obj = JSON.parse(raw);
        if (!obj || !obj.project_id || !obj.client_email || !obj.private_key) return null;
        return {
            projectId: obj.project_id,
            clientEmail: obj.client_email,
            privateKey: obj.private_key,
        };
    } catch (err) {
        logger.warn(`⚠️ Failed to read Firebase service account file (${targetPath}): ${err.message}`);
        return null;
    }
};

const normalizePrivateKey = (rawKey = '') => {
    let key = String(rawKey || '').trim();

    // Remove surrounding quotes that can be injected by env editors.
    if ((key.startsWith('"') && key.endsWith('"')) || (key.startsWith("'") && key.endsWith("'")) || (key.startsWith('`') && key.endsWith('`'))) {
        key = key.slice(1, -1);
    }

    // Normalize escaped and platform newlines.
    key = key.replace(/\\r/g, '');
    key = key.replace(/\\n/g, '\n');
    key = key.replace(/\r/g, '');

    // Ensure valid PEM boundary line breaks.
    key = key.replace(/-----BEGIN PRIVATE KEY-----\s*/, '-----BEGIN PRIVATE KEY-----\n');
    key = key.replace(/\s*-----END PRIVATE KEY-----/, '\n-----END PRIVATE KEY-----');

    // Trim trailing spaces from each line without touching payload characters.
    key = key
        .split('\n')
        .map((line) => line.trimEnd())
        .join('\n')
        .trim();

    return `${key}\n`;
};

const parseServiceAccountFromEnv = () => {
    const rawJson = process.env.FIREBASE_SERVICE_ACCOUNT_JSON;
    if (!rawJson) return null;

    try {
        // Accept either direct JSON string or base64-encoded JSON.
        const decoded = rawJson.trim().startsWith('{')
            ? rawJson
            : Buffer.from(rawJson, 'base64').toString('utf8');

        const obj = JSON.parse(decoded);
        return {
            projectId: obj.project_id,
            clientEmail: obj.client_email,
            privateKey: obj.private_key,
        };
    } catch (err) {
        logger.warn(`⚠️ Failed to parse FIREBASE_SERVICE_ACCOUNT_JSON: ${err.message}`);
        return null;
    }
};

/**
 * Initialize Firebase Admin SDK
 * Uses environment variables for service account credentials
 */
const initializeFirebase = () => {
    try {
        if (admin.apps.length > 0) {
            return admin.app();
        }

        const serviceAccountEnv = parseServiceAccountFromEnv();
        const envPrivateKeyRaw = process.env.FIREBASE_PRIVATE_KEY || (process.env.FIREBASE_PRIVATE_KEY_BASE64
            ? Buffer.from(process.env.FIREBASE_PRIVATE_KEY_BASE64, 'base64').toString('utf8')
            : null);
        const hasExplicitEnvCreds = Boolean(
            (serviceAccountEnv?.projectId && serviceAccountEnv?.clientEmail && serviceAccountEnv?.privateKey) ||
            ((process.env.FIREBASE_PROJECT_ID || process.env.NEXT_PUBLIC_FIREBASE_PROJECT_ID) && process.env.FIREBASE_CLIENT_EMAIL && envPrivateKeyRaw)
        );
        const fileCreds = hasExplicitEnvCreds ? null : loadServiceAccountFromFile();

        const projectId = serviceAccountEnv?.projectId || process.env.FIREBASE_PROJECT_ID || process.env.NEXT_PUBLIC_FIREBASE_PROJECT_ID || fileCreds?.projectId;
        const clientEmail = serviceAccountEnv?.clientEmail || process.env.FIREBASE_CLIENT_EMAIL || fileCreds?.clientEmail;
        const privateKey = serviceAccountEnv?.privateKey || envPrivateKeyRaw || fileCreds?.privateKey;

        if (!projectId) {
            logger.warn('⚠️ Firebase Project ID missing. Google Sync/FCM will be limited.');
            return null;
        }

        // Production / Local setup with Service Account
        if (clientEmail && privateKey) {
            const formattedKey = normalizePrivateKey(privateKey);

            admin.initializeApp({
                credential: admin.credential.cert({
                    projectId,
                    clientEmail,
                    privateKey: formattedKey,
                }),
            });
            _hasServiceAccountCredential = true;
            logger.info(`🚀 Firebase Admin SDK initialized with Service Account (${projectId})`);
        } else {
            _hasServiceAccountCredential = false;
            admin.initializeApp({
                projectId: projectId
            });
            logger.warn(`ℹ️ Firebase initialized in LIMITED mode (Project ID: ${projectId}). Missing FIREBASE_CLIENT_EMAIL or FIREBASE_PRIVATE_KEY — Token verification & FCM will fail in production.`);
        }

        return admin.app();
    } catch (error) {
        _hasServiceAccountCredential = false;
        logger.error(`❌ Firebase initialization failed: ${error.message}`);
        return null;
    }
};

const isFirebaseAdminReady = () => Boolean(admin.apps.length > 0 && _hasServiceAccountCredential);

module.exports = {
    admin,
    initializeFirebase,
    isFirebaseAdminReady
};
