import 'dart:async';

import 'package:http/http.dart' as http;

/// Gives every Supabase request a deadline (FT-058, spec 15.1: reads 10 to
/// 15 s). Without it a dead connection leaves a spinner going forever. A
/// late request fails with [TimeoutException], which the screens already
/// treat as a failed load or save with Try again. Writes get longer because
/// scoring and plan building run on the server.
class TimeoutHttpClient extends http.BaseClient {
  static const readLimit = Duration(seconds: 15);
  static const writeLimit = Duration(seconds: 30);

  final http.Client _inner;
  final Duration _read;
  final Duration _write;

  TimeoutHttpClient([
    http.Client? inner,
    this._read = readLimit,
    this._write = writeLimit,
  ]) : _inner = inner ?? http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final limit = request.method == 'GET' || request.method == 'HEAD'
        ? _read
        : _write;
    return _inner
        .send(request)
        .timeout(
          limit,
          onTimeout: () => throw TimeoutException(
            '${request.method} ${request.url.path} took longer than $limit',
            limit,
          ),
        );
  }

  @override
  void close() => _inner.close();
}
