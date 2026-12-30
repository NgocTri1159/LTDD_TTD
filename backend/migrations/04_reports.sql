-- =========================================================================
-- MIGRATION: 04_reports.sql
-- QUIZMASTER: Tạo bảng lưu báo cáo / góp ý từ người dùng gửi về Admin
-- Chạy file này trong Supabase SQL Editor để kích hoạt tính năng Báo cáo.
-- =========================================================================

CREATE TABLE IF NOT EXISTS public.bao_cao (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  nguoi_gui_id TEXT NOT NULL,
  nguoi_gui_email TEXT,
  nguoi_gui_ten TEXT,
  loai TEXT NOT NULL DEFAULT 'bug', -- 'bug', 'question', 'user', 'other'
  tieu_de TEXT NOT NULL,
  noi_dung TEXT NOT NULL,
  trang_thai TEXT NOT NULL DEFAULT 'cho_xu_ly', -- 'cho_xu_ly', 'dang_xu_ly', 'da_xu_ly', 'tu_choi'
  phan_hoi_admin TEXT,
  ngay_tao TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  cap_nhat_luc TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_bao_cao_trang_thai
  ON public.bao_cao (trang_thai, ngay_tao DESC);

CREATE INDEX IF NOT EXISTS idx_bao_cao_nguoi_gui
  ON public.bao_cao (nguoi_gui_id);

-- App sử dụng Firebase Auth + Supabase publishable key
ALTER TABLE public.bao_cao DISABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.bao_cao TO anon, authenticated;
