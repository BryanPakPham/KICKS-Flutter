import '../core/format.dart';
import 'models.dart';

// Biến thể có tồn kho <= ngưỡng này được coi là "sắp hết hàng"
const int kLowStockThreshold = 5;

class RevenuePoint {
  final String label;
  final double revenue;
  final int orders;

  const RevenuePoint(this.label, this.revenue, this.orders);
}

class BestSeller {
  final int productId;
  final String name;
  int quantity = 0;
  double revenue = 0;

  BestSeller(this.productId, this.name);
}

// Doanh thu = tổng tiền các đơn ĐÃ GIAO THÀNH CÔNG
double totalRevenue(Iterable<AdminOrder> orders) {
  return orders
      .where((o) => o.status == 'delivered')
      .fold<double>(0, (sum, o) => sum + o.total);
}

// Chuỗi doanh thu theo ngày (monthly=false) hoặc theo tháng (monthly=true).
// Luôn trả về đủ các mốc liên tục từ [from] đến [to], mốc không có đơn = 0.
List<RevenuePoint> revenueSeries(
  List<AdminOrder> orders, {
  required bool monthly,
  required DateTime from,
  required DateTime to,
}) {
  final revenue = <String, double>{};
  final count = <String, int>{};

  for (final o in orders) {
    if (o.status != 'delivered') continue;

    final d = o.revenueDate;
    final key = monthly ? monthKey(d) : dayKey(d);

    revenue[key] = (revenue[key] ?? 0) + o.total;
    count[key] = (count[key] ?? 0) + 1;
  }

  final points = <RevenuePoint>[];

  if (monthly) {
    var cursor = DateTime(from.year, from.month);
    final last = DateTime(to.year, to.month);

    while (!cursor.isAfter(last)) {
      final key = monthKey(cursor);
      points.add(
        RevenuePoint(
          '${cursor.month.toString().padLeft(2, '0')}/${cursor.year}',
          revenue[key] ?? 0,
          count[key] ?? 0,
        ),
      );
      cursor = DateTime(cursor.year, cursor.month + 1);
    }
  } else {
    var cursor = DateTime(from.year, from.month, from.day);
    final last = DateTime(to.year, to.month, to.day);

    while (!cursor.isAfter(last)) {
      final key = dayKey(cursor);
      points.add(
        RevenuePoint(
          '${cursor.day.toString().padLeft(2, '0')}/'
          '${cursor.month.toString().padLeft(2, '0')}',
          revenue[key] ?? 0,
          count[key] ?? 0,
        ),
      );
      cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
    }
  }

  return points;
}

// Sản phẩm bán chạy: tính trên các đơn chưa bị hủy
List<BestSeller> bestSellers(Iterable<AdminOrder> orders) {
  final map = <int, BestSeller>{};

  for (final o in orders) {
    if (o.status == 'cancelled') continue;

    for (final item in o.items) {
      final seller = map.putIfAbsent(
        item.productId,
        () => BestSeller(item.productId, item.name),
      );
      seller.quantity += item.quantity;
      seller.revenue += item.lineTotal;
    }
  }

  final list = map.values.toList();
  list.sort((a, b) => b.quantity.compareTo(a.quantity));
  return list;
}

// Các biến thể sắp hết hàng (kể cả đã hết), ít nhất lên trước
List<AdminVariant> lowStockVariants(List<AdminVariant> variants) {
  final list =
      variants.where((v) => v.stock <= kLowStockThreshold).toList();
  list.sort((a, b) => a.stock.compareTo(b.stock));
  return list;
}
