const express = require("express");
const http = require("http");
const WebSocket = require("ws");
const cors = require("cors");
const path = require("path");
const fs = require("fs");
const crypto = require("crypto");
const jwt = require("jsonwebtoken");
const bcrypt = require("bcryptjs");
const Database = require("better-sqlite3");
const multer = require("multer");
const admin = require("firebase-admin");
const webPush = require("web-push");

// ============================================
// ЦВЕТНЫЕ ЛОГИ
// ============================================
const colors = { reset: "\x1b[0m", red: "\x1b[31m", green: "\x1b[32m", yellow: "\x1b[33m", blue: "\x1b[34m", magenta: "\x1b[35m", cyan: "\x1b[36m", gray: "\x1b[90m" };
function logInfo(msg) { console.log(`${colors.gray}[${new Date().toLocaleTimeString()}]${colors.reset} ${colors.cyan}ℹ INFO${colors.reset}: ${msg}`); }
function logSuccess(msg) { console.log(`${colors.gray}[${new Date().toLocaleTimeString()}]${colors.reset} ${colors.green}✅ OK${colors.reset}: ${msg}`); }
function logWarn(msg) { console.log(`${colors.gray}[${new Date().toLocaleTimeString()}]${colors.reset} ${colors.yellow}⚠ WARN${colors.reset}: ${msg}`); }
function logError(msg) { console.error(`${colors.gray}[${new Date().toLocaleTimeString()}]${colors.reset} ${colors.red}❌ ERROR${colors.reset}: ${msg}`); }
function logWS(msg) { console.log(`${colors.gray}[${new Date().toLocaleTimeString()}]${colors.reset} ${colors.blue}🔌 WS${colors.reset}: ${msg}`); }

// ============================================
// FIREBASE
// ============================================
let firebaseReady = false;
try {
    const serviceAccountPath = process.env.FLASH_FIREBASE_ACCOUNT || path.join(__dirname, "firebase-service-account.json");
    if (fs.existsSync(serviceAccountPath)) {
        const serviceAccount = require(serviceAccountPath);
        admin.initializeApp({ credential: admin.credential.cert(serviceAccount) });
        firebaseReady = true;
        logSuccess("Firebase Admin инициализирован.");
    } else logWarn("Firebase Admin НЕ инициализирован (нет service account).");
} catch (e) { logWarn("Firebase Admin НЕ инициализирован: " + e.message); }

// ============================================
// КОНФИГ И БАЗА
// ============================================
const CONFIG_PATH = process.env.FLASH_CONFIG || path.join(__dirname, "server.json");
if (!fs.existsSync(CONFIG_PATH)) { logError("server.json not found!"); process.exit(1); }
const CONFIG = JSON.parse(fs.readFileSync(CONFIG_PATH, "utf-8"));
const PORT = Number(process.env.PORT || CONFIG.port || 8080);
const SERVER_PASSWORD = CONFIG.password || "";
const REGISTRATION_OPEN = CONFIG.registration_open !== false;
const CAPTCHA_ENABLED = !!CONFIG.captcha_enabled && !!CONFIG.recaptcha_secret && !!CONFIG.recaptcha_site_key;

// JWT-секреты: если битые/короткие/с мусором — генерим новые и пишем в server.json
const BAD_SECRET_RE = /впиши|сюда|example|change.?me|placeholder/i;
function isHex(s) { return typeof s === "string" && /^[0-9a-f]+$/i.test(s); }
function ensureSecret(name, current) {
    if (current && current.length >= 32 && !BAD_SECRET_RE.test(current) && isHex(current)) return current;
    const gen = crypto.randomBytes(32).toString("hex");
    CONFIG[name] = gen;
    try { fs.writeFileSync(CONFIG_PATH, JSON.stringify(CONFIG, null, 4)); } catch (e) {}
    logWarn(`${name} был невалидным — сгенерирован новый.`);
    return gen;
}
const JWT_SECRET = ensureSecret("jwt_secret", CONFIG.jwt_secret);
const CONNECT_SECRET = ensureSecret("connect_secret", CONFIG.connect_secret);
const JWT_OPTS = { algorithms: ['HS256'] };

const DATA_DIR = process.env.FLASH_DATA_DIR || path.join(__dirname, "data");
if (!fs.existsSync(DATA_DIR)) fs.mkdirSync(DATA_DIR, { recursive: true });
const UPLOADS_DIR = process.env.FLASH_UPLOADS_DIR || path.join(__dirname, "uploads");
if (!fs.existsSync(UPLOADS_DIR)) fs.mkdirSync(UPLOADS_DIR, { recursive: true });

const db = new Database(path.join(DATA_DIR, "flash.db"));
db.pragma("journal_mode = WAL");
db.pragma("foreign_keys = ON");

// ============================================
// ТАБЛИЦЫ
// ============================================
db.exec(`
    CREATE TABLE IF NOT EXISTS users (
        id TEXT PRIMARY KEY, username TEXT UNIQUE NOT NULL, display_name TEXT NOT NULL,
        password_hash TEXT NOT NULL, avatar_url TEXT DEFAULT '', bio TEXT DEFAULT '',
        created_at INTEGER NOT NULL, last_seen INTEGER NOT NULL,
        is_banned INTEGER DEFAULT 0, is_admin INTEGER DEFAULT 0, badge TEXT DEFAULT ''
    );
    CREATE TABLE IF NOT EXISTS chats (
        id TEXT PRIMARY KEY, name TEXT, type TEXT DEFAULT 'direct', bio TEXT DEFAULT '',
        username TEXT DEFAULT '', invite_code TEXT DEFAULT '', is_public INTEGER DEFAULT 0,
        avatar_url TEXT DEFAULT '', created_by TEXT, created_at INTEGER NOT NULL,
        chat_key TEXT DEFAULT ''
    );
    CREATE TABLE IF NOT EXISTS chat_members (
        chat_id TEXT NOT NULL, user_id TEXT NOT NULL, joined_at INTEGER NOT NULL,
        last_read_at INTEGER DEFAULT 0, is_pinned INTEGER DEFAULT 0, is_blocked INTEGER DEFAULT 0,
        is_muted INTEGER DEFAULT 0, role TEXT DEFAULT 'member', PRIMARY KEY (chat_id, user_id)
    );
    CREATE TABLE IF NOT EXISTS messages (
        id TEXT PRIMARY KEY, chat_id TEXT NOT NULL, sender_id TEXT NOT NULL,
        content_encrypted TEXT NOT NULL, iv TEXT NOT NULL, reply_to TEXT,
        created_at INTEGER NOT NULL, is_deleted INTEGER DEFAULT 0,
        file_id TEXT, is_sticker INTEGER DEFAULT 0, is_pinned INTEGER DEFAULT 0,
        kind TEXT DEFAULT 'text', duration INTEGER DEFAULT 0
    );
    CREATE TABLE IF NOT EXISTS files (
        id TEXT PRIMARY KEY, hash TEXT UNIQUE NOT NULL, file_path TEXT NOT NULL,
        file_name TEXT NOT NULL, mime_type TEXT, size INTEGER, created_at INTEGER NOT NULL,
        owner_id TEXT DEFAULT ''
    );
    CREATE TABLE IF NOT EXISTS reports (
        id TEXT PRIMARY KEY, reporter_id TEXT, target_type TEXT, target_id TEXT, reason TEXT, created_at INTEGER NOT NULL
    );
    CREATE TABLE IF NOT EXISTS sticker_packs (
        id TEXT PRIMARY KEY, name TEXT NOT NULL, creator_id TEXT NOT NULL, created_at INTEGER NOT NULL
    );
    CREATE TABLE IF NOT EXISTS stickers (
        id TEXT PRIMARY KEY, pack_id TEXT NOT NULL, file_id TEXT NOT NULL, created_at INTEGER NOT NULL
    );
    CREATE TABLE IF NOT EXISTS user_sticker_packs (
        user_id TEXT NOT NULL, pack_id TEXT NOT NULL, PRIMARY KEY (user_id, pack_id)
    );
    CREATE TABLE IF NOT EXISTS push_tokens (
        user_id TEXT NOT NULL, token TEXT NOT NULL, platform TEXT DEFAULT 'web',
        PRIMARY KEY (user_id, token)
    );
    CREATE TABLE IF NOT EXISTS revoked_tokens (
        jti TEXT PRIMARY KEY, expires_at INTEGER NOT NULL
    );
    CREATE TABLE IF NOT EXISTS sessions (
        id TEXT PRIMARY KEY, user_id TEXT NOT NULL, created_at INTEGER NOT NULL,
        last_seen INTEGER NOT NULL, expires_at INTEGER NOT NULL,
        ip TEXT DEFAULT '', platform TEXT DEFAULT '', user_agent TEXT DEFAULT ''
    );
    CREATE TABLE IF NOT EXISTS admin_logs (
        id TEXT PRIMARY KEY, admin_id TEXT, action TEXT NOT NULL, target_id TEXT, details TEXT, created_at INTEGER NOT NULL
    );
    CREATE TABLE IF NOT EXISTS message_reactions (
        message_id TEXT NOT NULL, user_id TEXT NOT NULL, emoji TEXT NOT NULL,
        created_at INTEGER NOT NULL, PRIMARY KEY (message_id, user_id)
    );
    CREATE INDEX IF NOT EXISTS idx_messages_chat ON messages(chat_id, created_at);
    CREATE INDEX IF NOT EXISTS idx_chat_members_user ON chat_members(user_id);
    CREATE INDEX IF NOT EXISTS idx_sessions_user ON sessions(user_id, last_seen);
    CREATE INDEX IF NOT EXISTS idx_reactions_message ON message_reactions(message_id);
`);

function generateChatKey() { return crypto.randomBytes(32).toString("base64"); }
function generateInviteCode() { return crypto.randomBytes(8).toString("hex"); }
function makeToken(userId) { return jwt.sign({ userId, jti: uuid() }, JWT_SECRET, { expiresIn: "30d" }); }
function tokenJti(token) { try { return jwt.decode(token)?.jti || ""; } catch (e) { return ""; } }
function isTokenRevoked(token) { const jti = tokenJti(token); return !!jti && !!db.prepare("SELECT 1 FROM revoked_tokens WHERE jti = ?").get(jti); }
function revokeToken(token) { const jti = tokenJti(token); if (!jti) return; const decoded = jwt.decode(token); db.prepare("INSERT OR REPLACE INTO revoked_tokens (jti, expires_at) VALUES (?, ?)").run(jti, decoded?.exp ? decoded.exp * 1000 : Date.now() + 30 * 86400000); }

// ---------- сессии (менеджер устройств) ----------
function clientIp(req) {
    const forwarded = String(req.headers["x-forwarded-for"] || "").split(",")[0].trim();
    return forwarded || req.socket?.remoteAddress || "";
}
function detectPlatform(req) {
    const requested = cleanString(req.body && req.body.platform, 24).toLowerCase();
    if (requested) return requested;
    const ua = String(req.headers["user-agent"] || "").toLowerCase();
    if (ua.includes("android")) return "android";
    if (ua.includes("iphone") || ua.includes("ipad")) return "ios";
    if (ua.includes("windows")) return "windows";
    if (ua.includes("mac os")) return "macos";
    if (ua.includes("linux")) return "linux";
    return "web";
}
function registerSession(req, token) {
    const decoded = jwt.decode(token) || {};
    if (!decoded.jti) return;
    const now = Date.now();
    db.prepare("INSERT OR REPLACE INTO sessions (id, user_id, created_at, last_seen, expires_at, ip, platform, user_agent) VALUES (?, ?, ?, ?, ?, ?, ?, ?)")
        .run(decoded.jti, decoded.userId, decoded.iat ? decoded.iat * 1000 : now, now, decoded.exp ? decoded.exp * 1000 : now + 30 * 86400000, clientIp(req), detectPlatform(req), String(req.headers["user-agent"] || "").slice(0, 300));
    db.prepare("DELETE FROM sessions WHERE expires_at < ?").run(now);
}
function touchSession(req, token) {
    const decoded = jwt.decode(token) || {};
    if (!decoded.jti) return;
    const row = db.prepare("SELECT last_seen FROM sessions WHERE id = ?").get(decoded.jti);
    if (!row) return registerSession(req, token);
    const now = Date.now();
    if (now - row.last_seen > 60000) db.prepare("UPDATE sessions SET last_seen = ? WHERE id = ?").run(now, decoded.jti);
}
function revokeSession(sessionId, userId) {
    const row = db.prepare("SELECT id, expires_at FROM sessions WHERE id = ? AND user_id = ?").get(sessionId, userId);
    if (!row) return false;
    db.prepare("INSERT OR REPLACE INTO revoked_tokens (jti, expires_at) VALUES (?, ?)").run(row.id, row.expires_at);
    db.prepare("DELETE FROM sessions WHERE id = ?").run(row.id);
    kickSessionSockets(userId, row.id);
    return true;
}

