// Định dạng giá tiền Việt Nam: 1.800.000 ₫
String formatPrice(num price) {
  final number = price.round().toString();
  final formatted = number.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (match) => '.',
  );
  return '$formatted ₫';
}

String _two(int n) => n.toString().padLeft(2, '0');

String formatDate(DateTime d) => '${_two(d.day)}/${_two(d.month)}/${d.year}';

String formatDateTime(DateTime d) =>
    '${formatDate(d)} ${_two(d.hour)}:${_two(d.minute)}';

// yyyy-MM-dd (khóa gom nhóm theo ngày)
String dayKey(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

// yyyy-MM (khóa gom nhóm theo tháng)
String monthKey(DateTime d) => '${d.year}-${_two(d.month)}';
