-- ======================================================================
-- MIGRATION: 07_admin_manage_users.sql   (chạy SAU file 06)
-- Cho phép màn hình quản lý người dùng ghi trực tiếp, theo đúng phân quyền.
-- Lưu ý: chạy lại file 06 thì phải chạy lại file này.
--   super_admin: sửa mọi tài khoản không phải super_admin, đổi vai trò user/admin
--   admin:       sửa, khóa tài khoản user
--   user:        chỉ sửa hồ sơ của mình, không đổi quyền và trạng thái
-- ======================================================================

CREATE OR REPLACE FUNCTION public.guard_nguoi_dung()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_uid TEXT := auth.jwt() ->> 'sub';
  v_role TEXT;
  v_self BOOLEAN;
BEGIN
  -- Backend (service_role) và RPC SECURITY DEFINER không bị ảnh hưởng
  IF current_user NOT IN ('anon', 'authenticated') THEN
    IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
    RETURN NEW;
  END IF;

  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'Không được xóa hồ sơ trực tiếp' USING ERRCODE = '42501';
  END IF;

  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Chưa đăng nhập' USING ERRCODE = '42501';
  END IF;

  IF TG_OP = 'INSERT' THEN
    IF NEW.id::text <> v_uid
       OR lower(NEW.email) IS DISTINCT FROM lower(auth.jwt() ->> 'email') THEN
      RAISE EXCEPTION 'Hồ sơ không khớp tài khoản' USING ERRCODE = '42501';
    END IF;
    NEW.vai_tro := 'user';
    NEW.trang_thai := 'active';
    NEW.bi_khoa := FALSE;
    RETURN NEW;
  END IF;

  IF NEW.id IS DISTINCT FROM OLD.id OR NEW.email IS DISTINCT FROM OLD.email THEN
    RAISE EXCEPTION 'Không được đổi mã hoặc email' USING ERRCODE = '42501';
  END IF;

  v_self := OLD.id::text = v_uid;
  IF public.is_app_admin() THEN
    SELECT vai_tro INTO v_role FROM public.nguoi_dung WHERE id::text = v_uid;
  END IF;

  IF NOT v_self THEN
    IF v_role IS NULL
       OR OLD.vai_tro = 'super_admin'
       OR (v_role = 'admin' AND OLD.vai_tro IS DISTINCT FROM 'user') THEN
      RAISE EXCEPTION 'Bạn không có quyền sửa tài khoản này' USING ERRCODE = '42501';
    END IF;
  END IF;

  IF NEW.vai_tro IS DISTINCT FROM OLD.vai_tro THEN
    IF v_self OR v_role IS DISTINCT FROM 'super_admin'
       OR NEW.vai_tro IS NULL OR NEW.vai_tro NOT IN ('admin', 'user') THEN
      RAISE EXCEPTION 'Chỉ Super Admin được đổi vai trò' USING ERRCODE = '42501';
    END IF;
  END IF;

  IF (NEW.trang_thai IS DISTINCT FROM OLD.trang_thai
      OR NEW.bi_khoa IS DISTINCT FROM OLD.bi_khoa)
     AND (v_self OR v_role IS NULL) THEN
    RAISE EXCEPTION 'Không được tự đổi trạng thái tài khoản' USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END;
$$;

-- Bỏ trigger cũ: nó chặn cả admin. guard_nguoi_dung ở trên đã bảo vệ các trường đó.
DROP TRIGGER IF EXISTS protect_nguoi_dung ON public.nguoi_dung;
