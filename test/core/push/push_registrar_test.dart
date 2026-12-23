// تسجيل التوكن تلقائي بعد الدخول ومسحه عند الخروج.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:hesabi_sales_rep/core/push/push_registrar.dart';
import 'package:hesabi_sales_rep/core/push/push_service.dart';

class _FakePush implements PushRegistration {
  _FakePush();

  PushPermission permission = PushPermission.granted;
  String? tokenValue = 'tok-1';
  bool initialised = true;

  int registerCalls = 0;
  int unregisterCalls = 0;
  final List<String> registered = <String>[];
  final StreamController<String> refresh = StreamController<String>.broadcast();

  /// الـSink بيتقفل مع الاختبار — تركه مفتوح بيخلّي `flutter analyze` يحذّر
  /// (close_sinks) وبيسرّب مؤقتات في الاختبارات الطويلة.
  Future<void> dispose() => refresh.close();

  @override
  Future<bool> ensureInitialised() async => initialised;

  @override
  Future<PushPermission> currentPermission() async => permission;

  @override
  Future<String?> token() async => tokenValue;

  @override
  Future<bool> registerToken(String token) async {
    registerCalls++;
    registered.add(token);
    return true;
  }

  @override
  Future<void> unregisterToken() async {
    unregisterCalls++;
  }

  @override
  Stream<String> get tokenRefreshes => refresh.stream;
}

void main() {
  late StreamController<AuthState> auth;
  late _FakePush push;
  late PushRegistrar registrar;

  setUp(() {
    auth = StreamController<AuthState>.broadcast();
    push = _FakePush();
    registrar = PushRegistrar(push, auth.stream)..start();
  });

  tearDown(() async {
    await registrar.dispose();
    await auth.close();
  });

  test('الدخول بيسجل التوكن لوحده', () async {
    auth.add(const AuthState(AuthChangeEvent.signedIn, null));
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(push.registered, <String>['tok-1']);
  });

  test('فتح التطبيق بجلسة محفوظة بيسجل كمان', () async {
    auth.add(const AuthState(AuthChangeEvent.initialSession, null));
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(push.registered, <String>['tok-1']);
  });

  test('الخروج بيمسح التوكن', () async {
    auth.add(const AuthState(AuthChangeEvent.signedOut, null));
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(push.unregisterCalls, 1);
    expect(push.registered, isEmpty);
  });

  test('ما بيطلبش إذن: الإذن غير الممنوح ما بيسجلش', () async {
    push.permission = PushPermission.notAsked;
    auth.add(const AuthState(AuthChangeEvent.signedIn, null));
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(push.registerCalls, 0);
  });

  test('تغيير التوكن من Firebase بيعيد التسجيل', () async {
    auth.add(const AuthState(AuthChangeEvent.signedIn, null));
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    push.refresh.add('tok-2');
    await Future<void>.delayed(Duration.zero);
    expect(push.registered, <String>['tok-1', 'tok-2']);
  });
}
