const express = require('express');
const cors = require('cors');
const crypto = require('crypto');

const {
  initializeApp,
  applicationDefault,
} = require('firebase-admin/app');

const { getAuth } = require('firebase-admin/auth');

// ==========================================
// 1. NẠP BIẾN MÔI TRƯỜNG
// ==========================================

require('dotenv').config();

// ==========================================
// 2. IMPORT SUPABASE VÀ MIDDLEWARE
// ==========================================

const supabase = require('./config/supabase');

const {
  verifyFirebaseToken,
  verifyUserStatus,
  requireAdmin,
} = require('./middleware/auth_middleware');

// ==========================================
// 3. KHỞI TẠO FIREBASE ADMIN
// ==========================================

initializeApp({
  credential: applicationDefault(),
  projectId: process.env.FIREBASE_PROJECT_ID || 'ltdd-appquizz-master',
});

const auth = getAuth();

// ==========================================
// 4. KHỞI TẠO EXPRESS & HÀM GỬI OTP QUA GAS
// ==========================================

const app = express();

app.disable('x-powered-by');
// Render đứng sau 1 lớp proxy: cần dòng này để req.ip là IP thật của người dùng
app.set('trust proxy', 1);
app.use((req, res, next) => {
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('X-Frame-Options', 'DENY');
  res.setHeader('Referrer-Policy', 'no-referrer');
  next();
});
app.use(cors());
app.use(express.json({ limit: '1mb' }));

const otpStore = new Map();
const registerOtpStore = new Map();
const OTP_TTL_MS = 5 * 60 * 1000;
const OTP_COOLDOWN_MS = 60 * 1000;
const OTP_MAX_ATTEMPTS = 5;

function generateSecureOtp() {
  return crypto.randomInt(100000, 1000000).toString();
}

// Giới hạn số lần gửi OTP theo IP (theo giờ) và theo email (theo ngày)
const otpSendLog = new Map(); // key -> { count, resetAt }
const HOUR_MS = 60 * 60 * 1000;

function limitOtpSends(req, res, next) {
  const now = Date.now();
  const email = String(req.body.email || '').trim().toLowerCase();
  const rules = [
    [`ip:${req.ip}`, 30, HOUR_MS],
    [`mail:${req.path}:${email}`, 5, 24 * HOUR_MS],
  ];

  const records = rules.map(([key, max, windowMs]) => {
    let record = otpSendLog.get(key);
    if (!record || now > record.resetAt) {
      record = { count: 0, resetAt: now + windowMs };
      otpSendLog.set(key, record);
    }
    return { record, max };
  });

  if (records.some(({ record, max }) => record.count >= max)) {
    return res.status(429).json({
      success: false,
      message: 'Bạn đã yêu cầu mã quá nhiều lần. Vui lòng thử lại sau.',
    });
  }

  // Chỉ tính lượt khi email được gửi thành công
  res.on('finish', () => {
    if (res.statusCode === 200) records.forEach(({ record }) => (record.count += 1));
  });
  return next();
}

function isOtpMatch(expected, actual) {
  const expectedBuf = Buffer.from(String(expected || ''), 'utf8');
  const actualBuf = Buffer.from(String(actual || ''), 'utf8');
  if (expectedBuf.length !== actualBuf.length) return false;
  return crypto.timingSafeEqual(expectedBuf, actualBuf);
}

// Dọn các OTP hết hạn định kỳ để tránh rò rỉ bộ nhớ
setInterval(() => {
  const now = Date.now();
  for (const [key, record] of otpStore.entries()) {
    if (now > record.expiresAt) {
      otpStore.delete(key);
    }
  }
  for (const [key, record] of otpSendLog.entries()) {
    if (now > record.resetAt) {
      otpSendLog.delete(key);
    }
  }
  for (const [key, record] of registerOtpStore.entries()) {
    if (now > record.expiresAt) {
      registerOtpStore.delete(key);
    }
  }
}, 5 * 60 * 1000).unref();

