import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' hide ErrorCode;

import 'error_catalogue.dart';

/// What the screen offers after a failure (FT-058).
enum Recovery {
  /// Try again (button or tap).
  retry,

  /// Back to sign-in.
  signIn,

  /// Leave for a safe screen.
  goBack,

  /// Wait before trying again (rate limits).
  wait,

  /// Fix what was entered.
  fix,

  /// Nothing to do: the server finishes it, or nothing is shown.
  none,
}

extension ErrorRecovery on ErrorCode {
  /// The recovery for each documented code (Security & Access v2 §4).
  Recovery get recovery => switch (code) {
    'A-01' || 'A-03' || 'A-04' || 'C-01' || 'C-02' || 'C-03' => Recovery.fix,
    'Q-01' || 'G-01' => Recovery.fix,
    'A-02' || 'A-08' => Recovery.retry,
    'A-07' || 'G-02' => Recovery.signIn,
    'A-09' || 'G-06' => Recovery.wait,
    'Q-04' || 'Q-08' || 'R-06' || 'P-01' || 'G-03' || 'G-04' => Recovery.goBack,
    'A-05' || 'C-05' || 'Q-06' || 'Q-07' || 'R-03' || 'R-04' => Recovery.none,
    'R-02' || 'R-05' || 'P-03' || 'P-05' => Recovery.none,
    _ => Recovery.retry,
  };
}

/// The documented code for anything a Supabase call can throw. Network
/// failures and timeouts are G-08; anything unknown falls back to
/// [fallback] (the screen's own save or load failure), then G-07.
ErrorCode errorCodeFor(Object error, {ErrorCode? fallback}) {
  if (isConnectionFailure(error)) return ErrorCatalogue.g08;
  if (error is PostgrestException) {
    final status = int.tryParse(error.code ?? '');
    switch (error.code) {
      case 'PGRST301' || 'PGRST302' || '401':
        return ErrorCatalogue.g02;
      case '42501' || '403':
        return ErrorCatalogue.g03;
      case 'PGRST116' || '404':
        return ErrorCatalogue.g04;
      case '23505' || '40001' || '409':
        return ErrorCatalogue.g05;
      case '429':
        return ErrorCatalogue.g06;
    }
    if (status != null && status >= 500) return ErrorCatalogue.g07;
  }
  if (error is AuthException) {
    final status = int.tryParse(error.statusCode ?? '');
    if (status == 429) return ErrorCatalogue.a09;
    if (status == 401) return ErrorCatalogue.a07;
  }
  return fallback ?? ErrorCatalogue.g07;
}

/// No connection, DNS failure or a request past its deadline.
bool isConnectionFailure(Object error) =>
    error is TimeoutException ||
    error is SocketException ||
    error is http.ClientException ||
    error is AuthRetryableFetchException;
