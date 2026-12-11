// Tên hiển thị tiếng Việt cho màu sản phẩm.
// Giữ nguyên tên màu gốc trong dữ liệu (tồn kho và giỏ hàng dùng tên
// màu làm khóa), chỉ đổi chữ hiển thị trên giao diện.
const Map<String, String> _colorLabels = {
  'white': 'Trắng',
  'black': 'Đen',
  'red': 'Đỏ',
  'grey': 'Xám',
  'gray': 'Xám',
  'pink': 'Hồng',
  'blue': 'Xanh dương',
  'green': 'Xanh lá',
  'yellow': 'Vàng',
  'orange': 'Cam',
  'purple': 'Tím',
  'brown': 'Nâu',
  'beige': 'Be',
  'cream': 'Kem',
  'navy': 'Xanh navy',
  'silver': 'Bạc',
  'gold': 'Vàng kim',
  'multi': 'Nhiều màu',
};

String _translatePart(String part) {
  final trimmed = part.trim();
  return _colorLabels[trimmed.toLowerCase()] ?? trimmed;
}

/// Màu chưa có bản dịch (hoặc đã là tiếng Việt) được giữ nguyên.
/// Hỗ trợ tên ghép như "White/Black" -> "Trắng/Đen".
String colorLabel(String name) {
  if (name.contains('/')) {
    return name.split('/').map(_translatePart).join('/');
  }
  return _translatePart(name);
}
