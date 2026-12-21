// lib/core/local/presentation/offline_banner.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';
import '../../time/company_time.dart';

import '../../network/offline_queue.dart';
import '../../network/operation_queue.dart';
import '../connection_status.dart';

/// Says what the device is holding, in one line above the screen.
///
/// Two things the rep has to know and cannot see otherwise: that the app is
/// working without a network (so nothing is lost, and nothing is on the server
/// yet), and how many operations are still waiting to be sent. When the copy on
/// screen came from the device, it also says how old that copy is.
class OfflineBanner extends StatefulWidget {
  const OfflineBanner({super.key, this.dataSavedAt, this.onTap});

  /// When the data on this screen was last read from the server, if the copy
  /// on screen is the device's.
  final DateTime? dataSavedAt;

  /// Opens the pending-operations screen.
  final VoidCallback? onTap;

  @override
  State<OfflineBanner> createState() => _OfflineBannerState();
}

class _OfflineBannerState extends State<OfflineBanner> {
  OperationQueue? _queue;
  StreamSubscription<void>? _sub;
  int _pending = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final OperationQueue queue = await OfflineQueue.instance();
    if (!mounted) return;
    _queue = queue;
    _sub ??= queue.onChanged.listen((_) => _refresh());
    _refresh();
  }

  void _refresh() {
    if (!mounted) return;
    setState(() => _pending = _queue?.all().length ?? 0);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ConnectionStatus.instance.offline,
      builder: (BuildContext context, bool offline, _) {
        if (!offline && _pending == 0) return const SizedBox.shrink();

        final bool isWarning = offline;
        final Color background =
            isWarning ? AppColors.warningTint : AppColors.successLight;
        final Color foreground =
            isWarning ? AppColors.warningDeep : AppColors.successDark;

        final List<String> parts = <String>[];
        if (offline) {
          parts.add('مفيش نت — البيع والطباعة شغالين');
        }
        if (_pending > 0) {
          parts.add('$_pending عملية على الجهاز مستنية الإرسال');
        }
        final DateTime? savedAt = widget.dataSavedAt;
        if (savedAt != null) {
          parts.add('البيانات آخر تحديث ${DateFormat('HH:mm').format(CompanyTime.of(savedAt))}');
        }

        return Material(
          color: background,
          child: InkWell(
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: <Widget>[
                  Icon(
                    isWarning ? Icons.cloud_off : Icons.cloud_upload_outlined,
                    size: 16,
                    color: foreground,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      parts.join(' · '),
                      style: TextStyle(
                        fontSize: AppFontSize.s12,
                        height: 1.35,
                        color: foreground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (_pending > 0 && widget.onTap != null)
                    Icon(Icons.chevron_left, size: 18, color: foreground),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