// Немедленно отключает активные WebSocket-соединения сессии, чтобы устройство,
// которое сейчас онлайн, сразу разлогинилось, а не ждало следующего запроса.
function kickSessionSockets(userId, jti) {
    if (!jti) return;
    clients.get(userId)?.forEach(ws => {
        if (ws.jti === jti) { try { ws.close(1008, "token_revoked"); } catch (e) {} }
    });
}
function adminLog(req, action, targetId, details) { try { db.prepare("INSERT INTO admin_logs (id, admin_id, action, target_id, details, created_at) VALUES (?, ?, ?, ?, ?, ?)").run(uuid(), req.userId, action, targetId || "", details ? JSON.stringify(details) : "", Date.now()); } catch (e) {} }
setInterval(() => { try { db.prepare("DELETE FROM revoked_tokens WHERE expires_at < ?").run(Date.now()); } catch (e) {} }, 3600000).unref();

// Миграции
try {
    const userCols = db.prepare("PRAGMA table_info(users)").all();
    if (!userCols.some(c => c.name === "is_banned")) db.exec("ALTER TABLE users ADD COLUMN is_banned INTEGER DEFAULT 0");
    if (!userCols.some(c => c.name === "is_admin")) db.exec("ALTER TABLE users ADD COLUMN is_admin INTEGER DEFAULT 0");
    if (!userCols.some(c => c.name === "badge")) db.exec("ALTER TABLE users ADD COLUMN badge TEXT DEFAULT ''");
    if (!userCols.some(c => c.name === "avatar_url")) db.exec("ALTER TABLE users ADD COLUMN avatar_url TEXT DEFAULT ''");
    if (!userCols.some(c => c.name === "name_style")) db.exec("ALTER TABLE users ADD COLUMN name_style TEXT DEFAULT ''");

    const chatsInfo = db.prepare("PRAGMA table_info(chats)").all();
    if (!chatsInfo.some(c => c.name === "type")) db.exec("ALTER TABLE chats ADD COLUMN type TEXT DEFAULT 'direct'");
    if (!chatsInfo.some(c => c.name === "bio")) db.exec("ALTER TABLE chats ADD COLUMN bio TEXT DEFAULT ''");
    if (!chatsInfo.some(c => c.name === "username")) db.exec("ALTER TABLE chats ADD COLUMN username TEXT DEFAULT ''");
    if (!chatsInfo.some(c => c.name === "invite_code")) db.exec("ALTER TABLE chats ADD COLUMN invite_code TEXT DEFAULT ''");
    if (!chatsInfo.some(c => c.name === "is_public")) db.exec("ALTER TABLE chats ADD COLUMN is_public INTEGER DEFAULT 0");
    if (!chatsInfo.some(c => c.name === "avatar_url")) db.exec("ALTER TABLE chats ADD COLUMN avatar_url TEXT DEFAULT ''");
    if (!chatsInfo.some(c => c.name === "chat_key")) db.exec("ALTER TABLE chats ADD COLUMN chat_key TEXT DEFAULT ''");

    const membersInfo = db.prepare("PRAGMA table_info(chat_members)").all();
    if (!membersInfo.some(c => c.name === "last_read_at")) db.exec("ALTER TABLE chat_members ADD COLUMN last_read_at INTEGER DEFAULT 0");
    if (!membersInfo.some(c => c.name === "is_pinned")) db.exec("ALTER TABLE chat_members ADD COLUMN is_pinned INTEGER DEFAULT 0");
    if (!membersInfo.some(c => c.name === "is_blocked")) db.exec("ALTER TABLE chat_members ADD COLUMN is_blocked INTEGER DEFAULT 0");
    if (!membersInfo.some(c => c.name === "is_muted")) db.exec("ALTER TABLE chat_members ADD COLUMN is_muted INTEGER DEFAULT 0");
    if (!membersInfo.some(c => c.name === "role")) db.exec("ALTER TABLE chat_members ADD COLUMN role TEXT DEFAULT 'member'");

    const messagesInfo = db.prepare("PRAGMA table_info(messages)").all();
    if (!messagesInfo.some(c => c.name === "reply_to")) db.exec("ALTER TABLE messages ADD COLUMN reply_to TEXT");
    if (!messagesInfo.some(c => c.name === "file_id")) db.exec("ALTER TABLE messages ADD COLUMN file_id TEXT");
    if (!messagesInfo.some(c => c.name === "is_sticker")) db.exec("ALTER TABLE messages ADD COLUMN is_sticker INTEGER DEFAULT 0");
    if (!messagesInfo.some(c => c.name === "is_pinned")) db.exec("ALTER TABLE messages ADD COLUMN is_pinned INTEGER DEFAULT 0");
    if (!messagesInfo.some(c => c.name === "kind")) db.exec("ALTER TABLE messages ADD COLUMN kind TEXT DEFAULT 'text'");
    if (!messagesInfo.some(c => c.name === "duration")) db.exec("ALTER TABLE messages ADD COLUMN duration INTEGER DEFAULT 0");

    const filesInfo = db.prepare("PRAGMA table_info(files)").all();
    if (!filesInfo.some(c => c.name === "owner_id")) db.exec("ALTER TABLE files ADD COLUMN owner_id TEXT DEFAULT ''");

    const emptyChats = db.prepare("SELECT id FROM chats WHERE chat_key = '' OR chat_key IS NULL").all();
    for (const c of emptyChats) db.prepare("UPDATE chats SET chat_key = ? WHERE id = ?").run(generateChatKey(), c.id);
    if (emptyChats.length > 0) logInfo(`Сгенерированы chat_key для ${emptyChats.length} чатов`);
} catch (e) { logError("Migration error: " + e.message); }

// ============================================
// MULTER + MAGIC BYTES
// ============================================
const storage = multer.diskStorage({
    destination: (req, file, cb) => cb(null, UPLOADS_DIR),
    filename: (req, file, cb) => cb(null, crypto.randomUUID() + path.extname(file.originalname).toLowerCase())
});

const upload = multer({
    storage,
    limits: { fileSize: 50 * 1024 * 1024 },
    fileFilter: (req, file, cb) => {
        // Messengers should be able to send arbitrary documents. Block only
        // content that can execute in the browser origin when opened directly.
        const blockedExt = new Set([".html", ".htm", ".xhtml", ".shtml", ".svg", ".js", ".mjs", ".php", ".phtml"]);
        const blockedMimes = new Set([
            "text/html",
            "application/xhtml+xml",
            "image/svg+xml",
            "application/javascript",
            "text/javascript",
            "application/x-javascript",
        ]);
        const ext = path.extname(file.originalname).toLowerCase();
        if (blockedExt.has(ext) || blockedMimes.has(file.mimetype)) {
            return cb(new Error("invalid_file_type"));
        }
        cb(null, true);
    }
});

// HTML/XML/SVG/JS disguised under a harmless extension must not be stored.
function startsWithActiveContent(filePath) {
    try {
        const buffer = Buffer.alloc(256);
        const fd = fs.openSync(filePath, "r");
        const bytesRead = fs.readSync(fd, buffer, 0, buffer.length, 0);
        fs.closeSync(fd);
        const head = buffer
            .toString("utf8", 0, bytesRead)
            .replace(/^\uFEFF/, "")
            .trimStart()
            .toLowerCase();
        return (
            head.startsWith("<!doctype html") ||
            head.startsWith("<html") ||
            head.startsWith("<head") ||
            head.startsWith("<body") ||
            head.startsWith("<?xml") ||
            head.startsWith("<svg") ||
            head.startsWith("<script")
        );
    } catch (e) {
        return false;
    }
}

function checkMagicBytes(filePath, allowedTypes) {
    try {
        const buffer = Buffer.alloc(16);
        const fd = fs.openSync(filePath, 'r');
        const bytesRead = fs.readSync(fd, buffer, 0, 16, 0);
        fs.closeSync(fd);
        if (bytesRead < 4) return false;
        const hex = buffer.toString('hex').toUpperCase();
        const ascii8 = buffer.toString('ascii', 8, Math.min(12, bytesRead));
        const ftyp = buffer.toString('ascii', 4, 8) === 'ftyp';

        if (allowedTypes.includes('image')) {
            if (hex.startsWith('89504E47')) return true;                       // PNG
            if (hex.startsWith('FFD8FF')) return true;                          // JPEG
            if (hex.startsWith('47494638')) return true;                        // GIF
            if (hex.startsWith('52494646') && ascii8 === 'WEBP') return true;   // WebP
            // HEIC/HEIF/AVIF (iPhone/macOS photos and modern Android)
            if (ftyp && ['heic', 'heix', 'hevc', 'heim', 'heis', 'hevm', 'hevs', 'mif1', 'msf1', 'avif', 'avis'].includes(ascii8)) return true;
        }
        if (allowedTypes.includes('video')) {
            if (ftyp) return true;                                             // MP4/MOV/M4V
            if (hex.startsWith('1A45DFA3')) return true;                       // WebM/MKV
            if (hex.startsWith('52494646') && ascii8 === 'AVI ') return true;   // AVI
        }
        if (allowedTypes.includes('audio')) {
            if (hex.startsWith('494433')) return true;                          // MP3 (ID3)
            if (hex.startsWith('FFFB') || hex.startsWith('FFF3') || hex.startsWith('FFF2')) return true;
            if (hex.startsWith('52494646') && ascii8 === 'WAVE') return true;   // WAV
            if (hex.startsWith('4F676753')) return true;                        // OGG
        }
        if (allowedTypes.includes('pdf') && hex.startsWith('25504446')) return true;
        if (allowedTypes.includes('archive')) {
            if (hex.startsWith('504B0304')) return true;                        // ZIP/DOCX/XLSX
            if (hex.startsWith('52617221')) return true;                        // RAR
            if (hex.startsWith('377ABCAF')) return true;                        // 7z
        }
        return false;
    } catch (e) { return false; }
}

// ============================================
// RATE LIMIT
// ============================================
const rateBuckets = new Map();
function rateLimit(key, max, windowMs) {
    const now = Date.now(); let entry = rateBuckets.get(key);
    if (!entry || now > entry.reset) { entry = { count: 0, reset: now + windowMs }; rateBuckets.set(key, entry); }
    entry.count++; return entry.count > max;
}
setInterval(() => { const now = Date.now(); for (const [k, v] of rateBuckets) if (now > v.reset) rateBuckets.delete(k); }, 300000);
function rateLimitMiddleware(name, max, windowMs) {
    return (req, res, next) => {
        const ip = req.ip || req.connection?.remoteAddress || "unknown";
        if (rateLimit(`${name}:${ip}`, max, windowMs)) return res.status(429).json({ error: "rate_limited" });
        next();
    };
}

// ============================================
// EXPRESS
// ============================================
const app = express();
app.set("trust proxy", 1);
const ALLOWED_ORIGINS = (process.env.FLASH_ALLOWED_ORIGINS || "").split(",").map(s => s.trim()).filter(Boolean);
function isAllowedOrigin(origin) {
    if (!origin) return true;
    if (!ALLOWED_ORIGINS.length) return true;
    return ALLOWED_ORIGINS.includes(origin) || ALLOWED_ORIGINS.includes("*");
}
app.use(cors({
    origin: (origin, cb) => isAllowedOrigin(origin) ? cb(null, true) : cb(new Error("origin_not_allowed")),
    credentials: true
}));
app.use((req, res, next) => {
    res.setHeader("X-Content-Type-Options", "nosniff");
    res.setHeader("Referrer-Policy", "no-referrer");
    res.setHeader("X-Frame-Options", "DENY");
    res.setHeader("Permissions-Policy", "geolocation=(), microphone=(self), camera=(self)");
    res.setHeader(
        "Content-Security-Policy",
        "default-src 'self'; script-src 'self' 'unsafe-inline' https://www.google.com https://www.gstatic.com; " +
        "style-src 'self' 'unsafe-inline'; img-src 'self' data: blob: https:; media-src 'self' blob:; " +
        "connect-src 'self' https: wss: ws:; font-src 'self' data:; frame-src https://www.google.com; " +
        "object-src 'none'; base-uri 'self'; frame-ancestors 'none'"
    );
    next();
});
app.use(express.json({ limit: "10mb" }));

// /uploads — ТОЛЬКО картинки (аватарки). Остальное — через /api/files/:id с auth.
const AVATAR_EXT = [".png", ".jpg", ".jpeg", ".gif", ".webp"];
app.use("/uploads", (req, res, next) => {
    const ext = path.extname(req.path).toLowerCase();
    if (!AVATAR_EXT.includes(ext)) return res.status(404).end();
    res.setHeader("X-Content-Type-Options", "nosniff");
    res.setHeader("Content-Security-Policy", "default-src 'none'; img-src 'self'; style-src 'unsafe-inline'");
    next();
}, express.static(UPLOADS_DIR, { dotfiles: "deny" }));