async function sendOtpViaGoogleAppsScript(email, otp) {
  const gasUrl = (process.env.GAS_EMAIL_URL || '').trim();
  if (!gasUrl) {
    throw new Error('Chưa cấu hình biến môi trường GAS_EMAIL_URL trên Render.');
  }

  const response = await fetch(gasUrl, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, otp }),
  });

  const rawText = await response.text();
  let result = {};
  try {
    result = JSON.parse(rawText);
  } catch (_) {
    throw new Error(`Phản hồi không hợp lệ từ Google Apps Script (HTTP ${response.status}).`);
  }

  if (!response.ok || result.success !== true) {
    throw new Error(result.message || 'Không thể gửi email qua Google Apps Script.');
  }
}

async function isAdminAccount(email) {
  const { data, error } = await supabase
    .from('nguoi_dung')
    .select('vai_tro')
    .ilike('email', email)
    .maybeSingle();

  // Lỗi truy vấn thì dừng lại, không được coi như "không phải admin"
  if (error) throw error;
  if (!data) return false;
  return data.vai_tro === 'admin' || data.vai_tro === 'super_admin';
}

// ==========================================
// 5.5. ĐĂNG KÝ ROUTER SUBJECT
// ==========================================
const subjectRoutes = require('./routes/subject.routes');
app.use('/api/subjects', subjectRoutes);

// Question and Storage API
const questionRoutes = require('./routes/question.routes');
app.use('/api/questions', questionRoutes);

// Quiz and Attempt API
const quizRoutes = require('./routes/quiz.routes');
app.use('/api/quiz', quizRoutes);

// Mật khẩu phòng Live
const liveRoutes = require('./routes/live.routes');
app.use('/api/live', liveRoutes);

// ==========================================
// 5. KIỂM TRA BACKEND
// ==========================================

app.get('/', (req, res) => {
  return res.json({
    success: true,
    message: 'QuizMaster Backend is running!',
    status: 'success',
  });
});

// ==========================================
// 6. KIỂM TRA KẾT NỐI SUPABASE
// ==========================================

app.get('/health/supabase', async (req, res) => {
  try {
    const { data, error } = await supabase
      .from('mon_hoc')
      .select('id')
      .limit(1);

    if (error) {
      console.error(
        'Supabase health check failed:',
        error.code,
        error.message
      );

      return res.status(503).json({
        success: false,
        message: 'Supabase connection failed',
      });
    }

    return res.json({
      success: true,
      message: 'Supabase connection is healthy',
      table: 'mon_hoc',
      rowsReturned: data.length,
    });
  } catch (error) {
    console.error('Supabase health check error:', error.message);

    return res.status(503).json({
      success: false,
      message: 'Supabase service unavailable',
    });
  }
});

// ==========================================
// 7. CẤP CUSTOM CLAIM AUTHENTICATED
// ==========================================

app.post('/auth/provision-role', async (req, res) => {
  const authHeader = req.headers.authorization || '';
  const match = authHeader.match(/^Bearer (.+)$/);

  if (!match) {
    return res.status(401).json({
      success: false,
      message: 'Missing Firebase ID Token',
    });
  }

  try {
    const decodedToken = await auth.verifyIdToken(match[1]);
    const user = await auth.getUser(decodedToken.uid);

    await auth.setCustomUserClaims(decodedToken.uid, {
      ...(user.customClaims || {}),
      role: 'authenticated',
    });

    const updatedUser = await auth.getUser(decodedToken.uid);

    console.log('========== FIREBASE CUSTOM CLAIM ==========');
    console.log('UID:', decodedToken.uid);
    console.log('ROLE:', updatedUser.customClaims?.role);
    console.log('===========================================');

    return res.json({
      success: true,
      message: 'Cap quyen thanh cong',
      role: updatedUser.customClaims?.role ?? null,
    });
  } catch (error) {
    console.error('========== FIREBASE AUTH ERROR ==========');
    console.error('ERROR CODE:', error.code);
    console.error('ERROR MESSAGE:', error.message);
    console.error('==========================================');

    return res.status(401).json({
      success: false,
      message: 'Firebase token không hợp lệ hoặc đã hết hạn.',
      errorCode: error.code || 'unknown',
    });
  }
});

// ==========================================
// 7.5. API GỬI OTP & ĐẶT LẠI MẬT KHẨU QUA EMAIL
// ==========================================

