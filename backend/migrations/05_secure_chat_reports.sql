-- ======================================================================
-- MIGRATION: 05_secure_chat_reports.sql
-- Bật RLS cho tin nhắn và báo cáo. Chạy trong Supabase SQL Editor.
-- Danh tính lấy từ Firebase ID Token: sub = uid, email = email.
-- Lưu ý: KHÔNG chạy lại 02 và 04 sau file này (chúng sẽ tắt RLS trở lại).
-- ======================================================================

BEGIN;

CREATE OR REPLACE FUNCTION public.is_app_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.nguoi_dung
    WHERE id::text = (auth.jwt() ->> 'sub')
      AND vai_tro IN ('admin', 'super_admin')
      AND bi_khoa IS NOT TRUE
  );
$$;

REVOKE ALL ON FUNCTION public.is_app_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_app_admin() TO authenticated;

-- ---------- Tin nhắn bạn bè ----------
ALTER TABLE public.tin_nhan_ban_be ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.tin_nhan_ban_be FROM anon, authenticated;
GRANT SELECT, INSERT ON public.tin_nhan_ban_be TO authenticated;
GRANT UPDATE (da_doc) ON public.tin_nhan_ban_be TO authenticated;

DROP POLICY IF EXISTS friend_msg_select ON public.tin_nhan_ban_be;
CREATE POLICY friend_msg_select ON public.tin_nhan_ban_be
  FOR SELECT TO authenticated
  USING (lower(auth.jwt() ->> 'email') IN (lower(nguoi_gui_email), lower(nguoi_nhan_email)));

DROP POLICY IF EXISTS friend_msg_insert ON public.tin_nhan_ban_be;
CREATE POLICY friend_msg_insert ON public.tin_nhan_ban_be
  FOR INSERT TO authenticated
  WITH CHECK (lower(nguoi_gui_email) = lower(auth.jwt() ->> 'email'));

DROP POLICY IF EXISTS friend_msg_mark_read ON public.tin_nhan_ban_be;
CREATE POLICY friend_msg_mark_read ON public.tin_nhan_ban_be
  FOR UPDATE TO authenticated
  USING (lower(nguoi_nhan_email) = lower(auth.jwt() ->> 'email'))
  WITH CHECK (lower(nguoi_nhan_email) = lower(auth.jwt() ->> 'email'));

-- ---------- Tin nhắn phòng ----------
ALTER TABLE public.tin_nhan_phong ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.tin_nhan_phong FROM anon, authenticated;
GRANT SELECT, INSERT ON public.tin_nhan_phong TO authenticated;

DROP POLICY IF EXISTS room_msg_select ON public.tin_nhan_phong;
CREATE POLICY room_msg_select ON public.tin_nhan_phong
  FOR SELECT TO authenticated
  USING (true);

DROP POLICY IF EXISTS room_msg_insert ON public.tin_nhan_phong;
CREATE POLICY room_msg_insert ON public.tin_nhan_phong
  FOR INSERT TO authenticated
  WITH CHECK (nguoi_gui_id = (auth.jwt() ->> 'sub'));

-- ---------- Báo cáo ----------
ALTER TABLE public.bao_cao ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.bao_cao FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.bao_cao TO authenticated;

DROP POLICY IF EXISTS report_select ON public.bao_cao;
CREATE POLICY report_select ON public.bao_cao
  FOR SELECT TO authenticated
  USING (nguoi_gui_id = (auth.jwt() ->> 'sub') OR public.is_app_admin());

DROP POLICY IF EXISTS report_insert ON public.bao_cao;
CREATE POLICY report_insert ON public.bao_cao
  FOR INSERT TO authenticated
  WITH CHECK (nguoi_gui_id = (auth.jwt() ->> 'sub'));

DROP POLICY IF EXISTS report_update ON public.bao_cao;
CREATE POLICY report_update ON public.bao_cao
  FOR UPDATE TO authenticated
  USING (public.is_app_admin())
  WITH CHECK (public.is_app_admin());

DROP POLICY IF EXISTS report_delete ON public.bao_cao;
CREATE POLICY report_delete ON public.bao_cao
  FOR DELETE TO authenticated
  USING (public.is_app_admin());

COMMIT;