app.get("/join/:code", (req, res) => res.sendFile(path.join(__dirname, "public", "invite.html")));

// Раздача статики с автоматическим добавлением .html
// Теперь /download отдаст download.html, а /admin отдаст admin.html
app.use(express.static(path.join(__dirname, "public"), {
    extensions: ["html"],
    dotfiles: "deny"
}));

function uuid() { return crypto.randomUUID(); }
function getUserById(id) { return db.prepare("SELECT id, username, display_name, avatar_url, bio, created_at, last_seen, is_banned, is_admin, badge, name_style FROM users WHERE id = ?").get(id); }
function getUserByUsername(u) { return db.prepare("SELECT * FROM users WHERE username = ?").get(u.toLowerCase()); }
function cleanString(s, maxLen = 200) { return String(s == null ? "" : s).trim().slice(0, maxLen); }

function messageReactions(msgId) {
    const rows = db.prepare("SELECT emoji, user_id FROM message_reactions WHERE message_id = ? ORDER BY created_at").all(msgId);
    const grouped = new Map();
    for (const row of rows) {
        if (!grouped.has(row.emoji)) grouped.set(row.emoji, []);
        grouped.get(row.emoji).push(row.user_id);
    }
    return Array.from(grouped.entries()).map(([emoji, users]) => ({ emoji, count: users.length, users }));
}

function attachReactions(messages) {
    if (!messages.length) return messages;
    const placeholders = messages.map(() => "?").join(",");
    const rows = db.prepare(`SELECT message_id, emoji, user_id FROM message_reactions WHERE message_id IN (${placeholders}) ORDER BY created_at`).all(...messages.map(m => m.id));
    const grouped = new Map();
    for (const row of rows) {
        if (!grouped.has(row.message_id)) grouped.set(row.message_id, new Map());
        const byEmoji = grouped.get(row.message_id);
        if (!byEmoji.has(row.emoji)) byEmoji.set(row.emoji, []);
        byEmoji.get(row.emoji).push(row.user_id);
    }
    for (const message of messages) {
        const byEmoji = grouped.get(message.id);
        message.reactions = byEmoji ? Array.from(byEmoji.entries()).map(([emoji, users]) => ({ emoji, count: users.length, users })) : [];
    }
    return messages;
}

// ============================================
// МИДЛВАРЫ
// ============================================
const lastSeenUpdates = new Map();

function auth(req, res, next) {
    const header = req.headers.authorization;
    if (!header || !header.startsWith("Bearer ")) return res.status(401).json({ error: "no_token" });
    try {
        const token = header.slice(7);
        if (isTokenRevoked(token)) return res.status(401).json({ error: "token_revoked" });
        const payload = jwt.verify(token, JWT_SECRET, JWT_OPTS);
        const user = db.prepare("SELECT is_banned FROM users WHERE id = ?").get(payload.userId);
        if (!user) return res.status(401).json({ error: "user_deleted" });
        if (user.is_banned) return res.status(403).json({ error: "user_banned" });
        req.userId = payload.userId;
        req.token = token;
        touchSession(req, token);
        const now = Date.now();
        if (now - (lastSeenUpdates.get(req.userId) || 0) > 60000) {
            db.prepare("UPDATE users SET last_seen = ? WHERE id = ?").run(now, req.userId);
            lastSeenUpdates.set(req.userId, now);
        }
        next();
    } catch (e) { return res.status(401).json({ error: "invalid_token" }); }
}
function connAuth(req, res, next) {
    if (!SERVER_PASSWORD) return next();
    const header = req.headers["x-connect-token"];
    if (!header) return res.status(401).json({ error: "no_connect_token" });
    try { jwt.verify(header, CONNECT_SECRET, JWT_OPTS); next(); } catch (e) { return res.status(401).json({ error: "invalid_connect_token" }); }
}
function adminAuth(req, res, next) {
    const user = db.prepare("SELECT is_admin, is_banned FROM users WHERE id = ?").get(req.userId);
    if (!user || user.is_admin !== 1) return res.status(403).json({ error: "not_admin" });
    if (user.is_banned === 1) return res.status(403).json({ error: "banned" });
    next();
}

// ============================================
// reCAPTCHA
// ============================================
async function verifyRecaptcha(token, expectedAction) {
    if (!CAPTCHA_ENABLED) return true;
    if (!token) return false;
    try {
        const res = await fetch("https://www.google.com/recaptcha/api/siteverify", {
            method: "POST",
            headers: { "Content-Type": "application/x-www-form-urlencoded" },
            body: `secret=${encodeURIComponent(CONFIG.recaptcha_secret)}&response=${encodeURIComponent(token)}`
        });
        const data = await res.json();
        if (!data.success) return false;
        if (typeof data.score === "number" && data.score < 0.5) return false;
        if (expectedAction && data.action && data.action !== expectedAction) return false;
        return true;
    } catch (e) { logError("recaptcha verify error: " + e.message); return false; }
}

// ============================================
// АВТОРИЗАЦИЯ
// ============================================
// ПОЛИТИКА КОНФИДЕНЦИАЛЬНОСТИ СЕРВЕРА
// Каждый сервер отдаёт свою политику из privacy.json. Владелец сервера может
// переопределить operator/contact/intro/url через блок "privacy" в server.json.
// ============================================
const PRIVACY_PATH = process.env.FLASH_PRIVACY || path.join(__dirname, "privacy.json");

function getPrivacy() {
    let data = {};
    try {
        data = JSON.parse(fs.readFileSync(PRIVACY_PATH, "utf-8"));
    } catch (e) {
        logWarn("privacy.json не найден или повреждён: " + e.message);
        data = {
            title: "Политика конфиденциальности",
            updated: "",
            intro: "Политика конфиденциальности этого сервера пока не заполнена. Обратитесь к его владельцу.",
            sections: []
        };
    }
    const override = CONFIG.privacy && typeof CONFIG.privacy === "object" ? CONFIG.privacy : {};
    return {
        ...data,
        ...override,
        operator: override.operator || data.operator || CONFIG.server_name || "Владелец сервера Flash",
        contact: override.contact || data.contact || "",
        sections: Array.isArray(override.sections) ? override.sections : (Array.isArray(data.sections) ? data.sections : [])
    };
}

function publicBaseUrl(req) {
    if (CONFIG.public_url) return String(CONFIG.public_url).replace(/\/+$/, "");
    const host = req.get("host") || "";
    let proto = String(req.headers["x-forwarded-proto"] || "").split(",")[0].trim() || req.protocol || "http";
    // За nginx запрос приходит по http, поэтому для домена без порта считаем схему https.
    const local = /^(localhost|127\.0\.0\.1|\[::1\])(:\d+)?$/i.test(host);
    if (proto === "http" && !local && !/:\d+$/.test(host)) proto = "https";
    return `${proto}://${host}`.replace(/\/+$/, "");
}

function escapeHtml(value) {
    return String(value == null ? "" : value).replace(/[&<>"']/g, (c) => ({
        "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"
    }[c]));
}

function renderPrivacyHtml(policy, url) {
    const sections = policy.sections.map((section) => {
        const paragraphs = (section.paragraphs || []).map((p) => `<p>${escapeHtml(p)}</p>`).join("");
        const bullets = (section.bullets || []).length
            ? `<ul>${section.bullets.map((b) => `<li>${escapeHtml(b)}</li>`).join("")}</ul>`
            : "";
        return `<section><h2>${escapeHtml(section.title)}</h2>${paragraphs}${bullets}</section>`;
    }).join("");
    return `<!DOCTYPE html>
<html lang="ru">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>${escapeHtml(policy.title)}</title>
<meta name="description" content="Политика конфиденциальности сервера ${escapeHtml(policy.operator)}">
<style>
*{margin:0;padding:0;box-sizing:border-box}
body{background:#08080a;color:#e9e9ef;font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif;line-height:1.65;padding:32px 16px}
main{max-width:780px;margin:0 auto;background:#0f0f12;border:1px solid #1c1c24;border-radius:16px;padding:40px}
h1{font-size:30px;line-height:1.2;margin-bottom:8px}
.meta{color:#8b8b96;font-size:13px;margin-bottom:24px}
.intro{color:#c9c9d2;margin-bottom:28px}
section{margin-top:28px}
h2{font-size:20px;margin-bottom:10px;color:#fff}
p{margin-bottom:12px;color:#c9c9d2}
ul{margin:0 0 12px 20px;color:#c9c9d2}
li{margin-bottom:7px}
a{color:#ff2d6f}
.back{display:inline-block;margin-top:32px;color:#8b8b96;text-decoration:none;font-size:14px}
@media(max-width:600px){main{padding:24px 18px}h1{font-size:24px}}
</style>
</head>
<body>
<main>
<h1>${escapeHtml(policy.title)}</h1>
<div class="meta">Обновлено: ${escapeHtml(policy.updated || "—")} · Сервер: ${escapeHtml(policy.operator)}</div>
<p class="intro">${escapeHtml(policy.intro)}</p>
${sections}
${policy.contact ? `<section><h2>Контакты</h2><p>${escapeHtml(policy.contact)}</p></section>` : ""}
<a class="back" href="/">← На главную</a>
</main>
</body>
</html>`;
}

app.get("/privacy.html", (req, res) => res.redirect(301, "/privacy"));
app.get("/privacy", (req, res) => {
    const policy = getPrivacy();
    res.setHeader("Cache-Control", "no-store");
    res.type("html").send(renderPrivacyHtml(policy, publicBaseUrl(req) + "/privacy"));
});
app.get("/api/privacy", (req, res) => {
    res.setHeader("Cache-Control", "no-store");
    res.json({ ...getPrivacy(), url: publicBaseUrl(req) + "/privacy" });
});

// ============================================
// Версия приложений: Android-клиент сам решает, показать ли необязательное обновление.
// Значения по умолчанию можно переопределить в server/app-version.json или через FLASH_APP_VERSION.
const APP_VERSION_PATH = process.env.FLASH_APP_VERSION || path.join(__dirname, "app-version.json");
function getAppVersionConfig() {
    let data = {};
    try {
        if (fs.existsSync(APP_VERSION_PATH)) data = JSON.parse(fs.readFileSync(APP_VERSION_PATH, "utf-8"));
    } catch (e) {
        logWarn("app-version.json не удалось прочитать: " + e.message);
    }
    const android = data && typeof data.android === "object" && data.android ? data.android : {};
    const build = Number(android.build);
    return {
        version: typeof android.version === "string" && android.version ? android.version : "1.1.0",
        build: Number.isFinite(build) && build > 0 ? Math.floor(build) : 14,
        url: typeof android.url === "string" && android.url ? android.url : "/flash-andriod.apk",
        min_build: Number.isFinite(Number(android.min_build)) ? Math.floor(Number(android.min_build)) : 0,
        notes: android.notes && typeof android.notes === "object"
            ? { ru: String(android.notes.ru || ""), en: String(android.notes.en || "") }
            : { ru: "", en: "" },
        published_at: android.published_at || null,
    };
}
app.get("/api/app-version", (req, res) => {
    const android = getAppVersionConfig();
    const base = publicBaseUrl(req);
    const url = /^https?:\/\//i.test(android.url) ? android.url : base + (android.url.startsWith("/") ? "" : "/") + android.url;
    res.setHeader("Cache-Control", "no-store");
    res.json({ android: { ...android, url } });
});

app.get("/api/vapid-public-key", (req, res) => res.json({ public_key: CONFIG.vapid_public_key || null }));
app.get("/api/server-info", (req, res) => res.json({
    name: CONFIG.server_name || "Flash",
    password_required: SERVER_PASSWORD.length > 0,
    registration_open: REGISTRATION_OPEN,
    captcha_enabled: CAPTCHA_ENABLED,
    captcha_site_key: CAPTCHA_ENABLED ? CONFIG.recaptcha_site_key : null,
    privacy_url: publicBaseUrl(req) + "/privacy"
}));

app.post("/api/connect", rateLimitMiddleware("connect", 30, 60000), (req, res) => {
    if (SERVER_PASSWORD.length > 0 && (req.body || {}).password !== SERVER_PASSWORD) return res.status(401).json({ error: "invalid_server_password" });
    res.json({ connect_token: jwt.sign({ type: "connect" }, CONNECT_SECRET, { expiresIn: "30d" }) });
});

