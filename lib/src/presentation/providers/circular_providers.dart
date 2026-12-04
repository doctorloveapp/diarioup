import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/circulars/circular.dart';
import '../../domain/errors/didup_failure.dart';
import '../../data/circulars/circular_repository.dart';
import '../../data/circulars/circular_source.dart';
import '../../data/circulars/circular_notifications.dart';
import '../../data/circulars/native_circular_pdf.dart';
import 'app_providers.dart';

final circularPdfProvider = Provider<CircularPdfEngine>(
  (ref) => const NativeCircularPdf(),
);
final circularRepositoryProvider = FutureProvider<CircularRepository>((
  ref,
) async {
  final repository = LocalCircularRepository(
    database: await ref.watch(appDatabaseProvider.future),
    source: DidupCircularSource(ref.watch(didupClientProvider)),
    sessions: ref.watch(sessionStoreProvider),
    pdf: ref.watch(circularPdfProvider),
    notifications: LocalCircularNotifications(
      ref.watch(nativeReminderServiceProvider),
    ),
  );
  ref.onDispose(() {
    unawaited(repository.suspend().catchError((Object _) {}));
  });
  return repository;
});
final circularsProvider = StreamProvider.family<List<Circular>, String>((
  ref,
  profileId,
) async* {
  final repository = await ref.watch(circularRepositoryProvider.future);
  yield* repository.watch(profileId);
});
final circularSyncProvider = FutureProvider.family<void, String>((
  ref,
  profileId,
) async {
  final repository = await ref.watch(circularRepositoryProvider.future);
  Timer? retry;
  var disposed = false;
  ref.onDispose(() {
    disposed = true;
    retry?.cancel();
  });
  var transient = false;
  try {
    await repository.synchronize(profileId);
  } on NetworkFailure {
    transient = true;
    rethrow;
  } on RequestTimeoutFailure {
    transient = true;
    rethrow;
  } finally {
    if (!disposed) {
      final records = await repository.watch(profileId).first;
      final queued = records.any(
        (c) => c.attachments.any(
          (a) =>
              a.status == AttachmentStatus.queued ||
              a.status == AttachmentStatus.downloading,
        ),
      );
      if (!disposed && (transient || queued)) {
        retry = Timer(const Duration(seconds: 45), ref.invalidateSelf);
      }
    }
  }
});
typedef CircularSearchRequest = ({String profileId, String query});
final circularSearchProvider = FutureProvider.autoDispose
    .family<List<CircularSearchHit>, CircularSearchRequest>((
      ref,
      request,
    ) async {
      ref.watch(circularsProvider(request.profileId));
      final repository = await ref.watch(circularRepositoryProvider.future);
      return repository.search(request.profileId, request.query);
    });
final circularNotificationPayloadProvider = StreamProvider<String>((
  ref,
) async* {
  final service = ref.watch(nativeReminderServiceProvider);
  await service.initialize();
  final launch = service.launchPayload;
  service.launchPayload = null;
  if (launch != null) yield launch;
  yield* service.notificationResponses.stream;
});
final pendingCircularPayloadProvider = StateProvider<String?>((ref) => null);