app.post('/api/auth/send-reset-otp', limitOtpSends, async (req, res) => {
  const email = (req.body.email || '').trim().toLowerCase();

  try {
    if (!email) {
      return res.status(400).json({ success: false, message: 'Vui lòng nhập email.' });
    }

    if (await isAdminAccount(email)) {
      return res.status(403).json({
        success: false,
        message: 'Tài khoản Quản trị viên không được phép đổi hoặc đặt lại mật khẩu.',
      });
    }

    // Giới hạn tần suất gửi lại OTP (chống spam email / DoS)
    const existing = otpStore.get(email);
    if (existing && Date.now() - (existing.lastSentAt || 0) < OTP_COOLDOWN_MS) {
      const waitSeconds = Math.ceil(
        (OTP_COOLDOWN_MS - (Date.now() - existing.lastSentAt)) / 1000
      );
      return res.status(429).json({
        success: false,
        message: `Vui lòng đợi ${waitSeconds} giây trước khi gửi lại mã.`,
      });
    }

    // Kiểm tra email có tồn tại trên Firebase Auth
    await auth.getUserByEmail(email);

    const otp = generateSecureOtp();
    otpStore.set(email, {
      otp,
      attempts: 0,
      lastSentAt: Date.now(),
      expiresAt: Date.now() + OTP_TTL_MS, // Hết hạn sau 5 phút
    });

    await sendOtpViaGoogleAppsScript(email, otp);

    return res.json({
      success: true,
      message: 'Đã gửi mã xác nhận gồm 6 chữ số tới email.',
    });
  } catch (error) {
    if (email) otpStore.delete(email);

    if (error.code === 'auth/user-not-found') {
      return res.status(404).json({
        success: false,
        message: 'Email này chưa được đăng ký tài khoản.',
      });
    }
    console.error('SEND OTP ERROR:', error);
    return res.status(500).json({
      success: false,
      message: 'Không thể gửi email xác nhận. Vui lòng thử lại sau.',
    });
  }
});

app.post('/api/auth/verify-reset-otp', (req, res) => {
  const email = (req.body.email || '').trim().toLowerCase();
  const otp = (req.body.otp || '').trim();

  const record = otpStore.get(email);
  if (!record) {
    return res.status(400).json({
      success: false,
      message: 'Bạn chưa yêu cầu gửi mã hoặc mã đã hết hạn.',
    });
  }
  if (Date.now() > record.expiresAt) {
    otpStore.delete(email);
    return res.status(400).json({
      success: false,
      message: 'Mã xác nhận đã hết hạn. Vui lòng gửi lại mã mới.',
    });
  }
  if (!isOtpMatch(record.otp, otp)) {
    record.attempts = (record.attempts || 0) + 1;
    if (record.attempts >= OTP_MAX_ATTEMPTS) {
      otpStore.delete(email);
      return res.status(429).json({
        success: false,
        message: 'Bạn đã nhập sai quá số lần cho phép. Vui lòng gửi lại mã mới.',
      });
    }
    return res.status(400).json({
      success: false,
      message: `Mã xác nhận không chính xác. Còn ${OTP_MAX_ATTEMPTS - record.attempts} lần thử.`,
    });
  }

  return res.json({
    success: true,
    message: 'Xác thực mã thành công.',
  });
});

