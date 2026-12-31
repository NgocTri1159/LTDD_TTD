const express = require('express');
const crypto = require('crypto');

const {
  verifyFirebaseToken,
  verifyUserStatus,
} = require('../middleware/auth_middleware');

const router = express.Router();

// Lưu trong bộ nhớ: mất khi server khởi động lại
const rooms = new Map(); // roomCode -> { salt, hash, ownerId, expiresAt }
const failures = new Map(); // uid:roomCode -> { count, resetAt }

const ROOM_TTL_MS = 12 * 60 * 60 * 1000;
const FAIL_WINDOW_MS = 5 * 60 * 1000;
const MAX_FAILURES = 5;

setInterval(() => {
  const now = Date.now();
  for (const [key, room] of rooms) {
    if (now > room.expiresAt) rooms.delete(key);
  }
  for (const [key, record] of failures) {
    if (now > record.resetAt) failures.delete(key);
  }
}, 5 * 60 * 1000).unref();

const hashPassword = (password, salt) => crypto.scryptSync(password, salt, 32);

function readInput(req) {
  const code = String(req.params.code || '').trim();
  const password = String((req.body && req.body.password) || '').trim();
  const valid = /^\d{4,10}$/.test(code) && password.length > 0 && password.length <= 100;
  return { code, password, valid };
}

router.use(verifyFirebaseToken, verifyUserStatus);

// Chủ phòng đăng ký mật khẩu cho phòng riêng tư
router.post('/rooms/:code', (req, res) => {
  const { code, password, valid } = readInput(req);
  if (!valid) {
    return res.status(400).json({ success: false, message: 'Mã phòng hoặc mật khẩu không hợp lệ.' });
  }

  const existing = rooms.get(code);
  if (existing && Date.now() < existing.expiresAt && existing.ownerId !== req.user.id) {
    return res.status(409).json({ success: false, message: 'Mã phòng đã được dùng, hãy tạo lại.' });
  }

  const salt = crypto.randomBytes(16);
  rooms.set(code, {
    salt,
    hash: hashPassword(password, salt),
    ownerId: req.user.id,
    expiresAt: Date.now() + ROOM_TTL_MS,
  });

  return res.status(201).json({ success: true });
});

// Người vào phòng kiểm tra mật khẩu
router.post('/rooms/:code/verify', (req, res) => {
  const { code, password, valid } = readInput(req);
  if (!valid) {
    return res.status(400).json({ success: false, message: 'Mã phòng hoặc mật khẩu không hợp lệ.' });
  }

  const room = rooms.get(code);
  if (!room || Date.now() > room.expiresAt) {
    return res.status(404).json({
      success: false,
      message: 'Phòng này không còn nhận người mới. Chủ phòng cần tạo lại.',
    });
  }

  const key = `${req.user.id}:${code}`;
  let record = failures.get(key);
  if (!record || Date.now() > record.resetAt) {
    record = { count: 0, resetAt: Date.now() + FAIL_WINDOW_MS };
  }
  if (record.count >= MAX_FAILURES) {
    return res.status(429).json({ success: false, message: 'Sai quá nhiều lần, hãy thử lại sau 5 phút.' });
  }

  if (!crypto.timingSafeEqual(room.hash, hashPassword(password, room.salt))) {
    record.count += 1;
    failures.set(key, record);
    return res.status(403).json({ success: false, message: 'Mật khẩu không chính xác.' });
  }

  failures.delete(key);
  return res.json({ success: true });
});

// TURN (Metered): tài khoản lấy từ biến môi trường, không ghi vào mã nguồn
router.get('/ice-servers', (req, res) => {
  const username = process.env.TURN_USERNAME;
  const credential = process.env.TURN_CREDENTIAL;
  if (!username || !credential) {
    return res.status(503).json({ success: false, message: 'Chưa cấu hình TURN.' });
  }

  const turnUrls = [
    'turn:global.relay.metered.ca:80',
    'turn:global.relay.metered.ca:80?transport=tcp',
    'turn:global.relay.metered.ca:443',
    'turns:global.relay.metered.ca:443?transport=tcp',
  ];

  return res.json({
    success: true,
    iceServers: [
      { urls: 'stun:stun.relay.metered.ca:80' },
      ...turnUrls.map((urls) => ({ urls, username, credential })),
    ],
  });
});

module.exports = router;