app.post("/api/register", rateLimitMiddleware("register", 5, 60000), connAuth, async (req, res) => {
    if (!REGISTRATION_OPEN) return res.status(403).json({ error: "registration_closed" });
    const username = cleanString(req.body.username, 32);
    const password = String(req.body.password || "");
    const displayName = cleanString(req.body.display_name, 50);
    if (!username || !password) return res.status(400).json({ error: "missing_fields" });
    if (password.length < 6) return res.status(400).json({ error: "password_too_short" });
    const clean = username.toLowerCase().replace(/[^a-z0-9_]/g, "");
    if (clean.length < 3) return res.status(400).json({ error: "username_too_short" });
    if (getUserByUsername(clean)) return res.status(400).json({ error: "username_taken" });

    const captchaOk = await verifyRecaptcha(req.body.recaptcha_token, "register");
    if (!captchaOk) return res.status(400).json({ error: "captcha_failed" });

    const id = uuid(); const hash = await bcrypt.hash(password, 10); const now = Date.now();
    const isFirst = db.prepare("SELECT COUNT(*) as count FROM users").get().count === 0;
    db.prepare(`INSERT INTO users (id, username, display_name, password_hash, created_at, last_seen, is_admin) VALUES (?, ?, ?, ?, ?, ?, ?)`).run(id, clean, displayName || clean, hash, now, now, isFirst ? 1 : 0);
    const token = makeToken(id);
    registerSession(req, token);
    res.json({ token, user: getUserById(id) });
});

app.post("/api/login", rateLimitMiddleware("login", 10, 60000), connAuth, async (req, res) => {
    const username = cleanString(req.body.username, 32).toLowerCase();
    const password = String(req.body.password || "");
    const user = getUserByUsername(username);
    if (!user || !(await bcrypt.compare(password, user.password_hash))) return res.status(401).json({ error: "invalid_credentials" });
    if (user.is_banned) return res.status(403).json({ error: "user_banned" });

    const captchaOk = await verifyRecaptcha(req.body.recaptcha_token, "login");
    if (!captchaOk) return res.status(400).json({ error: "captcha_failed" });

    const token = makeToken(user.id);
    registerSession(req, token);
    res.json({ token, user: getUserById(user.id) });
});

app.post("/api/logout", auth, (req, res) => {
    revokeToken(req.token);
    const jti = tokenJti(req.token);
    if (jti) db.prepare("DELETE FROM sessions WHERE id = ?").run(jti);
    if (jti) kickSessionSockets(req.userId, jti);
    res.json({ ok: true });
});

// ---------------------------------------------------------------- сессии
app.get("/api/sessions", auth, (req, res) => {
    const current = tokenJti(req.token);
    const rows = db.prepare("SELECT id, created_at, last_seen, expires_at, ip, platform, user_agent FROM sessions WHERE user_id = ? ORDER BY last_seen DESC").all(req.userId);
    res.json(rows.map(s => ({ ...s, current: s.id === current })));
});

app.post("/api/sessions/revoke", auth, (req, res) => {
    const sessionId = cleanString(req.body.session_id, 64);
    if (!sessionId) return res.status(400).json({ error: "missing_session" });
    if (!revokeSession(sessionId, req.userId)) return res.status(404).json({ error: "not_found" });
    res.json({ ok: true });
});

app.post("/api/sessions/revoke-others", auth, (req, res) => {
    const current = tokenJti(req.token);
    const rows = db.prepare("SELECT id, expires_at FROM sessions WHERE user_id = ? AND id != ?").all(req.userId, current);
    db.transaction(() => {
        for (const row of rows) {
            db.prepare("INSERT OR REPLACE INTO revoked_tokens (jti, expires_at) VALUES (?, ?)").run(row.id, row.expires_at);
            db.prepare("DELETE FROM sessions WHERE id = ?").run(row.id);
        }
    })();
    for (const row of rows) kickSessionSockets(req.userId, row.id);
    res.json({ ok: true, revoked: rows.length });
});

app.get("/api/me", auth, (req, res) => {
    const user = getUserById(req.userId);
    if (!user) return res.status(404).json({ error: "not_found" });
    if (user.is_banned) return res.status(403).json({ error: "user_banned" });
    res.json(user);
});

app.post("/api/profile", auth, (req, res) => {
    const username = cleanString(req.body.username, 32);
    const displayName = cleanString(req.body.display_name, 50);
    const bio = cleanString(req.body.bio, 200);
    const nameStyle = /^[a-z0-9_-]{0,24}$/i.test(String(req.body.name_style || "")) ? String(req.body.name_style || "") : "";
    if (!username) return res.status(400).json({ error: "missing_username" });
    const clean = username.toLowerCase().replace(/[^a-z0-9_]/g, "");
    if (clean.length < 3) return res.status(400).json({ error: "username_too_short" });
    if (db.prepare("SELECT id FROM users WHERE username = ? AND id != ?").get(clean, req.userId)) return res.status(400).json({ error: "username_taken" });
    db.prepare("UPDATE users SET username = ?, display_name = ?, bio = ?, name_style = ? WHERE id = ?").run(clean, displayName || clean, bio, nameStyle, req.userId);
    res.json({ user: getUserById(req.userId) });
});

app.post("/api/profile/avatar", auth, upload.single("avatar"), (req, res) => {
    if (!req.file) return res.status(400).json({ error: "no_file" });
    if (!checkMagicBytes(req.file.path, ['image'])) {
        try { fs.unlinkSync(req.file.path); } catch (e) {}
        return res.status(400).json({ error: "invalid_image" });
    }
    const user = getUserById(req.userId);
    if (user.avatar_url) { const old = path.join(UPLOADS_DIR, path.basename(user.avatar_url)); if (fs.existsSync(old)) try { fs.unlinkSync(old); } catch(e) {} }
    const avatarUrl = `/uploads/${req.file.filename}`;
    db.prepare("UPDATE users SET avatar_url = ? WHERE id = ?").run(avatarUrl, req.userId);
    res.json({ avatar_url: avatarUrl });
});

app.delete("/api/account", auth, rateLimitMiddleware("account_delete", 3, 3600000), (req, res) => {
    const userId = req.userId;
    db.transaction(() => {
        db.prepare("DELETE FROM messages WHERE sender_id = ?").run(userId);
        db.prepare("DELETE FROM chat_members WHERE user_id = ?").run(userId);
        db.prepare("DELETE FROM user_sticker_packs WHERE user_id = ?").run(userId);
        db.prepare("DELETE FROM sticker_packs WHERE creator_id = ?").run(userId);
        db.prepare("DELETE FROM push_tokens WHERE user_id = ?").run(userId);
        db.prepare("DELETE FROM users WHERE id = ?").run(userId);
    })();
    revokeToken(req.token);
    clients.get(userId)?.forEach(ws => { try { ws.close(1008, "account_deleted"); } catch (e) {} });
    broadcastAll({ type: "user_deleted", user_id: userId });
    res.json({ ok: true });
});

app.get("/api/users/:username", auth, (req, res) => {
    const user = getUserByUsername(req.params.username);
    if (!user) return res.status(404).json({ error: "not_found" });
    res.json({ id: user.id, username: user.username, display_name: user.display_name, last_seen: user.last_seen, badge: user.badge, avatar_url: user.avatar_url, bio: user.bio, name_style: user.name_style || "" });
});

// ============================================
// ПОИСК
// ============================================
app.get("/api/search", auth, (req, res) => {
    const q = cleanString(req.query.q, 50).toLowerCase();
    const type = req.query.type;
    if (!q) return res.json([]);

    if (type === 'users') return res.json(db.prepare("SELECT id, username, display_name, avatar_url, bio, name_style FROM users WHERE username LIKE ? LIMIT 20").all(`%${q}%`));
    if (type === 'chats') return res.json(db.prepare(`
        SELECT DISTINCT c.id, c.name, c.type, c.avatar_url, c.bio, c.username
        FROM chats c JOIN chat_members cm ON cm.chat_id = c.id
        WHERE cm.user_id = ? AND (
            c.name LIKE ? OR c.username LIKE ? OR (
                c.type = 'direct' AND EXISTS (
                    SELECT 1 FROM chat_members cm2 JOIN users u ON u.id = cm2.user_id
                    WHERE cm2.chat_id = c.id AND cm2.user_id != ? AND (u.username LIKE ? OR u.display_name LIKE ?)
                )
            )
        )
        LIMIT 30
    `).all(req.userId, `%${q}%`, `%${q}%`, req.userId, `%${q}%`, `%${q}%`));
    if (type === 'groups' || type === 'channels') {
        const ctype = type === 'groups' ? 'group' : 'channel';
        return res.json(db.prepare("SELECT id, name, username, avatar_url, bio, is_public FROM chats WHERE type = ? AND (username LIKE ? OR name LIKE ?) AND is_public = 1 LIMIT 20").all(ctype, `%${q}%`, `%${q}%`));
    }
    res.json([]);
});

// ============================================
// ЧАТЫ
// ============================================
function ensureSavedChat(userId) {
    const existing = db.prepare(`
        SELECT c.id FROM chats c JOIN chat_members m ON m.chat_id = c.id
        WHERE c.type = 'saved' AND m.user_id = ? LIMIT 1
    `).get(userId);
    if (existing) return existing.id;
    const chatId = uuid(); const now = Date.now();
    db.transaction(() => {
        db.prepare("INSERT INTO chats (id, name, type, created_by, created_at, chat_key) VALUES (?, 'Избранное', 'saved', ?, ?, ?)").run(chatId, userId, now, generateChatKey());
        db.prepare("INSERT INTO chat_members (chat_id, user_id, joined_at, role, is_pinned) VALUES (?, ?, ?, 'admin', 1)").run(chatId, userId, now);
    })();
    return chatId;
}

app.get("/api/chats/invite-info", (req, res) => {    const code = req.query.code;
    if (!code) return res.status(400).json({ error: "no_code" });
    const chat = db.prepare("SELECT name, username, bio, avatar_url FROM chats WHERE invite_code = ?").get(code);
    if (!chat) return res.status(404).json({ error: "not_found" });
    res.json(chat);
});

app.get("/api/chats", auth, (req, res) => {
    ensureSavedChat(req.userId);
    const chats = db.prepare(`
        SELECT c.id, c.name, c.type, c.avatar_url, c.bio, c.created_at, m.last_read_at, m.is_pinned, m.is_blocked, m.role, m.is_muted,
            (SELECT COUNT(*) FROM messages msg WHERE msg.chat_id = c.id AND msg.created_at > m.last_read_at AND msg.sender_id != ?) as unread
        FROM chats c JOIN chat_members m ON m.chat_id = c.id WHERE m.user_id = ?
        ORDER BY m.is_pinned DESC, c.created_at DESC
    `).all(req.userId, req.userId);
    const enriched = chats.map(c => {
        if (c.type === 'direct') {
            const other = db.prepare(`SELECT u.id, u.username, u.display_name, u.last_seen, u.badge, u.avatar_url, u.name_style FROM chat_members cm JOIN users u ON u.id = cm.user_id WHERE cm.chat_id = ? AND cm.user_id != ? LIMIT 1`).get(c.id, req.userId);
            return { ...c, other_user: other || null };
        }
        return c;
    });
    res.json(enriched);
});

app.post("/api/chats/direct", auth, (req, res) => {
    const otherUserId = cleanString(req.body.other_user_id, 64);
    if (!otherUserId || otherUserId === req.userId) return res.status(400).json({ error: "invalid_user" });
    if (!db.prepare("SELECT id FROM users WHERE id = ?").get(otherUserId)) return res.status(404).json({ error: "user_not_found" });

    const existing = db.prepare(`SELECT c.id FROM chats c JOIN chat_members m1 ON m1.chat_id = c.id AND m1.user_id = ? JOIN chat_members m2 ON m2.chat_id = c.id AND m2.user_id = ? WHERE c.type = 'direct' LIMIT 1`).get(req.userId, otherUserId);
    if (existing) return res.json({ chat_id: existing.id });
    const chatId = uuid(); const now = Date.now();
    db.transaction(() => {
        db.prepare("INSERT INTO chats (id, type, created_by, created_at, chat_key) VALUES (?, 'direct', ?, ?, ?)").run(chatId, req.userId, now, generateChatKey());
        db.prepare("INSERT INTO chat_members (chat_id, user_id, joined_at, role) VALUES (?, ?, ?, 'member')").run(chatId, req.userId, now);
        db.prepare("INSERT INTO chat_members (chat_id, user_id, joined_at, role) VALUES (?, ?, ?, 'member')").run(chatId, otherUserId, now);
    })();
    res.json({ chat_id: chatId });
});