app.post('/api/auth/reset-password-with-otp', async (req, res) => {
  try {
    const email = (req.body.email || '').trim().toLowerCase();
    const otp = (req.body.otp || '').trim();
    const newPassword = req.body.newPassword || '';

    if (await isAdminAccount(email)) {
      return res.status(403).json({
        success: false,
        message: 'Tài khoản Quản trị viên không được phép đổi hoặc đặt lại mật khẩu.',
      });
    }

    const record = otpStore.get(email);
    if (!record || Date.now() > record.expiresAt) {
      otpStore.delete(email);
      return res.status(400).json({
        success: false,
        message: 'Phiên xác thực không hợp lệ hoặc đã hết hạn.',
      });
    }
    if (!isOtpMatch(record.otp, otp)) {
      record.attempts = (record.attempts || 0) + 1;
      if (record.attempts >= OTP_MAX_ATTEMPTS) {
        otpStore.delete(email);
        return res.status(429).json({
          success: false,
          message: 'Bạn đã nhập sai quá số lần cho phép. Vui lòng gửi lại mã mới.',
        });
      }
      return res.status(400).json({
        success: false,
        message: 'Phiên xác thực không hợp lệ hoặc đã hết hạn.',
      });
    }
    if (newPassword.length < 6) {
      return res.status(400).json({
        success: false,
        message: 'Mật khẩu mới phải có ít nhất 6 ký tự.',
      });
    }

    const userRecord = await auth.getUserByEmail(email);
    await auth.updateUser(userRecord.uid, { password: newPassword });

    otpStore.delete(email);

    return res.json({
      success: true,
      message: 'Đặt lại mật khẩu thành công!',
    });
  } catch (error) {
    console.error('RESET PASSWORD ERROR:', error);
    return res.status(500).json({
      success: false,
      message: 'Không thể cập nhật mật khẩu. Vui lòng thử lại sau.',
    });
  }
});

// ==========================================
// 7.6. API ĐĂNG KÝ BẰNG OTP EMAIL (XÁC THỰC TRƯỚC KHI TẠO USER)
// ==========================================

app.post('/api/auth/send-register-otp', limitOtpSends, async (req, res) => {
  const email = String(req.body.email || '').trim().toLowerCase();
  const fullName = String(req.body.fullName || '').trim();
  const password = String(req.body.password || '');

  try {
    if (!fullName) {
      return res.status(400).json({
        success: false,
        message: 'Vui lòng nhập họ và tên.',
      });
    }
    if (!email || !email.includes('@')) {
      return res.status(400).json({
        success: false,
        message: 'Email không hợp lệ.',
      });
    }
    if (password.length < 6) {
      return res.status(400).json({
        success: false,
        message: 'Mật khẩu phải có ít nhất 6 ký tự.',
      });
    }

    // Giới hạn tần suất gửi lại OTP (chống spam)
    const existing = registerOtpStore.get(email);
    if (existing && Date.now() - (existing.lastSentAt || 0) < OTP_COOLDOWN_MS) {
      const waitSeconds = Math.ceil(
        (OTP_COOLDOWN_MS - (Date.now() - existing.lastSentAt)) / 1000
      );
      return res.status(429).json({
        success: false,
        message: `Vui lòng đợi ${waitSeconds} giây trước khi gửi lại mã.`,
      });
    }

    // Kiểm tra email đã tồn tại trên Firebase Auth chưa
    let alreadyExists = false;
    try {
      await auth.getUserByEmail(email);
      alreadyExists = true;
    } catch (lookupErr) {
      if (!lookupErr || lookupErr.code !== 'auth/user-not-found') {
        throw lookupErr;
      }
    }

    if (alreadyExists) {
      return res.status(409).json({
        success: false,
        message: 'Email này đã được đăng ký tài khoản.',
      });
    }

    const otp = generateSecureOtp();
    registerOtpStore.set(email, {
      otp,
      attempts: 0,
      lastSentAt: Date.now(),
      expiresAt: Date.now() + OTP_TTL_MS,
    });

    await sendOtpViaGoogleAppsScript(email, otp);

    return res.json({
      success: true,
      message: 'Đã gửi mã xác nhận gồm 6 chữ số tới email.',
    });
  } catch (error) {
    if (email) registerOtpStore.delete(email);
    console.error('SEND REGISTER OTP ERROR:', error);
    return res.status(500).json({
      success: false,
      message: 'Không thể gửi email xác nhận. Vui lòng thử lại sau.',
    });
  }
});

