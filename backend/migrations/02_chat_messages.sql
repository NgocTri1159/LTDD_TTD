-- ======================================================================
-- MIGRATION: 02_chat_messages.sql
-- QUIZMASTER: Bảng tin nhắn bạn bè (1-1) và tin nhắn phòng thi / trong trận
-- Chạy file này trong Supabase SQL Editor để kích hoạt tính năng Chat Realtime.
-- ======================================================================

-- 1. Bảng tin nhắn 1-1 giữa bạn bè
CREATE TABLE IF NOT EXISTS public.tin_nhan_ban_be (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  nguoi_gui_email TEXT NOT NULL,
  nguoi_nhan_email TEXT NOT NULL,
  noi_dung TEXT NOT NULL CHECK (char_length(trim(noi_dung)) > 0),
  da_doc BOOLEAN NOT NULL DEFAULT FALSE,
  ngay_tao TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_tin_nhan_ban_be_pair
  ON public.tin_nhan_ban_be (lower(nguoi_gui_email), lower(nguoi_nhan_email), ngay_tao DESC);

-- 2. Bảng tin nhắn trong phòng chờ / trong trận
CREATE TABLE IF NOT EXISTS public.tin_nhan_phong (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  phong_id TEXT NOT NULL,
  nguoi_gui_id TEXT NOT NULL,
  nguoi_gui_ten TEXT NOT NULL,
  nguoi_gui_avatar TEXT,
  noi_dung TEXT NOT NULL CHECK (char_length(trim(noi_dung)) > 0),
  loai TEXT NOT NULL DEFAULT 'text' CHECK (loai IN ('text', 'quick')),
  ngay_tao TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_tin_nhan_phong_room
  ON public.tin_nhan_phong (phong_id, ngay_tao ASC);

-- 3. Cấp quyền truy cập cho Supabase client (app dùng Firebase Auth + Supabase anon key)
ALTER TABLE public.tin_nhan_ban_be DISABLE ROW LEVEL SECURITY;
ALTER TABLE public.tin_nhan_phong DISABLE ROW LEVEL SECURITY;

GRANT SELECT, INSERT, UPDATE, DELETE ON public.tin_nhan_ban_be TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.tin_nhan_phong TO anon, authenticated;

-- 4. Bật Supabase Realtime cho cả 2 bảng
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'tin_nhan_ban_be'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.tin_nhan_ban_be;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'tin_nhan_phong'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.tin_nhan_phong;
  END IF;
END $$;
