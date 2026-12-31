-- ======================================================================
-- MIGRATION: 06_secure_users_exams.sql   (chạy SAU file 05)
-- Khóa quyền tài khoản, đề thi, câu hỏi, đáp án.
--
-- Hoàn tác nếu app lỗi:
--   DROP TRIGGER guard_nguoi_dung ON public.nguoi_dung;
--   ALTER TABLE public.<tên bảng> DISABLE ROW LEVEL SECURITY;
-- ======================================================================

BEGIN;

-- Admin đã bị khóa không còn quyền admin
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
      AND lower(trang_thai::text) IN ('active', 'true')
      AND bi_khoa IS NOT TRUE
  );
$$;

-- ---------- 0. Sửa 3 hàm cũ đang coi trang_thai (text) là boolean ----------
DO $fix$
DECLARE
  f RECORD;
  def TEXT;
  active_expr TEXT := $x$lower(nd.trang_thai::text) IN ('active', 'true')$x$;
BEGIN
  FOR f IN
    SELECT oid FROM pg_proc
    WHERE pronamespace = 'public'::regnamespace
      AND proname IN ('is_admin', 'admin_set_user_status', 'super_admin_set_user_role')
  LOOP
    def := pg_get_functiondef(f.oid);
    def := replace(def, 'nd.trang_thai = true', active_expr);
    def := replace(def, 'SELECT nd.vai_tro, nd.trang_thai', 'SELECT nd.vai_tro, ' || active_expr);
    def := replace(def, 'SET trang_thai = new_status',
                   $x$SET trang_thai = CASE WHEN new_status THEN 'active' ELSE 'inactive' END$x$);
    EXECUTE def;
  END LOOP;
END
$fix$;

-- Dữ liệu cũ có thể đang lưu 'true': chuẩn hóa về 'active'
UPDATE public.nguoi_dung SET trang_thai = 'active' WHERE lower(trang_thai) = 'true';

-- ---------- 1. nguoi_dung: chặn tự nâng quyền ----------
-- Chỉ áp dụng cho lệnh ghi trực tiếp từ app (role anon/authenticated).
-- Backend (service_role) và RPC SECURITY DEFINER không bị ảnh hưởng.
CREATE OR REPLACE FUNCTION public.guard_nguoi_dung()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_uid TEXT := auth.jwt() ->> 'sub';
BEGIN
  IF current_user NOT IN ('anon', 'authenticated') THEN
    IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
    RETURN NEW;
  END IF;

  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'Không được xóa hồ sơ trực tiếp' USING ERRCODE = '42501';
  END IF;

  IF v_uid IS NULL OR NEW.id::text <> v_uid THEN
    RAISE EXCEPTION 'Chỉ được sửa hồ sơ của chính mình' USING ERRCODE = '42501';
  END IF;

  IF TG_OP = 'INSERT' THEN
    IF lower(NEW.email) IS DISTINCT FROM lower(auth.jwt() ->> 'email') THEN
      RAISE EXCEPTION 'Email không khớp tài khoản' USING ERRCODE = '42501';
    END IF;
    NEW.vai_tro := 'user';
    NEW.trang_thai := 'active';
    NEW.bi_khoa := FALSE;
    RETURN NEW;
  END IF;

  IF NEW.id IS DISTINCT FROM OLD.id
     OR NEW.email IS DISTINCT FROM OLD.email
     OR NEW.vai_tro IS DISTINCT FROM OLD.vai_tro
     OR NEW.trang_thai IS DISTINCT FROM OLD.trang_thai
     OR NEW.bi_khoa IS DISTINCT FROM OLD.bi_khoa THEN
    RAISE EXCEPTION 'Không được đổi quyền hoặc trạng thái tài khoản' USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS guard_nguoi_dung ON public.nguoi_dung;
CREATE TRIGGER guard_nguoi_dung
  BEFORE INSERT OR UPDATE OR DELETE ON public.nguoi_dung
  FOR EACH ROW EXECUTE FUNCTION public.guard_nguoi_dung();

-- ---------- 2. Đề thi, câu hỏi, đáp án ----------
-- Xóa toàn bộ policy cũ (gồm các policy "Allow all") trước khi bật RLS
DO $$
DECLARE p RECORD;
BEGIN
  FOR p IN
    SELECT tablename, policyname FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('de_thi', 'cau_hoi', 'dap_an', 'de_thi_cau_hoi')
  LOOP
    EXECUTE format('DROP POLICY %I ON public.%I', p.policyname, p.tablename);
  END LOOP;
END $$;