app.post('/api/auth/register-with-otp', async (req, res) => {
  const email = String(req.body.email || '').trim().toLowerCase();
  const fullName = String(req.body.fullName || '').trim();
  const password = String(req.body.password || '');
  const otp = String(req.body.otp || '').trim();

  if (!fullName) {
    return res.status(400).json({
      success: false,
      message: 'Vui lòng nhập họ và tên.',
    });
  }
  if (!email || !email.includes('@')) {
    return res.status(400).json({
      success: false,
      message: 'Email không hợp lệ.',
    });
  }
  if (password.length < 6) {
    return res.status(400).json({
      success: false,
      message: 'Mật khẩu phải có ít nhất 6 ký tự.',
    });
  }

  const record = registerOtpStore.get(email);
  if (!record || Date.now() > record.expiresAt) {
    registerOtpStore.delete(email);
    return res.status(400).json({
      success: false,
      message: 'Mã xác nhận không hợp lệ hoặc đã hết hạn. Vui lòng gửi lại mã mới.',
    });
  }

  if (!isOtpMatch(record.otp, otp)) {
    record.attempts = (record.attempts || 0) + 1;
    if (record.attempts >= OTP_MAX_ATTEMPTS) {
      registerOtpStore.delete(email);
      return res.status(429).json({
        success: false,
        message: 'Bạn đã nhập sai quá số lần cho phép. Vui lòng gửi lại mã mới.',
      });
    }
    return res.status(400).json({
      success: false,
      message: `Mã xác nhận không chính xác. Còn ${OTP_MAX_ATTEMPTS - record.attempts} lần thử.`,
    });
  }

  let createdUid = null;
  try {
    // Tạo user Firebase với emailVerified: true (vì đã xác thực OTP trước)
    const userRecord = await auth.createUser({
      email,
      password,
      displayName: fullName,
      emailVerified: true,
    });
    createdUid = userRecord.uid;

    // Gắn custom claim authenticated ngay để dùng Supabase RLS/API
    await auth.setCustomUserClaims(createdUid, {
      role: 'authenticated',
    });

    // Đồng bộ hồ sơ vào bảng nguoi_dung trên Supabase
    const { error: upsertError } = await supabase
      .from('nguoi_dung')
      .upsert(
        {
          id: createdUid,
          email,
          ho_ten: fullName,
          vai_tro: 'user',
          trang_thai: 'active',
          bi_khoa: false,
        },
        { onConflict: 'id' }
      );

    if (upsertError) {
      console.error('REGISTER SUPABASE UPSERT ERROR:', upsertError);
      // Rollback Firebase user để không bị lệch dữ liệu
      await auth.deleteUser(createdUid).catch(() => {});

      const isDuplicate = upsertError.code === '23505';
      return res.status(isDuplicate ? 409 : 500).json({
        success: false,
        code: upsertError.code || undefined,
        message: isDuplicate
          ? 'Email này đã tồn tại hồ sơ trên Supabase (khác ID Firebase). Hãy xóa bản ghi cũ trong bảng nguoi_dung rồi thử lại.'
          : `Không thể lưu hồ sơ người dùng (${upsertError.code || 'unknown'}): ${upsertError.message || 'Vui lòng thử lại sau.'}`,
      });
    }

    registerOtpStore.delete(email);

    return res.json({
      success: true,
      message: 'Đăng ký và xác thực email thành công!',
    });
  } catch (error) {
    if (error && error.code === 'auth/email-already-exists') {
      registerOtpStore.delete(email);
      return res.status(409).json({
        success: false,
        message: 'Email này đã được đăng ký tài khoản.',
      });
    }
    if (createdUid) {
      await auth.deleteUser(createdUid).catch(() => {});
    }
    console.error('REGISTER WITH OTP ERROR:', error);
    return res.status(500).json({
      success: false,
      message: 'Không thể tạo tài khoản. Vui lòng thử lại sau.',
    });
  }
});

// ==========================================
// 8. API KIỂM TRA THÔNG TIN NGƯỜI DÙNG
// ==========================================

app.get(
  '/api/auth/me',
  verifyFirebaseToken,
  verifyUserStatus,
  (req, res) => {
    return res.json({
      success: true,
      message: 'User authenticated successfully',
      user: req.user,
    });
  }
);

// ==========================================
// 9. API KIỂM TRA QUYỀN ADMIN
// ==========================================

app.get(
  '/api/auth/admin-check',
  verifyFirebaseToken,
  verifyUserStatus,
  requireAdmin,
  (req, res) => {
    return res.json({
      success: true,
      message: 'Admin authorization successful',
      user: req.user,
    });
  }
);

// ==========================================
// 9.5. API XÓA NGƯỜI DÙNG (SUPABASE + FIREBASE AUTH)
// ==========================================

