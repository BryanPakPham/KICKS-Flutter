import 'package:flutter/material.dart';

import 'format.dart';
import 'theme.dart';

// =====================================================================
// THÔNG BÁO / HỘP THOẠI
// =====================================================================
void showSnack(BuildContext context, String message, {bool error = false}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;

  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: error ? AppColors.danger : AppColors.ink,
      behavior: SnackBarBehavior.floating,
      width: 460,
    ),
  );
}

// Hộp thoại xác nhận cho thao tác xóa / hủy / đổi trạng thái
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmText = 'Xác nhận',
  bool danger = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: Colors.white,
      title: Text(title),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Text(message),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Hủy bỏ'),
        ),
        FilledButton(
          style: danger ? dangerButton() : primaryButton(),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(confirmText),
        ),
      ],
    ),
  );

  return result == true;
}

// Hộp thoại nhập một dòng văn bản (ví dụ lý do hủy đơn)
Future<String?> promptDialog(
  BuildContext context, {
  required String title,
  required String label,
  String confirmText = 'Xác nhận',
  String initialValue = '',
  bool danger = false,
}) async {
  final controller = TextEditingController(text: initialValue);

  final result = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: Colors.white,
      title: Text(title),
      content: SizedBox(
        width: 420,
        child: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 200,
          decoration: inputDec(label),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Hủy bỏ'),
        ),
        FilledButton(
          style: danger ? dangerButton() : primaryButton(),
          onPressed: () {
            final text = controller.text.trim();
            if (text.isEmpty) return;
            Navigator.pop(dialogContext, text);
          },
          child: Text(confirmText),
        ),
      ],
    ),
  );

  controller.dispose();
  return result;
}

// =====================================================================
// TRẠNG THÁI: LOADING / EMPTY / ERROR
// =====================================================================
class LoadingView extends StatelessWidget {
  const LoadingView({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(48),
        child: CircularProgressIndicator(color: AppColors.ink),
      ),
    );
  }
}

class EmptyView extends StatelessWidget {
  final String message;
  final IconData icon;

  const EmptyView({
    super.key,
    required this.message,
    this.icon = Icons.inbox_outlined,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: AppColors.muted),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class ErrorView extends StatelessWidget {
  final Object error;
  final VoidCallback? onRetry;

  const ErrorView({super.key, required this.error, this.onRetry});

  String get _text {
    final text = error.toString();
    if (text.contains('permission-denied')) {
      return 'Không đủ quyền truy cập dữ liệu. Quyền của bạn có thể đã bị '
          'thay đổi — hãy đăng xuất và đăng nhập lại.';
    }
    if (text.contains('failed-precondition') && text.contains('index')) {
      return 'Firestore cần tạo index cho truy vấn này. '
          'Hãy triển khai firestore.indexes.json (xem hướng dẫn).';
    }
    return 'Không thể tải dữ liệu.\n$text';
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(48),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                size: 48,
                color: AppColors.danger,
              ),
              const SizedBox(height: 12),
              Text(_text, textAlign: TextAlign.center),
              if (onRetry != null) ...[
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Thử lại'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// Dựng StreamBuilder có sẵn Loading / Error
class LiveBuilder<T> extends StatelessWidget {
  final Stream<T> stream;
  final Widget Function(BuildContext context, T data) builder;
  final VoidCallback? onRetry;

  const LiveBuilder({
    super.key,
    required this.stream,
    required this.builder,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<T>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return ErrorView(error: snapshot.error!, onRetry: onRetry);
        }
        if (!snapshot.hasData) {
          return const LoadingView();
        }
        return builder(context, snapshot.data as T);
      },
    );
  }
}

// =====================================================================
// KHUNG TRANG, THẺ, TIÊU ĐỀ
// =====================================================================
class PageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> actions;

  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    subtitle!,
                    style: const TextStyle(color: AppColors.muted),
                  ),
                ),
            ],
          ),
          if (actions.isNotEmpty)
            Wrap(spacing: 10, runSpacing: 10, children: actions),
        ],
      ),
    );
  }
}

class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }
}

class StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final String? hint;

  const StatCard({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
    this.color = AppColors.ink,
    this.hint,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 210),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: Colors.white),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (hint != null)
                  Text(
                    hint!,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Nhãn màu nhỏ (trạng thái, vai trò)
class Pill extends StatelessWidget {
  final String text;
  final Color color;

  const Pill(this.text, {super.key, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

// Ảnh sản phẩm: asset (assets/...) hoặc URL
class ProductThumb extends StatelessWidget {
  final String path;
  final double size;

  const ProductThumb(this.path, {super.key, this.size = 44});

  @override
  Widget build(BuildContext context) {
    final isUrl = path.startsWith('http://') || path.startsWith('https://');

    Widget fallback() => Icon(
          Icons.image_not_supported_outlined,
          size: size * 0.5,
          color: AppColors.muted,
        );

    Widget image;
    if (path.isEmpty) {
      image = fallback();
    } else if (isUrl) {
      image = Image.network(
        path,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stack) => fallback(),
      );
    } else {
      // Ảnh asset của app Customer không có trong Admin Web => hiện biểu tượng
      image = Image.asset(
        path,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stack) => fallback(),
      );
    }

    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Center(child: image),
    );
  }
}

// =====================================================================
// Ô NHẬP / CHỌN
// =====================================================================
class SearchField extends StatelessWidget {
  final String hint;
  final ValueChanged<String> onChanged;
  final double width;

  const SearchField({
    super.key,
    required this.hint,
    required this.onChanged,
    this.width = 300,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: TextField(
        onChanged: onChanged,
        decoration: inputDec(
          hint,
          prefixIcon: const Icon(Icons.search, size: 20),
        ),
      ),
    );
  }
}

class DropdownField<T> extends StatelessWidget {
  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T> onChanged;
  final double width;

  const DropdownField({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.width = 200,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: InputDecorator(
        decoration: inputDec(label),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            value: value,
            isExpanded: true,
            isDense: true,
            items: items,
            onChanged: (v) {
              if (v != null) onChanged(v);
            },
          ),
        ),
      ),
    );
  }
}

// =====================================================================
// BẢNG DỮ LIỆU CÓ PHÂN TRANG
// =====================================================================
class PagedTable<T> extends StatefulWidget {
  final List<T> items;
  final List<DataColumn> columns;
  final DataRow Function(T item) rowBuilder;
  final int pageSize;
  final String emptyMessage;

  const PagedTable({
    super.key,
    required this.items,
    required this.columns,
    required this.rowBuilder,
    this.pageSize = 10,
    this.emptyMessage = 'Không có dữ liệu',
  });

  @override
  State<PagedTable<T>> createState() => _PagedTableState<T>();
}

class _PagedTableState<T> extends State<PagedTable<T>> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final total = widget.items.length;

    if (total == 0) {
      return Panel(child: EmptyView(message: widget.emptyMessage));
    }

    final pageCount = (total / widget.pageSize).ceil();
    if (_page >= pageCount) _page = pageCount - 1;

    final start = _page * widget.pageSize;
    final end = (start + widget.pageSize) > total
        ? total
        : (start + widget.pageSize);
    final slice = widget.items.sublist(start, end);

    return Panel(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 900),
              child: DataTable(
                columns: widget.columns,
                rows: slice.map(widget.rowBuilder).toList(),
                dataRowMinHeight: 56,
                dataRowMaxHeight: 72,
                headingRowHeight: 48,
                columnSpacing: 24,
              ),
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Hiển thị ${start + 1}-$end / $total',
                  style: const TextStyle(color: AppColors.muted),
                ),
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Trang trước',
                      onPressed: _page > 0
                          ? () => setState(() => _page--)
                          : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Text('${_page + 1} / $pageCount'),
                    IconButton(
                      tooltip: 'Trang sau',
                      onPressed: _page < pageCount - 1
                          ? () => setState(() => _page++)
                          : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// =====================================================================
// BIỂU ĐỒ CỘT ĐƠN GIẢN (không cần thư viện ngoài)
// =====================================================================
class BarPoint {
  final String label;
  final double value;

  const BarPoint(this.label, this.value);
}

class SimpleBarChart extends StatelessWidget {
  final List<BarPoint> points;
  final double height;
  final String Function(double value) valueFormatter;

  const SimpleBarChart({
    super.key,
    required this.points,
    this.height = 200,
    this.valueFormatter = _defaultFormatter,
  });

  static String _defaultFormatter(double v) => formatPrice(v);

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) {
      return const SizedBox(
        height: 120,
        child: EmptyView(message: 'Chưa có dữ liệu để vẽ biểu đồ'),
      );
    }

    final maxValue = points.fold<double>(0, (m, p) => p.value > m ? p.value : m);

    return SizedBox(
      height: height + 40,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: points.map((p) {
            final ratio = maxValue <= 0 ? 0.0 : p.value / maxValue;
            final barHeight = p.value <= 0 ? 2.0 : (height * ratio).clamp(2.0, height);

            return Tooltip(
              message: '${p.label}\n${valueFormatter(p.value)}',
              child: Container(
                width: 44,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Container(
                      height: barHeight,
                      decoration: BoxDecoration(
                        color: p.value > 0
                            ? AppColors.ink
                            : AppColors.border,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 28,
                      child: Text(
                        p.label,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 10,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}