app.post("/api/chats/create", rateLimitMiddleware("chat_create", 20, 3600000), auth, (req, res) => {
    const { name, type, username, bio } = req.body;
    if (!name) return res.status(400).json({ error: "missing_fields" });
    if (!['group', 'channel'].includes(type)) return res.status(400).json({ error: "invalid_type" });
    const chatId = uuid();
    let cleanUsername = "";
    if (username) {
        cleanUsername = cleanString(username, 32).toLowerCase().replace(/[^a-z0-9_]/g, "");
        if (cleanUsername.length < 3) return res.status(400).json({ error: "username_too_short" });
        if (db.prepare("SELECT id FROM chats WHERE username = ?").get(cleanUsername)) return res.status(400).json({ error: "username_taken" });
    }
    const isPublic = cleanUsername ? 1 : 0;
    const inviteCode = generateInviteCode();
    db.transaction(() => {
        db.prepare("INSERT INTO chats (id, name, type, bio, username, invite_code, is_public, created_by, created_at, chat_key) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)").run(chatId, cleanString(name, 100), type, cleanString(bio, 130), cleanUsername, inviteCode, isPublic, req.userId, Date.now(), generateChatKey());
        db.prepare("INSERT INTO chat_members (chat_id, user_id, joined_at, role) VALUES (?, ?, ?, 'admin')").run(chatId, req.userId, Date.now());
    })();
    res.json({ chat_id: chatId, invite_code: inviteCode });
});

app.post("/api/chats/join", rateLimitMiddleware("chat_join", 30, 3600000), auth, (req, res) => {
    const inviteCode = cleanString(req.body.invite_code, 32).toLowerCase();
    const username = cleanString(req.body.username, 32).toLowerCase().replace(/[^a-z0-9_]/g, "");
    let chat;
    if (inviteCode) chat = db.prepare("SELECT id, is_public FROM chats WHERE invite_code = ?").get(inviteCode);
    else if (username) chat = db.prepare("SELECT id, is_public FROM chats WHERE username = ? AND is_public = 1").get(username);
    if (!chat) return res.status(404).json({ error: "not_found" });
    db.prepare("INSERT OR IGNORE INTO chat_members (chat_id, user_id, joined_at) VALUES (?, ?, ?)").run(chat.id, req.userId, Date.now());
    broadcast(chat.id, { type: "member_updated", chat_id: chat.id, user_id: req.userId });
    res.json({ chat_id: chat.id });
});

app.post("/api/chats/:id/invite/regenerate", auth, (req, res) => {
    const chatId = req.params.id;
    if (!db.prepare("SELECT 1 FROM chat_members WHERE chat_id = ? AND user_id = ? AND role = 'admin'").get(chatId, req.userId)) return res.status(403).json({ error: "not_admin" });
    const inviteCode = generateInviteCode();
    db.prepare("UPDATE chats SET invite_code = ? WHERE id = ?").run(inviteCode, chatId);
    res.json({ invite_code: inviteCode });
});

app.get("/api/ice", auth, (req, res) => {
    const servers = [];
    if (Array.isArray(CONFIG.ice_servers)) servers.push(...CONFIG.ice_servers);
    const turn = CONFIG.turn;
    if (turn && Array.isArray(turn.urls) && turn.secret) {
        const username = String(Math.floor(Date.now() / 1000) + Number(turn.ttl || 86400));
        const credential = crypto.createHmac("sha1", turn.secret).update(username).digest("base64");
        servers.push({ urls: turn.urls, username, credential });
    }
    res.json({ ice_servers: servers.length ? servers : [{ urls: ["stun:stun.l.google.com:19302"] }] });
});

app.get("/api/chats/:id/members", auth, (req, res) => {
    if (!db.prepare("SELECT 1 FROM chat_members WHERE chat_id = ? AND user_id = ?").get(req.params.id, req.userId)) return res.status(403).json({ error: "not_member" });
    const members = db.prepare(`SELECT u.id, u.username, u.display_name, u.avatar_url, u.badge, u.name_style, cm.role, cm.is_muted FROM chat_members cm JOIN users u ON u.id = cm.user_id WHERE cm.chat_id = ?`).all(req.params.id);
    res.json(members);
});

app.get("/api/chats/:id/info", auth, (req, res) => {
    const chat = db.prepare("SELECT * FROM chats WHERE id = ?").get(req.params.id);
    if (!chat) return res.status(404).json({ error: "not_found" });
    const member = db.prepare("SELECT role, is_muted, is_pinned, is_blocked FROM chat_members WHERE chat_id = ? AND user_id = ?").get(chat.id, req.userId);
    if (!member) return res.status(403).json({ error: "not_member" });
    const members = db.prepare(`SELECT u.id, u.username, u.display_name, u.avatar_url, u.badge, u.name_style, cm.role, cm.is_muted FROM chat_members cm JOIN users u ON u.id = cm.user_id WHERE cm.chat_id = ?`).all(chat.id);
    res.json({ ...chat, my_role: member.role, is_muted: member.is_muted, is_pinned: member.is_pinned, is_blocked: member.is_blocked, is_owner: chat.created_by === req.userId, members });
});

app.post("/api/chats/:id/avatar", auth, upload.single("avatar"), (req, res) => {
    const chatId = req.params.id;
    if (!db.prepare("SELECT 1 FROM chat_members WHERE chat_id = ? AND user_id = ? AND role = 'admin'").get(chatId, req.userId)) {
        if (req.file) try { fs.unlinkSync(req.file.path); } catch (e) {}
        return res.status(403).json({ error: "not_admin" });
    }
    if (!req.file) return res.status(400).json({ error: "no_file" });
    if (!checkMagicBytes(req.file.path, ['image'])) { try { fs.unlinkSync(req.file.path); } catch (e) {} return res.status(400).json({ error: "invalid_image" }); }
    const avatarUrl = "/uploads/" + req.file.filename;
    db.prepare("UPDATE chats SET avatar_url = ? WHERE id = ?").run(avatarUrl, chatId);
    broadcast(chatId, { type: "chat_updated", chat_id: chatId });
    res.json({ avatar_url: avatarUrl });
});

app.post("/api/chats/:id/update", auth, (req, res) => {
    const chatId = req.params.id;
    if (!db.prepare("SELECT 1 FROM chat_members WHERE chat_id = ? AND user_id = ? AND role = 'admin'").get(chatId, req.userId)) return res.status(403).json({ error: "not_admin" });
    const { name, bio, username } = req.body;
    const updates = []; const values = [];
    if (typeof name === 'string' && name.trim()) { updates.push("name = ?"); values.push(cleanString(name, 100)); }
    if (typeof bio === 'string') { updates.push("bio = ?"); values.push(cleanString(bio, 130)); }
    if (typeof username === 'string') {
        if (!username.trim()) {
            // Пустой username делает чат приватным (по приглашению).
            updates.push("username = ?", "is_public = 0");
            values.push("");
        } else {
            const cleanUsername = cleanString(username, 32).toLowerCase().replace(/[^a-z0-9_]/g, "");
            if (cleanUsername.length < 3) return res.status(400).json({ error: "username_too_short" });
            if (db.prepare("SELECT id FROM chats WHERE username = ? AND id != ?").get(cleanUsername, chatId)) return res.status(400).json({ error: "username_taken" });
            updates.push("username = ?", "is_public = 1");
            values.push(cleanUsername);
        }
    }
    if (req.body.is_public === true || req.body.is_public === false) {
        updates.push("is_public = ?");
        values.push(req.body.is_public ? 1 : 0);
    }
    if (updates.length === 0) return res.json({ ok: true });
    values.push(chatId);
    db.prepare(`UPDATE chats SET ${updates.join(", ")} WHERE id = ?`).run(...values);
    broadcast(chatId, { type: "chat_updated", chat_id: chatId });
    res.json({ ok: true });
});

app.post("/api/chats/:id/member/manage", auth, (req, res) => {
    const chatId = req.params.id;
    const chat = db.prepare("SELECT created_by FROM chats WHERE id = ?").get(chatId);
    if (!chat) return res.status(404).json({ error: "not_found" });
    const me = db.prepare("SELECT role FROM chat_members WHERE chat_id = ? AND user_id = ?").get(chatId, req.userId);
    if (!me || me.role !== 'admin') return res.status(403).json({ error: "not_admin" });

    const { user_id, action, mute, promote } = req.body;
    if (!user_id) return res.status(400).json({ error: "missing_user_id" });
    if (user_id === req.userId) return res.status(400).json({ error: "cannot_manage_self" });
    if (user_id === chat.created_by) return res.status(400).json({ error: "cannot_manage_owner" });

    const target = db.prepare("SELECT role FROM chat_members WHERE chat_id = ? AND user_id = ?").get(chatId, user_id);
    if (!target) return res.status(404).json({ error: "not_member" });

    const isOwner = chat.created_by === req.userId;
    // Роли меняет только владелец. Обычный админ не трогает других админов.
    if ((action === 'promote' || target.role === 'admin') && !isOwner) return res.status(403).json({ error: "only_owner" });

    if (action === 'kick') db.prepare("DELETE FROM chat_members WHERE chat_id = ? AND user_id = ?").run(chatId, user_id);
    else if (action === 'mute') db.prepare("UPDATE chat_members SET is_muted = ? WHERE chat_id = ? AND user_id = ?").run(mute ? 1 : 0, chatId, user_id);
    else if (action === 'promote') {
        if (promote === false && target.role === 'admin') {
            const adminCount = db.prepare("SELECT COUNT(*) as c FROM chat_members WHERE chat_id = ? AND role = 'admin'").get(chatId).c;
            if (adminCount <= 1) return res.status(400).json({ error: "last_admin" });
        }
        db.prepare("UPDATE chat_members SET role = ? WHERE chat_id = ? AND user_id = ?").run(promote ? 'admin' : 'member', chatId, user_id);
    } else return res.status(400).json({ error: "invalid_action" });
    broadcast(chatId, { type: "member_updated", chat_id: chatId, user_id });
    res.json({ ok: true });
});

// Выход из группы/канала. Владелец передаёт владение следующему админу
// (или участнику), а если он был один - чат удаляется.
app.post("/api/chats/:id/leave", auth, (req, res) => {
    const chatId = req.params.id;
    const chat = db.prepare("SELECT id, type, created_by FROM chats WHERE id = ?").get(chatId);
    if (!chat) return res.status(404).json({ error: "not_found" });
    const member = db.prepare("SELECT role FROM chat_members WHERE chat_id = ? AND user_id = ?").get(chatId, req.userId);
    if (!member) return res.status(403).json({ error: "not_member" });
    if (chat.type === 'saved') return res.status(400).json({ error: "cannot_leave" });

    if (chat.created_by === req.userId) {
        const next = db.prepare("SELECT user_id, role FROM chat_members WHERE chat_id = ? AND user_id != ? ORDER BY (role = 'admin') DESC, joined_at ASC LIMIT 1").get(chatId, req.userId);
        if (!next) {
            broadcast(chatId, { type: "chat_deleted", chat_id: chatId });
            db.transaction(() => {
                db.prepare("DELETE FROM chat_members WHERE chat_id = ?").run(chatId);
                db.prepare("DELETE FROM messages WHERE chat_id = ?").run(chatId);
                db.prepare("DELETE FROM chats WHERE id = ?").run(chatId);
            })();
            return res.json({ ok: true, deleted: true });
        }
        db.transaction(() => {
            db.prepare("UPDATE chats SET created_by = ? WHERE id = ?").run(next.user_id, chatId);
            if (next.role !== 'admin') db.prepare("UPDATE chat_members SET role = 'admin' WHERE chat_id = ? AND user_id = ?").run(chatId, next.user_id);
        })();
    }
    db.prepare("DELETE FROM chat_members WHERE chat_id = ? AND user_id = ?").run(chatId, req.userId);
    broadcast(chatId, { type: "member_updated", chat_id: chatId, user_id: req.userId });
    res.json({ ok: true });
});

app.post("/api/chats/:id/delete", auth, (req, res) => {
    const chatId = req.params.id;
    if (db.prepare("SELECT created_by FROM chats WHERE id = ?").get(chatId)?.created_by !== req.userId) return res.status(403).json({ error: "not_owner" });
    broadcast(chatId, { type: "chat_deleted", chat_id: chatId });
    db.transaction(() => {
        db.prepare("DELETE FROM chat_members WHERE chat_id = ?").run(chatId);
        db.prepare("DELETE FROM messages WHERE chat_id = ?").run(chatId);
        db.prepare("DELETE FROM chats WHERE id = ?").run(chatId);
    })();
    res.json({ ok: true });
});

app.post("/api/chats/read", auth, (req, res) => {
    const chatId = cleanString(req.body.chat_id, 64);
    if (!db.prepare("SELECT 1 FROM chat_members WHERE chat_id = ? AND user_id = ?").get(chatId, req.userId)) return res.status(403).json({ error: "not_member" });
    db.prepare("UPDATE chat_members SET last_read_at = ? WHERE chat_id = ? AND user_id = ?").run(Date.now(), chatId, req.userId);
    broadcast(chatId, { type: "read", chat_id: chatId, user_id: req.userId });
    res.json({ ok: true });
});

