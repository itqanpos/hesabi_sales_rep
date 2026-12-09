// lib/features/shifts/presentation/pages/shifts_page.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/network/offline_queue.dart';
import '../../data/shifts_repository.dart';
import '../../domain/shift_models.dart';
import '../shift_sheets.dart';

/// شاشة الوردية: ورديتك دلوقتي، افتحها أو اقفلها بمعدود وفرق، وآخر الورديات
/// بالمتوقع والمعدود والفرق.
class ShiftsPage extends StatefulWidget {
  const ShiftsPage({super.key, required this.companyId});

  final String companyId;

  @override
  State<ShiftsPage> createState() => _ShiftsPageState();
}

class _ShiftsPageState extends State<ShiftsPage> {
  final ShiftsRepository _repo = ShiftsRepository(Supabase.instance.client);

  bool _loading = true;
  String? _error;
  Shift? _current;
  List<Shift> _history = const <Shift>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final String? userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) {
      setState(() {
        _loading = false;
        _error = 'لازم تسجل دخول من جديد.';
      });
      return;
    }

    if (mounted) setState(() => _error = null);
    try {
      final Shift? current = await _repo.currentOpenShift(
        companyId: widget.companyId,
        userId: userId,
      );
      final List<Shift> history = await _repo.recentShifts(
        companyId: widget.companyId,
        userId: userId,
      );
      if (!mounted) return;
      setState(() {
        _current = current;
        _history = history;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$error';
      });
    }
  }

  Future<void> _openShift() async {
    final Shift? opened =
        await showOpenShiftSheet(context, companyId: widget.companyId);
    if (opened == null || !mounted) return;
    unawaited(OfflineQueue.flush());
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'اتفتحت الوردية برصيد افتتاحي '
          '${opened.openingFloat.toStringAsFixed(2)} ج.م.',
        ),
      ),
    );
  }

  Future<void> _closeShift() async {
    final Shift? current = _current;
    if (current == null) return;
    final Shift? closed = await showCloseShiftSheet(context, shift: current);
    if (closed == null || !mounted) return;
    unawaited(OfflineQueue.flush());
    await showShiftResultDialog(context, closed);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الوردية والخزنة')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: <Widget>[
                  if (_error != null) ...<Widget>[
                    _ErrorBox(message: _error!, onRetry: _load),
                    const SizedBox(height: 16),
                  ],
                  _currentShiftCard(),
                  const SizedBox(height: 24),
                  const Text(
                    'آخر الورديات',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  if (_history.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        'مفيش ورديات مسجلة لسه.',
                        style: TextStyle(color: Color(0xFF6B7280)),
                      ),
                    )
                  else
                    for (final Shift shift in _history) _historyTile(shift),
                ],
              ),
      ),
    );
  }

  Widget _currentShiftCard() {
    final Shift? current = _current;
    final bool open = current != null;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: open ? const Color(0xFFE8F5F1) : const Color(0xFFFDECEC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: open ? const Color(0xFF0F7B6C) : const Color(0xFFB91C1C),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                open ? Icons.lock_open : Icons.lock_outline,
                color: open ? const Color(0xFF0F7B6C) : const Color(0xFFB91C1C),
              ),
              const SizedBox(width: 8),
              Text(
                open ? 'ورديتك مفتوحة' : 'مفيش وردية مفتوحة',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color:
                      open ? const Color(0xFF0F7B6C) : const Color(0xFFB91C1C),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (current != null) ...<Widget>[
            Text(
              'اتفتحت ${_dateLabel(current.businessDate ?? current.openedAt)} '
              'الساعة ${_timeLabel(current.openedAt)}',
              style: const TextStyle(fontSize: 13.5),
            ),
            const SizedBox(height: 4),
            Text(
              'الرصيد الافتتاحي: ${current.openingFloat.toStringAsFixed(2)} ج.م',
              style: const TextStyle(fontSize: 13.5),
            ),
            if (current.isFromPreviousDay) ...<Widget>[
              const SizedBox(height: 8),
              const Text(
                'الوردية دي من يوم سابق. لازم تتقفل بمعدود وفرق قبل أي حركة كاش النهاردة.',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFB45309),
                ),
              ),
            ],
          ] else
            const Text(
              'قبل أي بيع نقدي أو تحصيل كاش، افتح ورديتك وحدد الرصيد الافتتاحي.',
              style: TextStyle(fontSize: 13.5),
            ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              onPressed: open ? _closeShift : _openShift,
              icon: Icon(open ? Icons.lock : Icons.lock_open),
              label: Text(open ? 'اقفل الوردية' : 'افتح وردية'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _historyTile(Shift shift) {
    final bool open = shift.isOpen;
    final double? expected = shift.expectedClosingBalance;
    final double? counted = shift.countedCash;
    final double? variance = shift.variance;

    final String subtitle = <String>[
      'افتتاحي ${shift.openingFloat.toStringAsFixed(2)}',
      if (expected != null) 'متوقع ${expected.toStringAsFixed(2)}',
      if (counted != null) 'معدود ${counted.toStringAsFixed(2)}',
    ].join(' • ');

    final Color varianceColor = variance == null || variance.abs() < 0.005
        ? const Color(0xFF0F7B6C)
        : (variance > 0 ? const Color(0xFF1D4ED8) : const Color(0xFFB91C1C));

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(
          '${_dateLabel(shift.businessDate ?? shift.openedAt)} — '
          '${_timeLabel(shift.openedAt)}',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12.5)),
        trailing: open
            ? const Chip(
                label: Text('مفتوحة', style: TextStyle(fontSize: 11)),
              )
            : (variance == null
                ? null
                : Text(
                    '${variance >= 0 ? '+' : ''}${variance.toStringAsFixed(2)}',
                    style: TextStyle(
                      color: varianceColor,
                      fontWeight: FontWeight.w800,
                    ),
                  )),
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFDECEC),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(message, style: const TextStyle(fontSize: 13)),
          const SizedBox(height: 8),
          TextButton(onPressed: onRetry, child: const Text('إعادة المحاولة')),
        ],
      ),
    );
  }
}

String _dateLabel(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

String _timeLabel(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
