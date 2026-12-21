// lib/features/pos/presentation/widgets/pos_camera_error_view.dart

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../core/theme/app_font_size.dart';

/// اللي بيتعرض مكان الكاميرا لما تبقى مش متاحة.
///
/// قبل كده كانت الشاشة بتفضل سودا ساكتة على أي جهاز من غير كاميرا أو إذن
/// مرفوض (تقرير طارق على build 567): المندوب مش بيفرّق بين «الجهاز واقف» و
/// «مفيش كاميرا». الرسالة هنا بتفرّق بين الحالتين، والإدخال اليدوي بيفضل
/// شغال بره الشاشة دي في الحالتين.
class PosCameraErrorView extends StatelessWidget {
  const PosCameraErrorView({super.key, required this.code});

  final MobileScannerErrorCode code;

  bool get _denied => code == MobileScannerErrorCode.permissionDenied;

  @override
  Widget build(BuildContext context) {
    final String title =
        _denied ? 'إذن الكاميرا مقفول' : 'مفيش كاميرا متاحة على الجهاز';
    final String body = _denied
        ? 'افتح إذن الكاميرا من إعدادات الجهاز، أو استخدم الإدخال اليدوي تحت.'
        : 'الجهاز ده مش بيدعم الكاميرا أو الكاميرا مشغولة. استخدم الإدخال اليدوي تحت — شغال عادي.';
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              _denied ? Icons.no_photography_outlined : Icons.videocam_off_outlined,
              color: Colors.white70,
              size: 44,
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: AppFontSize.s15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: AppFontSize.s13,
                height: 1.5,
              ),
            ),
            if (_denied && !kIsWeb) ...<Widget>[
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: () => openAppSettings(),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white54),
                ),
                icon: const Icon(Icons.settings, size: 18),
                label: const Text('افتح الإعدادات'),
              ),
            ],
          ],
          ),
        ),
      ),
    );
  }
}