app.post("/api/chats/pin", auth, (req, res) => {
    const chatId = cleanString(req.body.chat_id, 64);
    if (!db.prepare("SELECT 1 FROM chat_members WHERE chat_id = ? AND user_id = ?").get(chatId, req.userId)) return res.status(403).json({ error: "not_member" });
    db.prepare("UPDATE chat_members SET is_pinned = ? WHERE chat_id = ? AND user_id = ?").run(req.body.pin ? 1 : 0, chatId, req.userId);
    res.json({ ok: true });
});

app.post("/api/chats/block", auth, (req, res) => {
    const chatId = cleanString(req.body.chat_id, 64);
    if (!db.prepare("SELECT 1 FROM chat_members WHERE chat_id = ? AND user_id = ?").get(chatId, req.userId)) return res.status(403).json({ error: "not_member" });
    db.prepare("UPDATE chat_members SET is_blocked = ? WHERE chat_id = ? AND user_id = ?").run(req.body.block ? 1 : 0, chatId, req.userId);
    res.json({ ok: true });
});

app.get("/api/chats/:chat_id/key", auth, (req, res) => {
    if (!db.prepare("SELECT 1 FROM chat_members WHERE chat_id = ? AND user_id = ?").get(req.params.chat_id, req.userId)) return res.status(403).json({ error: "not_member" });
    const chat = db.prepare("SELECT chat_key FROM chats WHERE id = ?").get(req.params.chat_id);
    if (!chat || !chat.chat_key) return res.status(404).json({ error: "no_key" });
    res.json({ chat_key: chat.chat_key });
});

// ============================================
// СООБЩЕНИЯ
// ============================================
app.get("/api/messages/:chat_id", auth, (req, res) => {
    if (!db.prepare("SELECT 1 FROM chat_members WHERE chat_id = ? AND user_id = ?").get(req.params.chat_id, req.userId)) return res.status(403).json({ error: "not_member" });
    const limit = Math.min(500, Math.max(1, Number(req.query.limit) || 100));
    const before = Number(req.query.before) || 0;
    const messages = db.prepare(`SELECT m.*, u.username as sender_username, u.name_style as sender_name_style FROM messages m JOIN users u ON m.sender_id = u.id WHERE m.chat_id = ? AND m.is_deleted = 0 AND (? = 0 OR m.created_at < ?) ORDER BY m.created_at DESC LIMIT ?`).all(req.params.chat_id, before, before, limit);
    messages.reverse();
    attachReactions(messages);
    const readers = db.prepare("SELECT user_id, last_read_at FROM chat_members WHERE chat_id = ?").all(req.params.chat_id);
    res.json({ messages, readers, has_more: messages.length === limit });
});

app.get("/api/messages/:chat_id/search", auth, (req, res) => {
    if (!db.prepare("SELECT 1 FROM chat_members WHERE chat_id = ? AND user_id = ?").get(req.params.chat_id, req.userId)) return res.status(403).json({ error: "not_member" });
    const msgId = cleanString(req.query.q, 64);
    const message = db.prepare("SELECT m.*, u.username as sender_username, u.name_style as sender_name_style FROM messages m JOIN users u ON m.sender_id = u.id WHERE m.chat_id = ? AND m.id = ? AND m.is_deleted = 0").get(req.params.chat_id, msgId);
    if (!message) return res.json([]);
    attachReactions([message]);
    res.json([message]);
});

app.post("/api/messages", rateLimitMiddleware("message_send", 60, 60000), auth, (req, res) => {
    const chatId = cleanString(req.body.chat_id, 64);
    const contentEncrypted = String(req.body.content_encrypted || "");
    const iv = String(req.body.iv || "");
    const replyTo = req.body.reply_to ? cleanString(req.body.reply_to, 64) : null;
    const fileId = req.body.file_id ? cleanString(req.body.file_id, 64) : null;
    const isSticker = req.body.is_sticker ? 1 : 0;
    const kind = ["text", "voice", "video_note"].includes(req.body.kind) ? req.body.kind : "text";
    const duration = Math.min(3600000, Math.max(0, Number(req.body.duration) || 0));

    if (contentEncrypted.length > 200000) return res.status(400).json({ error: "content_too_large" });
    if (iv.length > 64) return res.status(400).json({ error: "iv_too_large" });

    const member = db.prepare("SELECT role, is_muted FROM chat_members WHERE chat_id = ? AND user_id = ?").get(chatId, req.userId);
    if (!member) return res.status(403).json({ error: "not_member" });

    const chat = db.prepare("SELECT type FROM chats WHERE id = ?").get(chatId);
    if (!chat) return res.status(404).json({ error: "chat_not_found" });

    if (chat.type === 'channel' && member.role !== 'admin') return res.status(403).json({ error: "only_admins_can_post" });
    if (member.is_muted) return res.status(403).json({ error: "muted" });

    const id = uuid(); const now = Date.now();
    db.prepare(`INSERT INTO messages (id, chat_id, sender_id, content_encrypted, iv, reply_to, created_at, file_id, is_sticker, kind, duration) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`).run(id, chatId, req.userId, contentEncrypted, iv, replyTo, now, fileId, isSticker, kind, duration);
    db.prepare("UPDATE chat_members SET last_read_at = ? WHERE chat_id = ? AND user_id = ?").run(now, chatId, req.userId);
    const sender = getUserById(req.userId);
    const msg = { id, chat_id: chatId, sender_id: req.userId, sender_username: sender?.username || "", sender_name_style: sender?.name_style || "", content_encrypted: contentEncrypted, iv, reply_to: replyTo, created_at: now, file_id: fileId, is_sticker: isSticker, kind, duration, reactions: [] };
    res.json(msg);
    broadcast(chatId, { type: "message", message: msg });
    notifyMessage(chatId, msg, req.userId);
});

app.post("/api/messages/pin", auth, (req, res) => {
    const msgId = cleanString(req.body.msg_id, 64);
    const msg = db.prepare("SELECT chat_id FROM messages WHERE id = ?").get(msgId);
    if (!msg) return res.status(404).json({ error: "not_found" });
    const member = db.prepare("SELECT role FROM chat_members WHERE chat_id = ? AND user_id = ?").get(msg.chat_id, req.userId);
    if (!member) return res.status(403).json({ error: "not_member" });
    if (member.role !== 'admin') return res.status(403).json({ error: "no_rights" });
    db.prepare("UPDATE messages SET is_pinned = CASE WHEN is_pinned = 1 THEN 0 ELSE 1 END WHERE id = ?").run(msgId);
    broadcast(msg.chat_id, { type: "message_pinned", msg_id: msgId });
    res.json({ ok: true });
});

app.post("/api/messages/report", rateLimitMiddleware("report", 20, 3600000), auth, (req, res) => {
    const msgId = cleanString(req.body.msg_id, 64);
    const reason = cleanString(req.body.reason, 500);
    if (!msgId || !reason) return res.status(400).json({ error: "missing_fields" });
    db.prepare("INSERT INTO reports (id, reporter_id, target_type, target_id, reason, created_at) VALUES (?, ?, 'message', ?, ?, ?)").run(uuid(), req.userId, msgId, reason, Date.now());
    res.json({ ok: true });
});

app.post("/api/chats/report", rateLimitMiddleware("report", 20, 3600000), auth, (req, res) => {
    const chatId = cleanString(req.body.chat_id, 64);
    const reason = cleanString(req.body.reason, 500);
    if (!chatId || !reason) return res.status(400).json({ error: "missing_fields" });
    db.prepare("INSERT INTO reports (id, reporter_id, target_type, target_id, reason, created_at) VALUES (?, ?, 'chat', ?, ?, ?)").run(uuid(), req.userId, chatId, reason, Date.now());
    res.json({ ok: true });
});

app.post("/api/messages/delete", auth, (req, res) => {
    const msgId = cleanString(req.body.msg_id, 64);
    const msg = db.prepare("SELECT sender_id, chat_id FROM messages WHERE id = ?").get(msgId);
    if (!msg) return res.status(404).json({ error: "not_found" });
    const member = db.prepare("SELECT role FROM chat_members WHERE chat_id = ? AND user_id = ?").get(msg.chat_id, req.userId);
    if (msg.sender_id !== req.userId && (!member || member.role !== 'admin')) return res.status(403).json({ error: "no_rights" });
    db.prepare("UPDATE messages SET is_deleted = 1 WHERE id = ?").run(msgId);
    broadcast(msg.chat_id, { type: "message_deleted", msg_id: msgId });
    res.json({ ok: true });
});

app.post("/api/messages/react", auth, (req, res) => {
    const msgId = cleanString(req.body.msg_id, 64);
    const emoji = cleanString(req.body.emoji, 16);
    const msg = db.prepare("SELECT chat_id, is_deleted FROM messages WHERE id = ?").get(msgId);
    if (!msg || msg.is_deleted) return res.status(404).json({ error: "not_found" });
    if (!db.prepare("SELECT 1 FROM chat_members WHERE chat_id = ? AND user_id = ?").get(msg.chat_id, req.userId)) return res.status(403).json({ error: "not_member" });
    if (!emoji) db.prepare("DELETE FROM message_reactions WHERE message_id = ? AND user_id = ?").run(msgId, req.userId);
    else db.prepare("INSERT INTO message_reactions (message_id, user_id, emoji, created_at) VALUES (?, ?, ?, ?) ON CONFLICT(message_id, user_id) DO UPDATE SET emoji = excluded.emoji, created_at = excluded.created_at").run(msgId, req.userId, emoji, Date.now());
    const reactions = messageReactions(msgId);
    broadcast(msg.chat_id, { type: "message_reaction", chat_id: msg.chat_id, msg_id: msgId, reactions });
    res.json({ reactions });
});

app.post("/api/messages/edit", auth, (req, res) => {
    const msgId = cleanString(req.body.msg_id, 64);
    const msg = db.prepare("SELECT sender_id, chat_id, is_deleted FROM messages WHERE id = ?").get(msgId);
    if (!msg || msg.is_deleted) return res.status(404).json({ error: "not_found" });
    if (msg.sender_id !== req.userId) return res.status(403).json({ error: "not_author" });
    const contentEncrypted = String(req.body.content_encrypted || "");
    const iv = String(req.body.iv || "");
    if (contentEncrypted.length > 200000) return res.status(400).json({ error: "content_too_large" });
    db.prepare("UPDATE messages SET content_encrypted = ?, iv = ? WHERE id = ?").run(contentEncrypted, iv, msgId);
    broadcast(msg.chat_id, { type: "message_edited", msg_id: msgId, content_encrypted: contentEncrypted, iv });
    res.json({ ok: true });
});

// ============================================
// ФАЙЛЫ
// ============================================
app.post("/api/upload/check", rateLimitMiddleware("upload_check", 60, 60000), auth, (req, res) => {
    const hash = cleanString(req.body.hash, 128);
    const file = db.prepare("SELECT id, owner_id FROM files WHERE hash = ?").get(hash);
    const mine = !!file && (file.owner_id === req.userId || !!db.prepare("SELECT 1 FROM messages m JOIN chat_members cm ON cm.chat_id = m.chat_id WHERE m.file_id = ? AND cm.user_id = ? LIMIT 1").get(file.id, req.userId));
    res.json({ exists: mine, file_id: mine ? file.id : null });
});

app.post("/api/upload", rateLimitMiddleware("upload", 30, 60000), auth, upload.single("file"), (req, res) => {
    if (!req.file) return res.status(400).json({ error: "no_file" });
    const { chat_id, hash } = req.body;

    if (!db.prepare("SELECT 1 FROM chat_members WHERE chat_id = ? AND user_id = ?").get(chat_id, req.userId)) {
        try { fs.unlinkSync(req.file.path); } catch(e) {}
        return res.status(403).json({ error: "not_member" });
    }

    if (startsWithActiveContent(req.file.path)) {
        try { fs.unlinkSync(req.file.path); } catch(e) {}
        return res.status(400).json({ error: "invalid_file_content" });
    }

    const existing = db.prepare("SELECT id FROM files WHERE hash = ?").get(hash);
    if (existing) { try { fs.unlinkSync(req.file.path); } catch(e) {} return res.json({ file_id: existing.id }); }

    const fileId = uuid();
    try {
        db.prepare("INSERT INTO files (id, hash, file_path, file_name, mime_type, size, created_at, owner_id) VALUES (?, ?, ?, ?, ?, ?, ?, ?)").run(fileId, hash, req.file.path, req.file.originalname, req.file.mimetype, req.file.size, Date.now(), req.userId);
        res.json({ file_id: fileId });
    } catch (e) {
        try { fs.unlinkSync(req.file.path); } catch(e2) {}
        const existing2 = db.prepare("SELECT id FROM files WHERE hash = ?").get(hash);
        if (existing2) return res.json({ file_id: existing2.id });
        res.status(500).json({ error: "upload_failed" });
    }
});