app.delete(
  '/api/admin/users/:uid',
  verifyFirebaseToken,
  verifyUserStatus,
  requireAdmin,
  async (req, res) => {
    const targetUid = String(req.params.uid || '').trim();
    if (!targetUid) {
      return res.status(400).json({
        success: false,
        message: 'Thiếu mã người dùng (uid).',
      });
    }

    if (targetUid === req.user.id) {
      return res.status(400).json({
        success: false,
        message: 'Không thể tự xóa tài khoản đang đăng nhập.',
      });
    }

    try {
      const { data: targetUser, error: lookupError } = await supabase
        .from('nguoi_dung')
        .select('id, email, vai_tro')
        .eq('id', targetUid)
        .maybeSingle();

      if (lookupError) {
        console.error('DELETE USER LOOKUP ERROR:', lookupError);
        return res.status(503).json({
          success: false,
          message: 'Không thể kiểm tra thông tin tài khoản.',
        });
      }

      if (!targetUser) {
        return res.status(404).json({
          success: false,
          message: 'Không tìm thấy tài khoản trên hệ thống.',
        });
      }

      const targetRole = String(targetUser.vai_tro || 'user').toLowerCase();
      const requesterRole = String(req.user.vaiTro || 'user').toLowerCase();

      if (targetRole === 'super_admin') {
        return res.status(403).json({
          success: false,
          message: 'Không thể xóa tài khoản Super Admin.',
        });
      }

      if (targetRole === 'admin' && requesterRole !== 'super_admin') {
        return res.status(403).json({
          success: false,
          message: 'Chỉ Super Admin mới có quyền xóa tài khoản Admin.',
        });
      }

      // 1. Xóa trên Supabase trước để tránh lệch dữ liệu nếu vướng khóa ngoại (23503)
      const { data: deletedRows, error: deleteError } = await supabase
        .from('nguoi_dung')
        .delete()
        .eq('id', targetUid)
        .select('id');

      if (deleteError) {
        console.error('DELETE USER SUPABASE ERROR:', deleteError);
        if (deleteError.code === '23503') {
          return res.status(409).json({
            success: false,
            code: '23503',
            message:
              'Tài khoản này đang có dữ liệu bài làm/đề thi liên kết (lỗi khóa ngoại 23503). Hãy thêm ON DELETE CASCADE trên Supabase.',
          });
        }
        return res.status(500).json({
          success: false,
          message: `Không thể xóa tài khoản trên Supabase: ${deleteError.message}`,
        });
      }

      if (!deletedRows || deletedRows.length === 0) {
        return res.status(404).json({
          success: false,
          message: 'Không tìm thấy tài khoản để xóa trên Supabase.',
        });
      }

      // 2. Xóa trên Firebase Auth
      let firebaseDeleted = false;
      try {
        await auth.deleteUser(targetUid);
        firebaseDeleted = true;
      } catch (fbError) {
        if (fbError && fbError.code === 'auth/user-not-found') {
          firebaseDeleted = true;
        } else {
          console.error('DELETE USER FIREBASE ERROR:', fbError);
          return res.json({
            success: true,
            firebaseDeleted: false,
            message:
              'Đã xóa trên Supabase nhưng không thể xóa trên Firebase Auth. Vui lòng xóa thủ công trên Firebase Console.',
          });
        }
      }

      return res.json({
        success: true,
        firebaseDeleted,
        message: 'Đã xóa tài khoản khỏi cả Supabase và Firebase Auth.',
      });
    } catch (error) {
      console.error('DELETE USER ERROR:', error);
      return res.status(500).json({
        success: false,
        message: 'Lỗi máy chủ khi xóa tài khoản.',
      });
    }
  }
);

// ==========================================
// 10. KHỞI ĐỘNG SERVER
// ==========================================

const PORT = process.env.PORT || 3000;

app.listen(PORT, () => {
  console.log('==========================================');
  console.log(`QuizMaster Backend running on port ${PORT}`);
  console.log('Firebase Admin: Initialized');
  console.log('Supabase Client: Initialized');
  console.log('Authentication Middleware: Loaded');
  console.log('==========================================');
});