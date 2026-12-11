import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/functions_api.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repo.dart';

class CouponsPage extends StatefulWidget {
  final AdminRepo repo;

  const CouponsPage({super.key, required this.repo});

  @override
  State<CouponsPage> createState() => _CouponsPageState();
}

class _CouponsPageState extends State<CouponsPage> {
  String _search = '';

  String _valueText(AdminCoupon c) {
    switch (c.discountType) {
      case 'percent':
        final cap = (c.maximumDiscount != null && c.maximumDiscount! > 0)
            ? ' (tối đa ${formatPrice(c.maximumDiscount!)})'
            : '';
        return '${c.discountValue.toStringAsFixed(0)}%$cap';
      case 'fixed':
        return formatPrice(c.discountValue);
      default:
        return 'Miễn phí ship';
    }
  }

  Map<String, dynamic> _payload(AdminCoupon c, {bool? isActive}) {
    return {
      'code': c.code,
      'description': c.description,
      'discountType': c.discountType,
      'discountValue': c.discountValue,
      'minimumOrder': c.minimumOrder,
      'maximumDiscount': c.maximumDiscount,
      'usageLimit': c.usageLimit,
      'startAt': c.startAt?.toUtc().toIso8601String(),
      'expiresAt': c.expiresAt?.toUtc().toIso8601String(),
      'isActive': isActive ?? c.isActive,
    };
  }

  Future<void> _toggle(AdminCoupon c) async {
    final lock = c.isActive;

    final ok = await confirmDialog(
      context,
      title: lock ? 'Khóa mã giảm giá' : 'Mở khóa mã giảm giá',
      message: lock
          ? 'Mã ${c.code} sẽ không thể sử dụng nữa. '
              'Các đơn đã áp dụng mã không bị ảnh hưởng.'
          : 'Mã ${c.code} sẽ được sử dụng lại.',
      confirmText: lock ? 'Khóa mã' : 'Mở khóa',
      danger: lock,
    );
    if (!ok || !mounted) return;

    try {
      await AdminApi.call('upsertCoupon', _payload(c, isActive: !c.isActive));
      if (!mounted) return;
      showSnack(context, lock ? 'Đã khóa mã' : 'Đã mở khóa mã');
    } on AdminException catch (e) {
      if (!mounted) return;
      showSnack(context, e.message, error: true);
    }
  }

