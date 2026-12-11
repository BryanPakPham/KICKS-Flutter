import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/repo.dart';
import '../audit/audit_page.dart';
import '../auth/session.dart';
import '../categories/categories_page.dart';
import '../coupons/coupons_page.dart';
import '../customers/customers_page.dart';
import '../dashboard/dashboard_page.dart';
import '../inventory/inventory_page.dart';
import '../orders/orders_page.dart';
import '../products/products_page.dart';
import '../reports/reports_page.dart';
import '../staff/staff_page.dart';

class _NavItem {
  final String label;
  final IconData icon;
  final bool superAdminOnly;

  const _NavItem(this.label, this.icon, {this.superAdminOnly = false});
}

const List<_NavItem> _allItems = [
  _NavItem('Tổng quan', Icons.dashboard_outlined),
  _NavItem('Sản phẩm', Icons.checkroom_outlined),
  _NavItem('Danh mục', Icons.category_outlined),
  _NavItem('Tồn kho', Icons.inventory_2_outlined),
  _NavItem('Đơn hàng', Icons.receipt_long_outlined),
  _NavItem('Khách hàng', Icons.people_outline),
  _NavItem('Mã giảm giá', Icons.local_offer_outlined),
  _NavItem('Báo cáo', Icons.bar_chart_outlined),
  _NavItem('Nhân sự', Icons.admin_panel_settings_outlined, superAdminOnly: true),
  _NavItem('Nhật ký', Icons.history, superAdminOnly: true),
];

class AdminShell extends StatefulWidget {
  final StaffSession session;

  const AdminShell({super.key, required this.session});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  final AdminRepo _repo = AdminRepo();

  // Chỉ mục trong danh sách _allItems
  int _index = 0;

  List<int> get _visible {
    final result = <int>[];
    for (var i = 0; i < _allItems.length; i++) {
      if (_allItems[i].superAdminOnly && !widget.session.isSuperAdmin) {
        continue;
      }
      result.add(i);
    }
    return result;
  }

  @override
  void dispose() {
    _repo.dispose();
    super.dispose();
  }

  Widget _page() {
    switch (_index) {
      case 0:
        return DashboardPage(repo: _repo);
      case 1:
        return ProductsPage(repo: _repo);
      case 2:
        return CategoriesPage(repo: _repo);
      case 3:
        return InventoryPage(repo: _repo);
      case 4:
        return OrdersPage(repo: _repo);
      case 5:
        return CustomersPage(repo: _repo);
      case 6:
        return CouponsPage(repo: _repo);
      case 7:
        return ReportsPage(repo: _repo);
      case 8:
        // Giao diện chỉ để ẩn/hiện; Cloud Functions vẫn kiểm tra quyền thật
        return widget.session.isSuperAdmin
            ? StaffPage(repo: _repo, session: widget.session)
            : const EmptyView(message: 'Chỉ Super Admin được truy cập');
      case 9:
        return widget.session.isSuperAdmin
            ? AuditPage(repo: _repo)
            : const EmptyView(message: 'Chỉ Super Admin được truy cập');
      default:
        return const SizedBox.shrink();
    }
  }

  Future<void> _logout() async {
    final ok = await confirmDialog(
      context,
      title: 'Đăng xuất',
      message: 'Bạn có chắc muốn đăng xuất khỏi trang quản trị?',
      confirmText: 'Đăng xuất',
    );
    if (ok) await FirebaseAuth.instance.signOut();
  }

  void _select(int index, {bool closeDrawer = false}) {
    setState(() => _index = index);
    if (closeDrawer) Navigator.of(context).pop();
  }

  Widget _sidebar({bool inDrawer = false}) {
    return Container(
      width: 250,
      color: AppColors.ink,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 28, 24, 24),
              child: Text(
                'KICKS',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 6,
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: _visible.map((i) {
                  final item = _allItems[i];
                  final selected = i == _index;

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Material(
                      color: selected
                          ? Colors.white
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => _select(i, closeDrawer: inDrawer),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                item.icon,
                                size: 20,
                                color: selected
                                    ? AppColors.ink
                                    : Colors.white70,
                              ),
                              const SizedBox(width: 12),
                              Text(
                                item.label,
                                style: TextStyle(
                                  color: selected
                                      ? AppColors.ink
                                      : Colors.white70,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                widget.session.roleLabel.toUpperCase(),
                style: const TextStyle(
                  color: Colors.white38,
                  fontSize: 11,
                  letterSpacing: 2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header({required bool wide}) {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          if (!wide)
            Builder(
              builder: (context) => IconButton(
                onPressed: () => Scaffold.of(context).openDrawer(),
                icon: const Icon(Icons.menu),
              ),
            ),
          Text(
            _allItems[_index].label,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const Spacer(),
          Pill(
            widget.session.roleLabel,
            color: widget.session.isSuperAdmin
                ? AppColors.warning
                : AppColors.info,
          ),
          const SizedBox(width: 12),
          if (wide)
            Text(
              widget.session.displayName,
              style: const TextStyle(color: AppColors.muted),
            ),
          IconButton(
            tooltip: 'Đăng xuất',
            onPressed: _logout,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
    );
  }

  Widget _content() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1400),
          // key để trang tự khởi tạo lại khi đổi mục
          child: KeyedSubtree(
            key: ValueKey(_index),
            child: _page(),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 1000;

        if (wide) {
          return Scaffold(
            body: Row(
              children: [
                _sidebar(),
                Expanded(
                  child: Column(
                    children: [
                      _header(wide: true),
                      Expanded(child: _content()),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        // Tablet / màn hình hẹp: sidebar thành Drawer
        return Scaffold(
          drawer: Drawer(
            backgroundColor: AppColors.ink,
            child: _sidebar(inDrawer: true),
          ),
          body: Column(
            children: [
              _header(wide: false),
              Expanded(child: _content()),
            ],
          ),
        );
      },
    );
  }
}