app.get("/api/files/:file_id", rateLimitMiddleware("file_get", 120, 60000), (req, res) => {
    let token = req.query.token;
    if (!token && req.headers.authorization) token = req.headers.authorization.replace("Bearer ", "");
    if (!token) return res.status(401).json({ error: "no_token" });
    let userId;
    try { userId = jwt.verify(token, JWT_SECRET, JWT_OPTS).userId; } catch (e) { return res.status(401).json({ error: "invalid_token" }); }

    if (isTokenRevoked(token)) return res.status(401).json({ error: "token_revoked" });
    const userRow = db.prepare("SELECT is_banned FROM users WHERE id = ?").get(userId);
    if (!userRow) return res.status(401).json({ error: "user_deleted" });
    if (userRow.is_banned) return res.status(403).json({ error: "user_banned" });
    const file = db.prepare("SELECT * FROM files WHERE id = ?").get(req.params.file_id);
    if (!file) return res.status(404).json({ error: "not_found" });

    const hasMessageAccess = db.prepare(`SELECT 1 FROM messages m JOIN chat_members cm ON cm.chat_id = m.chat_id WHERE m.file_id = ? AND cm.user_id = ? AND m.is_deleted = 0 LIMIT 1`).get(file.id, userId);
    const hasStickerAccess = db.prepare(`SELECT 1 FROM stickers s JOIN user_sticker_packs usp ON usp.pack_id = s.pack_id WHERE s.file_id = ? AND usp.user_id = ? LIMIT 1`).get(file.id, userId);
    const hasPackAccess = db.prepare(`SELECT 1 FROM stickers s JOIN sticker_packs sp ON sp.id = s.pack_id WHERE s.file_id = ? AND sp.creator_id = ? LIMIT 1`).get(file.id, userId);

    if (!hasMessageAccess && !hasStickerAccess && !hasPackAccess) return res.status(403).json({ error: "no_access" });

    const ext = path.extname(file.file_name).toLowerCase();
    const safeMediaExt = [".png", ".jpg", ".jpeg", ".gif", ".webp", ".mp4", ".webm", ".mp3", ".ogg", ".wav", ".m4a"];
    const isSafeMedia = safeMediaExt.includes(ext);

    res.setHeader("X-Content-Type-Options", "nosniff");
    res.setHeader("Referrer-Policy", "no-referrer");
    res.setHeader("Content-Type", file.mime_type || "application/octet-stream");
    if (req.query.download || !isSafeMedia) res.setHeader("Content-Disposition", `attachment; filename="${encodeURIComponent(file.file_name)}"`);
    res.sendFile(file.file_path);
});

// ============================================
// PUSH-УВЕДОМЛЕНИЯ
// ============================================
const VAPID_SUBJECT = CONFIG.vapid_subject || "mailto:admin@localhost";
let vapidReady = false;
try {
    if (CONFIG.vapid_public_key && CONFIG.vapid_private_key) {
        webPush.setVapidDetails(VAPID_SUBJECT, CONFIG.vapid_public_key, CONFIG.vapid_private_key);
        vapidReady = true;
        logSuccess("VAPID настроен.");
    } else logWarn("VAPID не настроен — web push недоступен.");
} catch (e) { logWarn("VAPID ошибка: " + e.message); }

app.get("/api/push/vapid-key", auth, (req, res) => res.json({ public_key: vapidReady ? CONFIG.vapid_public_key : null }));
app.post("/api/push/subscribe", rateLimitMiddleware("push_subscribe", 20, 3600000), auth, (req, res) => {
    const subscription = req.body.subscription;
    if (!subscription || !subscription.endpoint || !subscription.keys?.p256dh || !subscription.keys?.auth) return res.status(400).json({ error: "invalid_subscription" });
    db.prepare("INSERT OR REPLACE INTO push_tokens (user_id, token, platform) VALUES (?, ?, 'web')").run(req.userId, JSON.stringify(subscription));
    res.json({ ok: true });
});
app.post("/api/push/unsubscribe", auth, (req, res) => {
    const endpoint = cleanString(req.body.endpoint, 1000);
    if (endpoint) {
        // push_tokens.token stores the whole subscription JSON, not the bare endpoint.
        const rows = db.prepare("SELECT rowid AS rid, token FROM push_tokens WHERE user_id = ? AND platform = 'web'").all(req.userId);
        for (const row of rows) {
            try {
                if (JSON.parse(row.token)?.endpoint === endpoint) {
                    db.prepare("DELETE FROM push_tokens WHERE rowid = ?").run(row.rid);
                }
            } catch (e) { /* ignore malformed rows */ }
        }
    } else {
        db.prepare("DELETE FROM push_tokens WHERE user_id = ? AND platform = 'web'").run(req.userId);
    }
    res.json({ ok: true });
});

function sendPush(userId, payload) {
    if (!vapidReady) return;
    const rows = db.prepare("SELECT token FROM push_tokens WHERE user_id = ? AND platform = 'web'").all(userId);
    const body = JSON.stringify(payload);
    for (const row of rows) {
        try {
            const sub = JSON.parse(row.token);
            webPush.sendNotification(sub, body).catch((err) => {
                if (err.statusCode === 404 || err.statusCode === 410) db.prepare("DELETE FROM push_tokens WHERE token = ?").run(row.token);
            });
        } catch (e) {}
    }
}
function notifyMessage(chatId, msg, senderId) {
    const chat = db.prepare("SELECT name, type FROM chats WHERE id = ?").get(chatId);
    const sender = getUserById(senderId);
    const title = chat?.type === 'direct' ? (sender?.display_name || sender?.username || "Flash") : (chat?.name || "Flash");
    const body = msg.kind === "voice" ? "Голосовое сообщение" : msg.kind === "video_note" ? "Видеосообщение" : msg.file_id ? "Файл" : msg.is_sticker ? "Стикер" : "Новое сообщение";
    const members = db.prepare("SELECT user_id FROM chat_members WHERE chat_id = ?").all(chatId);
    for (const m of members) if (m.user_id !== senderId && !clients.get(m.user_id)?.size) sendPush(m.user_id, { title, body, chat_id: chatId, url: "/web.html?chat=" + chatId });
}

// ============================================
// СТИКЕРЫ
// ============================================
app.get("/api/stickers/packs", auth, (req, res) => {
    const packs = db.prepare(`
        SELECT sp.id, sp.name, sp.creator_id, sp.created_at,
            (SELECT COUNT(*) FROM stickers WHERE pack_id = sp.id) as sticker_count
        FROM sticker_packs sp
        WHERE sp.creator_id = ? OR sp.id IN (SELECT pack_id FROM user_sticker_packs WHERE user_id = ?)
        ORDER BY sp.created_at DESC
    `).all(req.userId, req.userId);
    for (const p of packs) {
        p.is_mine = p.creator_id === req.userId;
        p.is_subscribed = p.is_mine || !!db.prepare("SELECT 1 FROM user_sticker_packs WHERE user_id = ? AND pack_id = ?").get(req.userId, p.id);
        p.stickers = db.prepare("SELECT id, file_id FROM stickers WHERE pack_id = ? ORDER BY created_at").all(p.id);
    }
    res.json(packs);
});

app.get("/api/stickers/by-file/:file_id", auth, (req, res) => {
    const sticker = db.prepare("SELECT pack_id FROM stickers WHERE file_id = ?").get(req.params.file_id);
    if (!sticker) return res.status(404).json({ error: "not_found" });
    const pack = db.prepare("SELECT id, name, creator_id, created_at FROM sticker_packs WHERE id = ?").get(sticker.pack_id);
    if (!pack) return res.status(404).json({ error: "not_found" });
    pack.is_mine = pack.creator_id === req.userId;
    pack.is_subscribed = pack.is_mine || !!db.prepare("SELECT 1 FROM user_sticker_packs WHERE user_id = ? AND pack_id = ?").get(req.userId, pack.id);
    pack.stickers = db.prepare("SELECT id, file_id FROM stickers WHERE pack_id = ? ORDER BY created_at").all(pack.id);
    pack.sticker_count = pack.stickers.length;
    res.json(pack);
});

app.post("/api/stickers/packs/create", auth, (req, res) => {
    const name = cleanString(req.body.name, 50);
    if (!name) return res.status(400).json({ error: "missing_name" });
    const id = uuid();
    db.prepare("INSERT INTO sticker_packs (id, name, creator_id, created_at) VALUES (?, ?, ?, ?)").run(id, name, req.userId, Date.now());
    res.json({ id });
});

app.post("/api/stickers/packs/subscribe", auth, (req, res) => {
    const packId = cleanString(req.body.pack_id, 64);
    if (!db.prepare("SELECT 1 FROM sticker_packs WHERE id = ?").get(packId)) return res.status(404).json({ error: "not_found" });
    db.prepare("INSERT OR IGNORE INTO user_sticker_packs (user_id, pack_id) VALUES (?, ?)").run(req.userId, packId);
    res.json({ ok: true });
});

app.post("/api/stickers/packs/delete", auth, (req, res) => {
    const packId = cleanString(req.body.pack_id, 64);
    const pack = db.prepare("SELECT creator_id FROM sticker_packs WHERE id = ?").get(packId);
    if (!pack) return res.status(404).json({ error: "not_found" });
    if (pack.creator_id !== req.userId) return res.status(403).json({ error: "not_creator" });
    db.transaction(() => {
        db.prepare("DELETE FROM stickers WHERE pack_id = ?").run(packId);
        db.prepare("DELETE FROM user_sticker_packs WHERE pack_id = ?").run(packId);
        db.prepare("DELETE FROM sticker_packs WHERE id = ?").run(packId);
    })();
    res.json({ ok: true });
});

app.post("/api/stickers/add", auth, upload.single("sticker"), (req, res) => {
    if (!req.file) return res.status(400).json({ error: "no_file" });
    const packId = cleanString(req.body.pack_id, 64);
    const pack = db.prepare("SELECT creator_id FROM sticker_packs WHERE id = ?").get(packId);
    if (!pack) { try { fs.unlinkSync(req.file.path); } catch(e) {} return res.status(404).json({ error: "pack_not_found" }); }
    if (pack.creator_id !== req.userId) { try { fs.unlinkSync(req.file.path); } catch(e) {} return res.status(403).json({ error: "not_creator" }); }
    if (!checkMagicBytes(req.file.path, ['image'])) { try { fs.unlinkSync(req.file.path); } catch(e) {} return res.status(400).json({ error: "invalid_image" }); }

    const hash = cleanString(req.body.hash, 128);
    let fileId;
    const existing = db.prepare("SELECT id FROM files WHERE hash = ?").get(hash);
    if (existing) { try { fs.unlinkSync(req.file.path); } catch(e) {} fileId = existing.id; }
    else {
        fileId = uuid();
        db.prepare("INSERT INTO files (id, hash, file_path, file_name, mime_type, size, created_at, owner_id) VALUES (?, ?, ?, ?, ?, ?, ?, ?)").run(fileId, hash, req.file.path, req.file.originalname, req.file.mimetype, req.file.size, Date.now(), req.userId);
    }
    const stickerId = uuid();
    db.prepare("INSERT INTO stickers (id, pack_id, file_id, created_at) VALUES (?, ?, ?, ?)").run(stickerId, packId, fileId, Date.now());
    res.json({ id: stickerId, file_id: fileId });
});

app.post("/api/stickers/delete", auth, (req, res) => {
    const stickerId = cleanString(req.body.sticker_id, 64);
    const packId = cleanString(req.body.pack_id, 64);
    if (!stickerId) return res.status(400).json({ error: "missing_fields" });
    const sticker = db.prepare("SELECT s.id, s.pack_id, s.file_id, sp.creator_id FROM stickers s JOIN sticker_packs sp ON sp.id = s.pack_id WHERE s.id = ?").get(stickerId);
    if (!sticker) return res.status(404).json({ error: "not_found" });
    if (packId && sticker.pack_id !== packId) return res.status(400).json({ error: "not_pack" });
    if (sticker.creator_id !== req.userId) return res.status(403).json({ error: "not_creator" });
    db.prepare("DELETE FROM stickers WHERE id = ?").run(stickerId);
    res.json({ ok: true });
});

// ============================================
// АДМИНКА
// ============================================
app.get("/api/admin/check", auth, (req, res) => {
    const user = db.prepare("SELECT is_admin FROM users WHERE id = ?").get(req.userId);
    res.json({ is_admin: user?.is_admin === 1 });
});

app.get("/api/admin/stats", auth, adminAuth, (req, res) => {
    const users = db.prepare("SELECT COUNT(*) as c FROM users").get().c;
    const chats = db.prepare("SELECT COUNT(*) as c FROM chats").get().c;
    const messages = db.prepare("SELECT COUNT(*) as c FROM messages WHERE is_deleted = 0").get().c;
    const online = clients.size;
    res.json({ users, chats, messages, online });
});

