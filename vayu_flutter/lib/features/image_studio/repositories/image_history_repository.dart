import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/image_generation_record.dart';
import '../models/image_model_info.dart';
import '../providers/free_community_image_provider.dart';

class ImageHistoryPage {
  final List<ImageGenerationRecord> items;
  final bool hasMore;

  const ImageHistoryPage({
    required this.items,
    required this.hasMore,
  });
}

class ImageHistoryRepository {
  static const int pageSize = 16;
  static const String tableName = 'image_generations';
  static const String bucketName = 'ai-images';

  final SupabaseClient Function() _clientResolver;
  final FreeCommunityImageProvider _localFallback = FreeCommunityImageProvider();

  ImageHistoryRepository({SupabaseClient Function()? clientResolver})
      : _clientResolver = clientResolver ?? (() => Supabase.instance.client);

  Future<ImageHistoryPage> fetchHistory({
    int page = 0,
    ImageOperationType? filter,
  }) async {
    final localItems = page == 0
        ? await _localFallback.loadLocalHistory(filter: filter)
        : const <ImageGenerationRecord>[];

    List<ImageGenerationRecord> remoteHydrated = const [];
    bool hasMore = false;

    try {
      final client = _clientResolver();
      final user = client.auth.currentUser;
      if (user != null) {
        final from = page * pageSize;
        final to = from + pageSize;

        var query = client.from(tableName).select().eq('user_id', user.id);
        if (filter != null) {
          query = query.eq('operation_type', filter.apiValue);
        }

        final rowsRaw =
            await query.order('created_at', ascending: false).range(from, to);

        final rows = (rowsRaw as List<dynamic>).cast<Map<String, dynamic>>();
        hasMore = rows.length > pageSize;
        final pageRows = hasMore ? rows.take(pageSize).toList() : rows;
        final records = pageRows.map(ImageGenerationRecord.fromJson).toList();

        final pathsToSign = <String>{
          for (final r in records)
            if ((r.outputPath ?? '').isNotEmpty) r.outputPath!,
          for (final r in records)
            if (r.imagePath.isNotEmpty) r.imagePath,
        }.toList();

        final signedByPath = <String, String>{};
        if (pathsToSign.isNotEmpty) {
          try {
            final signedList =
                await client.storage.from(bucketName).createSignedUrlsResult(
                      pathsToSign,
                      3600,
                    );
            for (final entry in signedList.whereType<SignedUrlSuccess>()) {
              if (entry.signedUrl.isNotEmpty) {
                signedByPath[entry.path] = entry.signedUrl;
              }
            }
          } catch (_) {}
        }

        remoteHydrated = records.map((r) {
          return r.copyWith(
            signedOutputUrl:
                r.outputPath != null ? signedByPath[r.outputPath!] : null,
            signedSourceUrl:
                r.imagePath.isNotEmpty ? signedByPath[r.imagePath] : null,
          );
        }).toList();
      }
    } catch (_) {
      // Fallback gracefully when Supabase migration isn't applied yet
    }

    final merged = <String, ImageGenerationRecord>{};
    for (final r in remoteHydrated) {
      merged[r.id] = r;
    }
    for (final l in localItems) {
      merged.putIfAbsent(l.id, () => l);
    }

    final sorted = merged.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return ImageHistoryPage(items: sorted, hasMore: hasMore);
  }

  Future<void> deleteCreation(ImageGenerationRecord record) async {
    await _localFallback.deleteLocalRecord(record.id);
    try {
      final client = _clientResolver();
      final user = client.auth.currentUser;
      if (user == null) return;

      await client
          .from(tableName)
          .delete()
          .eq('id', record.id)
          .eq('user_id', user.id);

      final toRemove = <String>[
        if ((record.outputPath ?? '').isNotEmpty) record.outputPath!,
        if (record.imagePath.isNotEmpty && record.imagePath != record.outputPath)
          record.imagePath,
      ];
      if (toRemove.isNotEmpty) {
        await client.storage.from(bucketName).remove(toRemove);
      }
    } catch (_) {}
  }
}