  Future<void> _openForm([AdminCoupon? coupon]) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CouponForm(coupon: coupon),
    );

    if (saved == true && mounted) {
      showSnack(context, coupon == null ? 'Đã tạo mã giảm giá' : 'Đã lưu mã giảm giá');
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = widget.repo;

    return LiveBuilder<List<AdminCoupon>>(
      stream: repo.coupons.stream,
      onRetry: repo.coupons.restart,
      builder: (context, coupons) {
        final query = _search.trim().toUpperCase();
        final filtered = coupons
            .where((c) => query.isEmpty || c.code.contains(query))
            .toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageHeader(
              title: 'Mã giảm giá',
              subtitle: '${coupons.length} mã',
              actions: [
                FilledButton.icon(
                  style: primaryButton(),
                  onPressed: () => _openForm(),
                  icon: const Icon(Icons.add),
                  label: const Text('Tạo mã giảm giá'),
                ),
              ],
            ),
            SearchField(
              hint: 'Tìm theo mã',
              onChanged: (v) => setState(() => _search = v),
            ),
            const SizedBox(height: 16),
            PagedTable<AdminCoupon>(
              items: filtered,
              emptyMessage: 'Chưa có mã giảm giá',
              columns: const [
                DataColumn(label: Text('Mã')),
                DataColumn(label: Text('Loại')),
                DataColumn(label: Text('Giá trị')),
                DataColumn(label: Text('Đơn tối thiểu'), numeric: true),
                DataColumn(label: Text('Đã dùng'), numeric: true),
                DataColumn(label: Text('Thời hạn')),
                DataColumn(label: Text('Trạng thái')),
                DataColumn(label: Text('Thao tác')),
              ],
              rowBuilder: (c) {
                Widget status;
                if (!c.isActive) {
                  status = const Pill('Đã khóa', color: AppColors.muted);
                } else if (c.isExpired) {
                  status = const Pill('Hết hạn', color: AppColors.danger);
                } else if (c.isExhausted) {
                  status = const Pill('Hết lượt', color: AppColors.warning);
                } else {
                  status = const Pill('Hoạt động', color: AppColors.success);
                }

                final period = (c.startAt == null && c.expiresAt == null)
                    ? 'Không giới hạn'
                    : '${c.startAt == null ? '...' : formatDate(c.startAt!)}'
                        ' - ${c.expiresAt == null ? '...' : formatDate(c.expiresAt!)}';

                return DataRow(
                  cells: [
                    DataCell(
                      Text(
                        c.code,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    DataCell(Text(AdminCoupon.typeLabel(c.discountType))),
                    DataCell(Text(_valueText(c))),
                    DataCell(Text(formatPrice(c.minimumOrder))),
                    DataCell(
                      Text(
                        c.usageLimit > 0
                            ? '${c.usedCount}/${c.usageLimit}'
                            : '${c.usedCount}/∞',
                      ),
                    ),
                    DataCell(Text(period)),
                    DataCell(status),
                    DataCell(
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'Sửa',
                            onPressed: () => _openForm(c),
                            icon: const Icon(Icons.edit_outlined),
                          ),
                          IconButton(
                            tooltip: c.isActive ? 'Khóa mã' : 'Mở khóa',
                            onPressed: () => _toggle(c),
                            icon: Icon(
                              c.isActive ? Icons.lock_outline : Icons.lock_open,
                              color: c.isActive
                                  ? AppColors.danger
                                  : AppColors.success,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class _CouponForm extends StatefulWidget {
  final AdminCoupon? coupon;

  const _CouponForm({required this.coupon});

  @override
  State<_CouponForm> createState() => _CouponFormState();
}

class _CouponFormState extends State<_CouponForm> {
  late final TextEditingController _code;
  late final TextEditingController _description;
  late final TextEditingController _value;
  late final TextEditingController _min;
  late final TextEditingController _max;
  late final TextEditingController _limit;

  String _type = 'percent';
  DateTime? _start;
  DateTime? _end;
  bool _active = true;

  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.coupon != null;

  @override
  void initState() {
    super.initState();

    final c = widget.coupon;

    _code = TextEditingController(text: c?.code ?? '');
    _description = TextEditingController(text: c?.description ?? '');
    _value = TextEditingController(
      text: c == null || c.discountType == 'freeShipping'
          ? ''
          : c.discountValue.round().toString(),
    );
    _min = TextEditingController(
      text: c == null ? '0' : c.minimumOrder.round().toString(),
    );
    _max = TextEditingController(
      text: (c?.maximumDiscount != null && c!.maximumDiscount! > 0)
          ? c.maximumDiscount!.round().toString()
          : '',
    );
    _limit = TextEditingController(text: '${c?.usageLimit ?? 0}');

    _type = c?.discountType ?? 'percent';
    _start = c?.startAt;
    _end = c?.expiresAt;
    _active = c?.isActive ?? true;
  }

  @override
  void dispose() {
    _code.dispose();
    _description.dispose();
    _value.dispose();
    _min.dispose();
    _max.dispose();
    _limit.dispose();
    super.dispose();
  }

  Future<void> _pickDate(bool isStart) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: (isStart ? _start : _end) ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (picked == null) return;

    setState(() {
      if (isStart) {
        // Bắt đầu từ 00:00
        _start = DateTime(picked.year, picked.month, picked.day);
      } else {
        // Hết hạn vào cuối ngày
        _end = DateTime(picked.year, picked.month, picked.day, 23, 59, 59);
      }
    });
  }

  Future<void> _save() async {
    setState(() => _error = null);

    final code = _code.text.trim().toUpperCase();
    if (!RegExp(r'^[A-Z0-9_-]{3,40}$').hasMatch(code)) {
      setState(() => _error = 'Mã chỉ gồm chữ, số, - _ (3-40 ký tự)');
      return;
    }

    double value = 0;
    if (_type != 'freeShipping') {
      final parsed = double.tryParse(_value.text.trim());
      if (parsed == null || parsed <= 0) {
        setState(() => _error = 'Giá trị giảm phải lớn hơn 0');
        return;
      }
      if (_type == 'percent' && parsed > 100) {
        setState(() => _error = 'Phần trăm giảm tối đa 100');
        return;
      }
      value = parsed;
    }

    final min = double.tryParse(_min.text.trim());
    if (min == null || min < 0) {
      setState(() => _error = 'Đơn tối thiểu phải là số >= 0');
      return;
    }

    final limit = int.tryParse(_limit.text.trim());
    if (limit == null || limit < 0) {
      setState(() => _error = 'Giới hạn lượt dùng phải là số nguyên >= 0');
      return;
    }

    double? max;
    if (_type == 'percent' && _max.text.trim().isNotEmpty) {
      max = double.tryParse(_max.text.trim());
      if (max == null || max < 0) {
        setState(() => _error = 'Mức giảm tối đa không hợp lệ');
        return;
      }
    }

    if (_start != null && _end != null && !_end!.isAfter(_start!)) {
      setState(() => _error = 'Ngày hết hạn phải sau ngày bắt đầu');
      return;
    }

    setState(() => _saving = true);

    try {
      await AdminApi.call('upsertCoupon', {
        'code': code,
        'description': _description.text.trim(),
        'discountType': _type,
        'discountValue': value,
        'minimumOrder': min,
        'maximumDiscount': max,
        'usageLimit': limit,
        'startAt': _start?.toUtc().toIso8601String(),
        'expiresAt': _end?.toUtc().toIso8601String(),
        'isActive': _active,
      });
      if (!mounted) return;
      Navigator.pop(context, true);
    } on AdminException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      title: Text(_isEdit ? 'Sửa mã giảm giá' : 'Tạo mã giảm giá'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              TextField(
                controller: _code,
                enabled: !_isEdit,
                textCapitalization: TextCapitalization.characters,
                decoration: inputDec('Mã giảm giá', hint: 'VD: SUMMER20'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _description,
                decoration: inputDec('Mô tả hiển thị cho khách'),
              ),
              const SizedBox(height: 12),
              DropdownField<String>(
                label: 'Loại giảm giá',
                value: _type,
                width: 560,
                items: const [
                  DropdownMenuItem(
                    value: 'percent',
                    child: Text('Giảm theo phần trăm (%)'),
                  ),
                  DropdownMenuItem(
                    value: 'fixed',
                    child: Text('Giảm số tiền cố định'),
                  ),
                  DropdownMenuItem(
                    value: 'freeShipping',
                    child: Text('Miễn phí vận chuyển'),
                  ),
                ],
                onChanged: (v) => setState(() => _type = v),
              ),
              const SizedBox(height: 12),
              if (_type != 'freeShipping')
                TextField(
                  controller: _value,
                  keyboardType: TextInputType.number,
                  decoration: inputDec(
                    _type == 'percent' ? 'Phần trăm giảm (%)' : 'Số tiền giảm (VND)',
                  ),
                ),
              if (_type == 'percent') ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _max,
                  keyboardType: TextInputType.number,
                  decoration: inputDec(
                    'Giảm tối đa (VND) - để trống nếu không giới hạn',
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _min,
                keyboardType: TextInputType.number,
                decoration: inputDec('Đơn hàng tối thiểu (VND)'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _limit,
                keyboardType: TextInputType.number,
                decoration: inputDec('Giới hạn lượt sử dụng (0 = không giới hạn)'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      onPressed: () => _pickDate(true),
                      child: Text(
                        _start == null
                            ? 'Ngày bắt đầu: không giới hạn'
                            : 'Bắt đầu: ${formatDate(_start!)}',
                      ),
                    ),
                  ),
                  if (_start != null)
                    IconButton(
                      onPressed: () => setState(() => _start = null),
                      icon: const Icon(Icons.close, size: 18),
                    ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      onPressed: () => _pickDate(false),
                      child: Text(
                        _end == null
                            ? 'Hết hạn: không giới hạn'
                            : 'Hết hạn: ${formatDate(_end!)}',
                      ),
                    ),
                  ),
                  if (_end != null)
                    IconButton(
                      onPressed: () => setState(() => _end = null),
                      icon: const Icon(Icons.close, size: 18),
                    ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _active,
                onChanged: (v) => setState(() => _active = v),
                title: const Text('Đang hoạt động'),
              ),
              if (_error != null)
                Text(_error!, style: const TextStyle(color: AppColors.danger)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Hủy bỏ'),
        ),
        FilledButton(
          style: primaryButton(),
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Lưu'),
        ),
      ],
    );
  }
}
