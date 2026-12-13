// test/core/security/login_failure_log_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:hesabi_sales_rep/core/security/login_failure_log.dart';

void main() {
  test('logging never throws, even with no Supabase client', () {
    // Supabase مش مهيّأة في التست: النداء بيفشل جوه، والمهم إنه ما يرميش
    // بره ولا يعطّل رسالة الخطأ اللي المندوب شايفها.
    expect(
      () => logLoginFailure(
        email: 'rep@example.com',
        reason: 'invalid_credentials',
      ),
      returnsNormally,
    );
  });

  group('loginFailureReasonFor', () {
    test('5xx is a server error, not a wrong password', () {
      expect(
        loginFailureReasonFor(
          AuthException('Database error querying schema', statusCode: '500'),
        ),
        'server_error',
      );
    });

    test('a network failure is logged as network', () {
      expect(
        loginFailureReasonFor(AuthException('SocketException: Failed host lookup')),
        'network',
      );
      expect(
        loginFailureReasonFor(AuthException('x', code: 'network_error')),
        'network',
      );
    });

    test('a rejected password keeps its own reason', () {
      expect(
        loginFailureReasonFor(
          AuthException('Invalid login credentials', statusCode: '400'),
        ),
        'invalid_credentials',
      );
      expect(
        loginFailureReasonFor(
          AuthException('over_email_send_rate_limit', code: 'over_email_send_rate_limit'),
        ),
        'over_email_send_rate_limit',
      );
    });
  });
}