app.get("/api/admin/users", auth, adminAuth, (req, res) => {
    const users = db.prepare("SELECT id, username, display_name, created_at, is_banned, is_admin, badge FROM users ORDER BY created_at DESC").all();
    res.json(users);
});

app.get("/api/admin/tech", auth, adminAuth, (req, res) => {
    const mem = process.memoryUsage();
    res.json({ uptime: process.uptime(), memory_rss: `${Math.round(mem.rss / 1024 / 1024)} MB`, node_version: process.version, platform: process.platform });
});

app.get("/api/admin/logs", auth, adminAuth, (req, res) => {
    res.json(db.prepare("SELECT * FROM admin_logs ORDER BY created_at DESC LIMIT 200").all());
});

app.post("/api/admin/ban", auth, adminAuth, (req, res) => {
    const { user_id, ban } = req.body;
    if (user_id === req.userId) return res.status(400).json({ error: "cannot_ban_self" });
    db.prepare("UPDATE users SET is_banned = ? WHERE id = ?").run(ban ? 1 : 0, user_id);
    if (ban) clients.get(user_id)?.forEach(ws => { try { ws.close(1008, "banned"); } catch(e) {} });
    adminLog(req, ban ? "ban" : "unban", user_id);
    res.json({ ok: true });
});

app.post("/api/admin/promote", auth, adminAuth, (req, res) => {
    const { user_id, promote } = req.body;
    if (user_id === req.userId && !promote) return res.status(400).json({ error: "cannot_demote_self" });
    if (!promote) {
        const count = db.prepare("SELECT COUNT(*) as c FROM users WHERE is_admin = 1").get().c;
        const target = db.prepare("SELECT is_admin FROM users WHERE id = ?").get(user_id);
        if (target?.is_admin && count <= 1) return res.status(400).json({ error: "last_admin" });
    }
    db.prepare("UPDATE users SET is_admin = ? WHERE id = ?").run(promote ? 1 : 0, user_id);
    adminLog(req, promote ? "promote" : "demote", user_id);
    res.json({ ok: true });
});

app.post("/api/admin/badge", auth, adminAuth, (req, res) => {
    const { user_id, badge } = req.body;
    db.prepare("UPDATE users SET badge = ? WHERE id = ?").run(cleanString(badge, 32), user_id);
    adminLog(req, "badge", user_id, { badge: cleanString(badge, 32) });
    res.json({ ok: true });
});

app.post("/api/admin/delete", auth, adminAuth, (req, res) => {
    const { user_id } = req.body;
    if (user_id === req.userId) return res.status(400).json({ error: "cannot_delete_self" });
    db.transaction(() => {
        db.prepare("DELETE FROM messages WHERE sender_id = ?").run(user_id);
        db.prepare("DELETE FROM chat_members WHERE user_id = ?").run(user_id);
        db.prepare("DELETE FROM push_tokens WHERE user_id = ?").run(user_id);
        db.prepare("DELETE FROM users WHERE id = ?").run(user_id);
    })();
    adminLog(req, "delete_user", user_id);
    res.json({ ok: true });
});

app.post("/api/admin/broadcast", auth, adminAuth, (req, res) => {
    const text = cleanString(req.body.text, 500);
    if (!text) return res.status(400).json({ error: "empty" });
    broadcastAll({ type: "broadcast", text });
    res.json({ ok: true });
});

// ============================================
// WEBSOCKET
// ============================================
const server = http.createServer(app);
const wss = new WebSocket.Server({ server, path: "/ws" });
const clients = new Map();
const wsMsgCounts = new Map();

wss.on("connection", (ws, req) => {
    const origin = req.headers.origin;
    if (origin && !isAllowedOrigin(origin)) {
        logWarn(`WS подключение с другого Origin отклонено: ${origin}`);
        return ws.close(1008, "origin_not_allowed");
    }

    const token = new URL(req.url, `http://${req.headers.host}`).searchParams.get("token");
    if (!token) return ws.close(1008, "no_token");
    let userId;
    try {
        if (isTokenRevoked(token)) return ws.close(1008, "token_revoked");
        userId = jwt.verify(token, JWT_SECRET, JWT_OPTS).userId;
    } catch (e) { return ws.close(1008, "invalid_token"); }
    const user = db.prepare("SELECT is_banned, username FROM users WHERE id = ?").get(userId);
    if (!user || user.is_banned) return ws.close(1008, "banned");

    ws.id = crypto.randomUUID();
    ws.userId = userId;
    ws.jti = tokenJti(token);
    ws.isAlive = true;

    if (!clients.has(userId)) clients.set(userId, new Set());
    clients.get(userId).add(ws);
    cancelPendingCallDrop(userId);
    broadcastAll({ type: "presence", user_id: userId, status: "online" });
    // Send the current presence snapshot to the freshly connected client so a reload
    // does not lose who is online until the next presence event.
    try {
        ws.send(JSON.stringify({ type: "presence_snapshot", user_ids: Array.from(clients.keys()) }));
    } catch (e) { /* ignore */ }

    const pingInterval = setInterval(() => {
        if (ws.readyState === 1) try { ws.ping(); } catch(e) {}
    }, 30000);

    ws.on("pong", () => { ws.isAlive = true; });

    ws.on("message", (raw) => {
        try {
            const now = Date.now();
            let entry = wsMsgCounts.get(ws.id) || { count: 0, reset: now + 10000 };
            if (now > entry.reset) entry = { count: 0, reset: now + 10000 };
            entry.count++;
            wsMsgCounts.set(ws.id, entry);
            if (entry.count > 50) {
                logWarn(`@${user.username} спамит в WS. Отключаем.`);
                return ws.close(1008, "rate_limited");
            }

            const data = JSON.parse(raw.toString());
            if (data.type === "ping") {
                try { ws.send(JSON.stringify({ type: "pong" })); } catch(e) {}
                return;
            }
            if (typeof data.type === "string" && data.type.startsWith("call_")) {
                handleCallSignal(ws, data, user);
            }
            if (data.type === "typing" && data.chat_id) {
                if (db.prepare("SELECT 1 FROM chat_members WHERE chat_id = ? AND user_id = ?").get(data.chat_id, ws.userId)) {
                    broadcast(data.chat_id, { type: "typing", chat_id: data.chat_id, user_id: ws.userId, username: user.username });
                }
            }
        } catch (e) {
            logError(`WS message error: ${e.message}`);
        }
    });

    ws.on("close", () => {
        clearInterval(pingInterval);
        wsMsgCounts.delete(ws.id);
        clients.get(userId)?.delete(ws);
        if (clients.get(userId)?.size === 0) {
            clients.delete(userId);
            broadcastAll({ type: "presence", user_id: userId, status: "offline" });
            // Give the client a few seconds to reconnect before ending the call:
            // a short Wi-Fi/LTE blip must not kill an ongoing call.
            scheduleDropCallsForUser(userId);
        }
    });

    ws.on("error", () => {});
});

function broadcast(chatId, data) {
    const members = db.prepare("SELECT user_id FROM chat_members WHERE chat_id = ?").all(chatId);
    const payload = JSON.stringify(data);
    members.forEach(m => clients.get(m.user_id)?.forEach(ws => { if (ws.readyState === 1) try { ws.send(payload); } catch(e) {} }));
}
function broadcastAll(data) {
    const payload = JSON.stringify(data);
    clients.forEach(set => set.forEach(ws => { if (ws.readyState === 1) try { ws.send(payload); } catch(e) {} }));
}

// ============================================
// СИГНАЛИНГ ЗВОНКОВ
// ============================================
const activeCalls = new Map();
function sendWs(userId, data) {
    const payload = JSON.stringify(data);
    clients.get(userId)?.forEach(ws => { if (ws.readyState === 1) try { ws.send(payload); } catch (e) {} });
    return !!clients.get(userId)?.size;
}
function handleCallSignal(ws, data, user) {
    const callId = cleanString(data.call_id, 64);
    if (!callId) return;
    const call = activeCalls.get(callId);
    if (data.type === "call_invite") {
        const to = cleanString(data.to, 64);
        if (!to || to === ws.userId) return;
        if (!clients.get(to)?.size) return sendWs(ws.userId, { type: "call_unavailable", call_id: callId, reason: "offline" });
        if ([...activeCalls.values()].some(c => c.from === ws.userId || c.to === ws.userId)) return sendWs(ws.userId, { type: "call_busy", call_id: callId });
        const me = getUserById(ws.userId);
        activeCalls.set(callId, { call_id: callId, from: ws.userId, to, call_type: data.call_type === "video" ? "video" : "audio", created_at: Date.now(), accepted_at: 0 });
        const ok = sendWs(to, { type: "call_invite", call_id: callId, from: { id: ws.userId, username: user.username, display_name: me?.display_name || user.username, avatar_url: me?.avatar_url || "" }, call_type: data.call_type === "video" ? "video" : "audio" });
        if (!ok) { activeCalls.delete(callId); sendWs(ws.userId, { type: "call_unavailable", call_id: callId, reason: "offline" }); }
        return;
    }
    if (!call) return;
    if (call.from !== ws.userId && call.to !== ws.userId) return;
    const other = call.from === ws.userId ? call.to : call.from;
    const forward = (type, extra = {}) => sendWs(other, { type, call_id: callId, ...extra });
    switch (data.type) {
        case "call_busy": case "call_reject": case "call_end":
            forward(data.type === "call_busy" ? "call_busy" : data.type, { reason: cleanString(data.reason, 32) || "ended" });
            activeCalls.delete(callId);
            break;
        case "call_accept": call.accepted_at = Date.now(); forward("call_accept"); break;
        case "call_offer": forward("call_offer", { sdp: data.sdp }); break;
        case "call_answer": forward("call_answer", { sdp: data.sdp }); break;
        case "call_ice": forward("call_ice", { candidate: data.candidate }); break;
        case "ping": break;
        default: break;
    }
}

// Called when the last WebSocket of a user is gone: end any call they take part in
// and tell the other side, so nobody is stuck in a "call is going" state.
function dropCallsForUser(userId, reason = "disconnected") {
    for (const [id, call] of activeCalls) {
        if (call.from !== userId && call.to !== userId) continue;
        activeCalls.delete(id);
        sendWs(call.from === userId ? call.to : call.from, { type: "call_end", call_id: id, reason });
    }
}

// Grace period before a disconnected client is considered gone. The client
// reconnects within a few seconds after a short network drop, and cancelPending
// CallDrop() keeps the call alive in that case.
const pendingCallDrops = new Map();
function scheduleDropCallsForUser(userId) {
    if (pendingCallDrops.has(userId)) return;
    const timer = setTimeout(() => {
        pendingCallDrops.delete(userId);
        if (!clients.get(userId)?.size) dropCallsForUser(userId);
    }, 15000);
    if (timer.unref) timer.unref();
    pendingCallDrops.set(userId, timer);
}
function cancelPendingCallDrop(userId) {
    const timer = pendingCallDrops.get(userId);
    if (!timer) return;
    clearTimeout(timer);
    pendingCallDrops.delete(userId);
}

// An invite that was never accepted must not stay forever (ring timeout is
// 45s on the clients). Accepted calls are live media sessions and must never
// be killed by a timer - they end only when a client sends call_end or the
// connection is gone. A very generous cap (6 hours) is only a safety net
// against leaked entries after a server-side crash of one client.
setInterval(() => {
    const now = Date.now();
    for (const [id, call] of activeCalls) {
        const accepted = call.accepted_at > 0;
        const age = now - (accepted ? call.accepted_at : call.created_at);
        const limit = accepted ? 6 * 60 * 60 * 1000 : 90 * 1000;
        if (age <= limit) continue;
        activeCalls.delete(id);
        sendWs(call.from, { type: "call_end", call_id: id, reason: accepted ? "ended" : "timeout" });
        sendWs(call.to, { type: "call_end", call_id: id, reason: accepted ? "ended" : "timeout" });
    }
}, 30000).unref();

// Multer and other upload errors must answer as JSON, otherwise the client
// only sees an HTML 500 and shows "Ошибка сервера".
app.use((err, req, res, next) => {
    if (res.headersSent) return next(err);
    if (err instanceof multer.MulterError) {
        const code = err.code === "LIMIT_FILE_SIZE" ? "file_too_large" : "upload_failed";
        return res.status(400).json({ error: code });
    }
    if (err && err.message === "invalid_file_type") {
        return res.status(400).json({ error: "invalid_file_type" });
    }
    if (err && (err.status === 400 || err.statusCode === 400)) {
        return res.status(400).json({ error: "bad_request" });
    }
    logError("Unhandled request error: " + (err && err.stack ? err.stack : err));
    res.status(500).json({ error: "server_error" });
});

server.listen(PORT, "0.0.0.0", () => { console.log(`\n${colors.green}SERVER STARTED on port ${PORT}${colors.reset}\n`); });
