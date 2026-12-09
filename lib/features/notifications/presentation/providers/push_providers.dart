// lib/features/notifications/presentation/providers/push_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/push/push_service.dart';

/// The push service, wired to the app's Supabase client.
final Provider<PushService> pushServiceProvider = Provider<PushService>((ref) {
  SupabaseClient? client;
  try {
    client = Supabase.instance.client;
  } on Object {
    client = null;
  }
  return PushService(client);
});

/// Where the notification permission stands on this phone.
enum PushState { idle, working, enabled, denied, failed }

class PushStatus {
  const PushStatus(this.state, {this.message});

  final PushState state;
  final String? message;

  bool get isEnabled => state == PushState.enabled;
  bool get isBusy => state == PushState.working;
}

/// Drives the "turn on notifications" card.
class PushController extends Notifier<PushStatus> {
  @override
  PushStatus build() {
    // The permission may already be granted from a previous run; check
    // without prompting so the card does not come back every time.
    Future<void>.microtask(_restoreRegistration);
    return const PushStatus(PushState.idle);
  }

  /// Re-registers the phone when it already allows notifications.
  Future<void> _restoreRegistration() async {
    final PushService service = ref.read(pushServiceProvider);
    if (await service.currentPermission() != PushPermission.granted) return;

    final String? token = await service.token();
    if (token == null || token.isEmpty) return;

    if (await service.registerToken(token)) {
      state = const PushStatus(PushState.enabled);
    }
  }

  Future<void> enable() async {
    if (state.isBusy || state.isEnabled) return;

    final PushService service = ref.read(pushServiceProvider);
    state = const PushStatus(PushState.working);

    final PushPermission permission = await service.requestPermission();
    if (permission == PushPermission.denied) {
      state = const PushStatus(PushState.denied);
      return;
    }
    if (permission == PushPermission.notAsked) {
      state = const PushStatus(
        PushState.failed,
        message: 'مقدرناش نطلب إذن الإشعارات.',
      );
      return;
    }

    final String? token = await service.token();
    if (token == null || token.isEmpty) {
      state = const PushStatus(
        PushState.failed,
        message: 'الإذن اتقبل بس مفيش توكن — جرّب تاني.',
      );
      return;
    }

    final bool saved = await service.registerToken(token);
    if (!saved) {
      state = const PushStatus(
        PushState.failed,
        message: 'الإذن اتقبل بس مقدرناش نسجّل الجهاز على السيرفر.',
      );
      return;
    }

    state = const PushStatus(PushState.enabled);
  }
}

final NotifierProvider<PushController, PushStatus> pushStatusProvider =
    NotifierProvider<PushController, PushStatus>(PushController.new);
