// test/core/errors/login_message_test.dart
//
// 500 من signIn معناها السيرفر وقع، مش بيانات المستخدم غلط. الرسالة العامة
// هي اللي تظهر، ومفيش اتهام بحظر من غير دليل.

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:hesabi_sales_rep/core/errors/user_message.dart';

void main() {
  test('5xx from sign-in shows the generic message', () {
    final AuthException error = AuthException(
      'Database error querying schema',
      statusCode: '500',
    );
    expect(
      loginErrorMessage(error),
      'مش قادرين ندخلك دلوقتي، جرّب تاني أو كلّم الإدارة.',
    );
  });

  test('a real client error keeps the server message', () {
    final AuthException error = AuthException(
      'Invalid login credentials',
      statusCode: '400',
    );
    expect(loginErrorMessage(error), 'Invalid login credentials');
  });
}
