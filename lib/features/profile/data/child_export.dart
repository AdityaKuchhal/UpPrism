import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/services/supabase_service.dart';

/// The owner's download of what's stored for one child (FT-077).
abstract class ChildExportRepository {
  /// Profile, focus areas, questionnaires with answers and results, and
  /// activity history. The server refuses anyone but the owner and logs
  /// every request.
  Future<Map<String, dynamic>> export(String childId);
}

/// supabase/migrations/20270103000000_export_child_data.sql
class SupabaseChildExportRepository implements ChildExportRepository {
  const SupabaseChildExportRepository();

  @override
  Future<Map<String, dynamic>> export(String childId) async {
    final json = await SupabaseService.client.rpc(
      'export_child_data',
      params: {'p_child_id': childId},
    );
    return Map<String, dynamic>.from(json as Map);
  }
}

final childExportRepositoryProvider = Provider<ChildExportRepository>(
  (ref) => const SupabaseChildExportRepository(),
);

/// Hands a file to the system share sheet, so the parent chooses where it
/// goes. Nothing is uploaded anywhere by the app. True if it was shared.
typedef ShareFile = Future<bool> Function(
  Uint8List bytes,
  String fileName,
  Rect? origin,
);

final shareFileProvider = Provider<ShareFile>(
  (ref) => (bytes, fileName, origin) async {
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'application/json')],
        fileNameOverrides: [fileName],
        sharePositionOrigin: origin,
      ),
    );
    return result.status == ShareResultStatus.success;
  },
);

/// "upprism-maya-2026-12-15.json".
String exportFileName(String childName, DateTime day) {
  final slug = childName
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  final date = DateFormat('yyyy-MM-dd').format(day);
  return slug.isEmpty ? 'upprism-$date.json' : 'upprism-$slug-$date.json';
}

Uint8List encodeExport(Map<String, dynamic> export) => Uint8List.fromList(
  utf8.encode(const JsonEncoder.withIndent('  ').convert(export)),
);
