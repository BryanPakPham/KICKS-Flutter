// Tên hiển thị tiếng Việt cho danh mục.
// Giữ nguyên khóa gốc (tiếng Anh) trong Firestore và bộ lọc,
// chỉ đổi chữ hiển thị trên giao diện.
const Map<String, String> _categoryLabels = {
  'All Shoes': 'Tất cả giày',
  'Men Shoes': 'Giày nam',
  'Women Shoes': 'Giày nữ',
  'Kids Shoes': 'Giày trẻ em',
  'Running': 'Giày chạy bộ',
  'Jordan': 'Jordan',
  'Lifestyle': 'Giày thời trang',
};

/// Danh mục chưa có bản dịch (do Admin thêm mới) sẽ giữ nguyên tên.
String categoryLabel(String category) {
  return _categoryLabels[category] ?? category;
}
