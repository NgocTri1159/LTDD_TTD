/// Model ánh xạ bảng public.dap_an_da_chon trong Supabase.
class SelectedAnswerModel {
  final String id;
  final String chiTietLamBaiId;
  final String? dapAnId;
  final String? noiDungTraLoi;
  final double? giaTriSo;
  final int thuTuLuaChon;
  final DateTime? ngayTao;

  const SelectedAnswerModel({
    required this.id,
    required this.chiTietLamBaiId,
    this.dapAnId,
    this.noiDungTraLoi,
    this.giaTriSo,
    this.thuTuLuaChon = 1,
    this.ngayTao,
  });

  factory SelectedAnswerModel.fromJson(Map<String, dynamic> json) {
    return SelectedAnswerModel(
      id: json['id'] as String? ?? '',
      chiTietLamBaiId: json['chi_tiet_lam_bai_id'] as String? ?? '',
      dapAnId: json['dap_an_id'] as String?,
      noiDungTraLoi: json['noi_dung_tra_loi'] as String?,
      giaTriSo: (json['gia_tri_so'] as num?)?.toDouble(),
      thuTuLuaChon: (json['thu_tu_lua_chon'] as num?)?.toInt() ?? 1,
      ngayTao: json['ngay_tao'] != null
          ? DateTime.tryParse(json['ngay_tao'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id.isNotEmpty) 'id': id,
      'chi_tiet_lam_bai_id': chiTietLamBaiId,
      if (dapAnId != null) 'dap_an_id': dapAnId,
      if (noiDungTraLoi != null) 'noi_dung_tra_loi': noiDungTraLoi,
      if (giaTriSo != null) 'gia_tri_so': giaTriSo,
      'thu_tu_lua_chon': thuTuLuaChon,
      if (ngayTao != null) 'ngay_tao': ngayTao!.toIso8601String(),
    };
  }

  /// JSON cho INSERT – loại bỏ các trường có giá trị mặc định trong DB.
  Map<String, dynamic> toInsertJson() {
    return {
      'chi_tiet_lam_bai_id': chiTietLamBaiId,
      if (dapAnId != null) 'dap_an_id': dapAnId,
      if (noiDungTraLoi != null) 'noi_dung_tra_loi': noiDungTraLoi,
      if (giaTriSo != null) 'gia_tri_so': giaTriSo,
    };
  }
}
