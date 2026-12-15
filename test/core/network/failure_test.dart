import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide ErrorCode;
import 'package:upprism/core/network/error_catalogue.dart';
import 'package:upprism/core/network/failure.dart';
import 'package:upprism/core/network/timeout_client.dart';

void main() {
  group('errorCodeFor (FT-058)', () {
    test('no network and timeouts are G-08', () {
      for (final e in [
        TimeoutException('slow'),
        const SocketException('down'),
        http.ClientException('dns'),
        AuthRetryableFetchException(),
      ]) {
        expect(errorCodeFor(e), ErrorCatalogue.g08, reason: '$e');
      }
    });

    test('Postgrest codes map to the general codes', () {
      PostgrestException p(String code) =>
          PostgrestException(message: 'x', code: code);
      expect(errorCodeFor(p('PGRST301')), ErrorCatalogue.g02);
      expect(errorCodeFor(p('42501')), ErrorCatalogue.g03);
      expect(errorCodeFor(p('PGRST116')), ErrorCatalogue.g04);
      expect(errorCodeFor(p('23505')), ErrorCatalogue.g05);
      expect(errorCodeFor(p('503')), ErrorCatalogue.g07);
    });

    test('unknown errors use the screen fallback, then G-07', () {
      expect(errorCodeFor(Exception('?')), ErrorCatalogue.g07);
      expect(
        errorCodeFor(Exception('?'), fallback: ErrorCatalogue.c04),
        ErrorCatalogue.c04,
      );
    });
  });

  test('every shown code has a recovery, and every area is covered', () {
    final areas = <ErrorArea>{};
    for (final e in ErrorCatalogue.all) {
      areas.add(e.area);
      if (e.isVisible) expect(e.recovery, isNotNull, reason: e.code);
    }
    expect(areas, ErrorArea.values.toSet());
    expect(ErrorCatalogue.g08.recovery, Recovery.retry);
    expect(ErrorCatalogue.g02.recovery, Recovery.signIn);
    expect(ErrorCatalogue.g04.recovery, Recovery.goBack);
    expect(ErrorCatalogue.g06.recovery, Recovery.wait);
    expect(ErrorCatalogue.q06.recovery, Recovery.none);
  });

  test('a request past its deadline fails instead of hanging', () async {
    final never = MockClient((_) => Completer<http.Response>().future);
    final client = TimeoutHttpClient(
      never,
      const Duration(milliseconds: 50),
      const Duration(milliseconds: 50),
    );
    await expectLater(
      client.get(Uri.parse('https://example.test/rest/v1/x')),
      throwsA(isA<TimeoutException>()),
    );
  });
}