ALTER TABLE public.de_thi ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cau_hoi ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.dap_an ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.de_thi_cau_hoi ENABLE ROW LEVEL SECURITY;

CREATE POLICY exam_read ON public.de_thi FOR SELECT TO anon, authenticated
  USING ((trang_thai = 'da_xuat_ban' AND cong_khai = TRUE)
         OR nguoi_tao_id::text = (auth.jwt() ->> 'sub'));
CREATE POLICY exam_owner_write ON public.de_thi FOR ALL TO authenticated
  USING (nguoi_tao_id::text = (auth.jwt() ->> 'sub'))
  WITH CHECK (nguoi_tao_id::text = (auth.jwt() ->> 'sub'));
CREATE POLICY exam_admin ON public.de_thi FOR ALL TO authenticated
  USING (public.is_app_admin()) WITH CHECK (public.is_app_admin());

-- Câu hỏi đọc được nếu không thuộc đề nào, hoặc đề đó đọc được
CREATE POLICY question_read ON public.cau_hoi FOR SELECT TO anon, authenticated
  USING (de_thi_id IS NULL
         OR EXISTS (SELECT 1 FROM public.de_thi d WHERE d.id = cau_hoi.de_thi_id));
CREATE POLICY question_owner_write ON public.cau_hoi FOR ALL TO authenticated
  USING (EXISTS (SELECT 1 FROM public.de_thi d
                 WHERE d.id = cau_hoi.de_thi_id
                   AND d.nguoi_tao_id::text = (auth.jwt() ->> 'sub')))
  WITH CHECK (EXISTS (SELECT 1 FROM public.de_thi d
                      WHERE d.id = cau_hoi.de_thi_id
                        AND d.nguoi_tao_id::text = (auth.jwt() ->> 'sub')));
CREATE POLICY question_admin ON public.cau_hoi FOR ALL TO authenticated
  USING (public.is_app_admin()) WITH CHECK (public.is_app_admin());

CREATE POLICY answer_read ON public.dap_an FOR SELECT TO anon, authenticated
  USING (EXISTS (SELECT 1 FROM public.cau_hoi c WHERE c.id = dap_an.cau_hoi_id));
CREATE POLICY answer_owner_write ON public.dap_an FOR ALL TO authenticated
  USING (EXISTS (SELECT 1 FROM public.cau_hoi c
                 JOIN public.de_thi d ON d.id = c.de_thi_id
                 WHERE c.id = dap_an.cau_hoi_id
                   AND d.nguoi_tao_id::text = (auth.jwt() ->> 'sub')))
  WITH CHECK (EXISTS (SELECT 1 FROM public.cau_hoi c
                      JOIN public.de_thi d ON d.id = c.de_thi_id
                      WHERE c.id = dap_an.cau_hoi_id
                        AND d.nguoi_tao_id::text = (auth.jwt() ->> 'sub')));
CREATE POLICY answer_admin ON public.dap_an FOR ALL TO authenticated
  USING (public.is_app_admin()) WITH CHECK (public.is_app_admin());

CREATE POLICY link_read ON public.de_thi_cau_hoi FOR SELECT TO anon, authenticated
  USING (EXISTS (SELECT 1 FROM public.de_thi d WHERE d.id = de_thi_cau_hoi.de_thi_id));
CREATE POLICY link_write ON public.de_thi_cau_hoi FOR ALL TO authenticated
  USING (public.is_app_admin()
         OR EXISTS (SELECT 1 FROM public.de_thi d
                    WHERE d.id = de_thi_cau_hoi.de_thi_id
                      AND d.nguoi_tao_id::text = (auth.jwt() ->> 'sub')))
  WITH CHECK (public.is_app_admin()
         OR EXISTS (SELECT 1 FROM public.de_thi d
                    WHERE d.id = de_thi_cau_hoi.de_thi_id
                      AND d.nguoi_tao_id::text = (auth.jwt() ->> 'sub')));

-- ---------- 3. Bảng mã PIN cũ: app không được truy cập ----------
ALTER TABLE public.password_reset_pins ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.password_reset_pins FROM anon, authenticated;

COMMIT;

-- ---------- Kiểm tra thủ công sau khi chạy ----------
-- Các hàm dưới đây phải có security_definer = true và tự kiểm tra quyền người gọi.
SELECT proname, prosecdef AS security_definer, pg_get_functiondef(oid) AS noi_dung
FROM pg_proc
WHERE pronamespace = 'public'::regnamespace
  AND proname IN ('admin_set_user_status', 'super_admin_set_user_role');
