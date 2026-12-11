import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/functions_api.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repo.dart';
import '../auth/session.dart';

// Quản lý nhân sự - CHỈ Super Admin.
// Mọi thao tác cấp / thu hồi quyền đi qua Cloud Functions
// (grantAdmin, revokeAdmin, setStaffActive, lookupUserByEmail),
// nơi quyền Super Admin được kiểm tra lại ở máy chủ.
class StaffPage extends StatefulWidget {
  final AdminRepo repo;
  final StaffSession session;

  const StaffPage({super.key, required this.repo, required this.session});

  @override
  State<StaffPage> createState() => _StaffPageState();
}

class _StaffPageState extends State<StaffPage> {
  final TextEditingController _email = TextEditingController();

  bool _searching = false;
  bool _busy = false;
  Map<String, dynamic>? _found; // kết quả tra cứu email
  String? _searchError;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    final email = _email.text.trim();
    if (email.isEmpty) return;

    setState(() {
      _searching = true;
      _found = null;
      _searchError = null;
    });

    try {
      final result = await AdminApi.call('lookupUserByEmail', {'email': email});
      if (!mounted) return;
      setState(() {
        _searching = false;
        if (result['found'] == true) {
          _found = result;
        } else {
          _searchError = 'Không tìm thấy tài khoản với email này. '
              'Khách hàng cần đăng ký trong ứng dụng trước.';
        }
      });
    } on AdminException catch (e) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _searchError = e.message;
      });
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);

    try {
      await action();
    } on AdminException catch (e) {
      if (!mounted) return;
      showSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _grant(String email) async {
    final ok = await confirmDialog(
      context,
      title: 'Cấp quyền Admin',
      message: 'Cấp quyền Admin cho $email?\n\n'
          'Người này sẽ truy cập được trang quản trị (sản phẩm, kho, đơn hàng, '
          'khách hàng, mã giảm giá, thống kê). Họ cần đăng nhập lại để nhận quyền.',
      confirmText: 'Cấp quyền',
    );
    if (!ok || !mounted) return;

    await _run(() async {
      final r = await AdminApi.call('grantAdmin', {'email': email});
      if (!mounted) return;
      showSnack(
        context,
        r['alreadyAdmin'] == true
            ? 'Tài khoản này đã là Admin'
            : 'Đã cấp quyền Admin. Người dùng cần đăng nhập lại.',
      );
      setState(() => _found = null);
      _email.clear();
    });
  }

  Future<void> _revoke(AdminUser u) async {
    final ok = await confirmDialog(
      context,
      title: 'Thu hồi quyền Admin',
      message: 'Thu hồi quyền Admin của ${u.email}?\n'
          'Tài khoản sẽ trở về Khách hàng và mất quyền truy cập ngay.',
      confirmText: 'Thu hồi',
      danger: true,
    );
    if (!ok || !mounted) return;

    await _run(() async {
      await AdminApi.call('revokeAdmin', {'uid': u.uid});
      if (!mounted) return;
      showSnack(context, 'Đã thu hồi quyền Admin');
    });
  }

  Future<void> _setActive(AdminUser u, bool active) async {
    final ok = await confirmDialog(
      context,
      title: active ? 'Mở khóa Admin' : 'Tạm khóa Admin',
      message: active
          ? 'Cho phép ${u.email} hoạt động quản trị trở lại?'
          : 'Tạm khóa quyền quản trị của ${u.email}? '
              'Quyền Admin vẫn được giữ, có thể mở khóa sau.',
      confirmText: active ? 'Mở khóa' : 'Tạm khóa',
      danger: !active,
    );
    if (!ok || !mounted) return;

    await _run(() async {
      await AdminApi.call('setStaffActive', {'uid': u.uid, 'active': active});
      if (!mounted) return;
      showSnack(context, active ? 'Đã mở khóa' : 'Đã tạm khóa');
    });
  }

  Widget _searchCard() {
    final found = _found;

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Cấp quyền Admin',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          const Text(
            'Nhập email của tài khoản khách hàng đã đăng ký để cấp quyền.',
            style: TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              SizedBox(
                width: 380,
                child: TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  onSubmitted: (_) => _lookup(),
                  decoration: inputDec(
                    'Email tài khoản',
                    prefixIcon: const Icon(Icons.mail_outline, size: 20),
                  ),
                ),
              ),
              FilledButton.icon(
                style: primaryButton(),
                onPressed: _searching ? null : _lookup,
                icon: const Icon(Icons.search),
                label: const Text('Tìm tài khoản'),
              ),
            ],
          ),
          if (_searching)
            const Padding(
              padding: EdgeInsets.only(top: 16),
              child: LinearProgressIndicator(color: AppColors.ink),
            ),
          if (_searchError != null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(
                _searchError!,
                style: const TextStyle(color: AppColors.danger),
              ),
            ),
          if (found != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (found['displayName'] as String?)?.isNotEmpty == true
                              ? found['displayName'] as String
                              : (found['email'] as String? ?? ''),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(found['email'] as String? ?? ''),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Text('Vai trò hiện tại: '),
                            Pill(
                              AdminUser.roleLabel(
                                found['role'] as String? ?? 'customer',
                              ),
                              color: found['role'] == 'customer'
                                  ? AppColors.muted
                                  : AppColors.info,
                            ),
                            if (found['disabled'] == true) ...[
                              const SizedBox(width: 8),
                              const Pill(
                                'Tài khoản bị vô hiệu hóa',
                                color: AppColors.danger,
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (found['role'] == 'customer' || found['role'] == null)
                    FilledButton(
                      style: primaryButton(),
                      onPressed: _busy || found['disabled'] == true
                          ? null
                          : () => _grant(found['email'] as String),
                      child: const Text('Cấp quyền Admin'),
                    )
                  else
                    const Text(
                      'Không cần cấp quyền',
                      style: TextStyle(color: AppColors.muted),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = widget.repo;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PageHeader(
          title: 'Quản lý nhân sự',
          subtitle: 'Cấp, thu hồi và khóa quyền Admin (chỉ Super Admin)',
        ),
        _searchCard(),
        const SizedBox(height: 24),
        const Text(
          'Danh sách quản trị viên',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        LiveBuilder<List<AdminUser>>(
          stream: repo.users.stream,
          onRetry: repo.users.restart,
          builder: (context, users) {
            final staff = users.where((u) => u.isStaff).toList()
              ..sort((a, b) {
                // Super Admin lên đầu
                if (a.role != b.role) {
                  return a.role == 'super_admin' ? -1 : 1;
                }
                return a.email.compareTo(b.email);
              });

            return PagedTable<AdminUser>(
              items: staff,
              emptyMessage: 'Chưa có quản trị viên nào',
              columns: const [
                DataColumn(label: Text('Họ tên')),
                DataColumn(label: Text('Email')),
                DataColumn(label: Text('Vai trò')),
                DataColumn(label: Text('Trạng thái')),
                DataColumn(label: Text('Thao tác')),
              ],
              rowBuilder: (u) {
                final isSelf = u.uid == widget.session.user.uid;
                final isSuper = u.role == 'super_admin';

                return DataRow(
                  cells: [
                    DataCell(Text(u.fullName.isEmpty ? '-' : u.fullName)),
                    DataCell(Text(u.email)),
                    DataCell(
                      Pill(
                        AdminUser.roleLabel(u.role),
                        color: isSuper ? AppColors.warning : AppColors.info,
                      ),
                    ),
                    DataCell(
                      u.isActive
                          ? const Pill('Hoạt động', color: AppColors.success)
                          : const Pill('Tạm khóa', color: AppColors.danger),
                    ),
                    DataCell(
                      (isSelf || isSuper)
                          // Không cho tự thao tác hoặc đụng vào Super Admin
                          ? Text(
                              isSelf ? 'Tài khoản của bạn' : 'Được bảo vệ',
                              style: const TextStyle(color: AppColors.muted),
                            )
                          : Row(
                              children: [
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _setActive(u, !u.isActive),
                                  child: Text(
                                    u.isActive ? 'Tạm khóa' : 'Mở khóa',
                                  ),
                                ),
                                TextButton(
                                  onPressed: _busy ? null : () => _revoke(u),
                                  child: const Text(
                                    'Thu hồi quyền',
                                    style: TextStyle(color: AppColors.danger),
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ],
                );
              },
            );
          },
        ),
        const SizedBox(height: 12),
        Text(
          'Lưu ý: người được cấp hoặc bị thu hồi quyền cần đăng nhập lại. '
          'Thu hồi quyền có hiệu lực ngay với Cloud Functions và Firestore Rules.'
          ' (${formatDate(DateTime.now())})',
          style: const TextStyle(color: AppColors.muted, fontSize: 12),
        ),
      ],
    );
  }
}
