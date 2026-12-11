import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repo.dart';

// Nhật ký hoạt động quản trị - chỉ Super Admin đọc được (Security Rules)
class AuditPage extends StatefulWidget {
  final AdminRepo repo;

  const AuditPage({super.key, required this.repo});

  @override
  State<AuditPage> createState() => _AuditPageState();
}

class _AuditPageState extends State<AuditPage> {
  late Stream<List<AuditLogEntry>> _stream = widget.repo.auditLogs();
  String _search = '';

  String _summary(dynamic v) {
    if (v == null) return '-';
    try {
      return const JsonEncoder().convert(v);
    } catch (_) {
      return v.toString();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PageHeader(
          title: 'Nhật ký hoạt động quản trị',
          subtitle: '300 thao tác gần nhất (cấp quyền, sản phẩm, tồn kho, đơn hàng...)',
        ),
        SearchField(
          hint: 'Tìm theo email, hành động, đối tượng',
          onChanged: (v) => setState(() => _search = v),
        ),
        const SizedBox(height: 16),
        LiveBuilder<List<AuditLogEntry>>(
          stream: _stream,
          onRetry: () => setState(() => _stream = widget.repo.auditLogs()),
          builder: (context, logs) {
            final q = _search.trim().toLowerCase();
            final filtered = logs.where((l) {
              if (q.isEmpty) return true;
              return l.actorEmail.toLowerCase().contains(q) ||
                  l.action.toLowerCase().contains(q) ||
                  AuditLogEntry.actionLabel(l.action).toLowerCase().contains(q) ||
                  l.targetId.toLowerCase().contains(q);
            }).toList();

            return PagedTable<AuditLogEntry>(
              items: filtered,
              pageSize: 15,
              emptyMessage: 'Chưa có hoạt động nào',
              columns: const [
                DataColumn(label: Text('Thời gian')),
                DataColumn(label: Text('Người thực hiện')),
                DataColumn(label: Text('Hành động')),
                DataColumn(label: Text('Đối tượng')),
                DataColumn(label: Text('Thay đổi')),
              ],
              rowBuilder: (l) {
                return DataRow(
                  cells: [
                    DataCell(
                      Text(
                        l.createdAt == null ? '-' : formatDateTime(l.createdAt!),
                      ),
                    ),
                    DataCell(
                      Text(
                        l.actorEmail.isEmpty ? l.actorUid : l.actorEmail,
                      ),
                    ),
                    DataCell(Text(AuditLogEntry.actionLabel(l.action))),
                    DataCell(Text('${l.targetType}: ${l.targetId}')),
                    DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 360),
                        child: Tooltip(
                          message:
                              'Trước: ${_summary(l.oldValue)}\nSau: ${_summary(l.newValue)}',
                          child: Text(
                            '${_summary(l.oldValue)} → ${_summary(l.newValue)}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ],
    );
  }
}
