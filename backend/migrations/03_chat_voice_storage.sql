-- ======================================================================
-- MIGRATION: 03_chat_voice_storage.sql
-- QUIZMASTER: Tạo bucket Supabase Storage `chat-voice` cho tin nhắn thoại
-- Chạy file này trong Supabase SQL Editor để cho phép upload & nghe ghi âm.
-- ======================================================================

-- 1. Tạo bucket công khai `chat-voice` (tối đa 10 MB mỗi file)
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'chat-voice',
  'chat-voice',
  TRUE,
  10485760,
  ARRAY['audio/webm', 'audio/wav', 'audio/mp4', 'audio/m4a', 'audio/aac', 'audio/ogg', 'audio/mpeg']
)
ON CONFLICT (id) DO UPDATE
SET public = TRUE,
    file_size_limit = 10485760;

-- 2. Mở quyền đọc & upload cho client (app dùng Firebase Auth + Supabase anon key)
DROP POLICY IF EXISTS "Allow public read chat-voice" ON storage.objects;
CREATE POLICY "Allow public read chat-voice"
  ON storage.objects FOR SELECT
  TO anon, authenticated
  USING (bucket_id = 'chat-voice');

DROP POLICY IF EXISTS "Allow public upload chat-voice" ON storage.objects;
CREATE POLICY "Allow public upload chat-voice"
  ON storage.objects FOR INSERT
  TO anon, authenticated
  WITH CHECK (bucket_id = 'chat-voice');
