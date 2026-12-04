import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../domain/circulars/circular.dart';
import '../design_system/diarioup_tokens.dart';
import '../l10n/circular_copy.dart';
import '../providers/circular_providers.dart';
import 'circulars_page.dart';

final class CircularDetailPage extends ConsumerStatefulWidget {
  const CircularDetailPage({
    super.key,
    required this.profileId,
    required this.circularId,
  });
  final String profileId;
  final String circularId;
  @override
  ConsumerState<CircularDetailPage> createState() => _CircularDetailPageState();
}

final class _CircularDetailPageState extends ConsumerState<CircularDetailPage> {
  @override
  void initState() {
    super.initState();
    unawaited(
      Future<void>.microtask(() async {
        try {
          await (await ref.read(
            circularRepositoryProvider.future,
          )).setRead(widget.profileId, widget.circularId, true);
        } on Object {
          /* Local read state must never block document consultation. */
        }
      }),
    );
  }

  Future<void> _act(Future<void> Function(CircularRepository) action) async {
    try {
      await action(await ref.read(circularRepositoryProvider.future));
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(CircularCopy.operationError)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(circularsProvider(widget.profileId));
    final circular = state.asData?.value
        .where((c) => c.id == widget.circularId)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text(CircularCopy.title)),
      body: SafeArea(
        child: circular == null
            ? Center(
                child: state.isLoading
                    ? const CircularProgressIndicator()
                    : const Text(CircularCopy.empty),
              )
            : ListView(
                padding: const EdgeInsets.all(DiarioUpSpacing.lg),
                children: [
                  Text(
                    circular.title,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: DiarioUpSpacing.sm),
                  if (circular.publishedAt != null)
                    Text(circularDate(context, circular.publishedAt!)),
                  Text(circular.category ?? CircularCopy.noCategory),
                  Wrap(
                    spacing: DiarioUpSpacing.sm,
                    children: [
                      for (final topic in circular.topics)
                        Chip(label: Text(topic.label)),
                    ],
                  ),
                  Wrap(
                    spacing: DiarioUpSpacing.sm,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: () => _act(
                          (r) => r.setSaved(
                            widget.profileId,
                            circular.id,
                            !circular.saved,
                          ),
                        ),
                        icon: Icon(
                          circular.saved
                              ? Icons.bookmark
                              : Icons.bookmark_outline,
                        ),
                        label: Text(
                          circular.saved
                              ? CircularCopy.unsave
                              : CircularCopy.save,
                        ),
                      ),
                      OutlinedButton(
                        onPressed: () => _act(
                          (r) => r.setRead(
                            widget.profileId,
                            circular.id,
                            !circular.read,
                          ),
                        ),
                        child: Text(
                          circular.read
                              ? CircularCopy.markUnread
                              : CircularCopy.markRead,
                        ),
                      ),
                    ],
                  ),
                  if (circular.officialReadRequested)
                    const Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: DiarioUpSpacing.sm,
                      ),
                      child: Text(CircularCopy.officialRead),
                    ),
                  if (circular.officialAdhesionRequested)
                    const Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: DiarioUpSpacing.sm,
                      ),
                      child: Text(CircularCopy.officialAdhesion),
                    ),
                  const SizedBox(height: DiarioUpSpacing.md),
                  SelectableText(circular.body),
                  const SizedBox(height: DiarioUpSpacing.lg),
                  Text(
                    CircularCopy.attachments,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  for (final attachment in circular.attachments)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(DiarioUpSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              attachment.name,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(switch (attachment.status) {
                              AttachmentStatus.queued => CircularCopy.queued,
                              AttachmentStatus.downloading =>
                                CircularCopy.downloading,
                              AttachmentStatus.indexed => CircularCopy.indexed,
                              AttachmentStatus.unreadable =>
                                CircularCopy.unreadable,
                              AttachmentStatus.unsupported =>
                                CircularCopy.unsupported,
                              AttachmentStatus.failed => CircularCopy.failed,
                            }),
                            if (attachment.status ==
                                AttachmentStatus.downloading)
                              const LinearProgressIndicator(),
                            if (attachment.size > 0)
                              Wrap(
                                spacing: DiarioUpSpacing.sm,
                                children: [
                                  TextButton.icon(
                                    onPressed: () => context.pushNamed(
                                      'circular-attachment',
                                      pathParameters: {
                                        'circularId': circular.id,
                                        'attachmentId': attachment.id,
                                      },
                                    ),
                                    icon: Icon(
                                      attachment.format ==
                                              CircularAttachmentFormat.xlsx
                                          ? Icons.table_chart_outlined
                                          : Icons.picture_as_pdf_outlined,
                                    ),
                                    label: const Text(
                                      CircularCopy.openAttachment,
                                    ),
                                  ),
                                  TextButton.icon(
                                    onPressed: () => _act((r) async {
                                      final bytes = await r.attachmentBytes(
                                        widget.profileId,
                                        circular.id,
                                        attachment.id,
                                      );
                                      await ref
                                          .read(circularPdfProvider)
                                          .saveCopy(bytes, attachment.name);
                                    }),
                                    icon: const Icon(Icons.save_alt),
                                    label: const Text(CircularCopy.saveCopy),
                                  ),
                                ],
                              ),
                            if (attachment.status == AttachmentStatus.failed ||
                                attachment.status ==
                                    AttachmentStatus.unreadable)
                              TextButton(
                                onPressed: () => _act(
                                  (r) => r.retryAttachments(widget.profileId),
                                ),
                                child: const Text(CircularCopy.retry),
                              ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: DiarioUpSpacing.lg),
                  Text(
                    CircularCopy.events,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  for (final event in circular.events)
                    Card(
                      child: ListTile(
                        leading: Icon(
                          event.needsReview
                              ? Icons.help_outline
                              : Icons.event_outlined,
                        ),
                        title: Text(
                          event.cancelled
                              ? CircularCopy.cancelled
                              : event.needsReview
                              ? CircularCopy.review
                              : '${circularDate(context, event.startsAt!)}${event.endsAt != null ? ' – ${circularDate(context, event.endsAt!)}' : ''}${event.hasTime ? ' · ${event.startsAt!.hour.toString().padLeft(2, '0')}:${event.startsAt!.minute.toString().padLeft(2, '0')}' : ''}',
                        ),
                        subtitle: Text(
                          '${event.evidence}${event.page == null ? '' : '\n${CircularCopy.attachmentPosition(circular.attachments.where((a) => a.id == event.attachmentId).firstOrNull, event.page!)}'}${event.confirmedLocally ? '\n${CircularCopy.confirmedDate}' : ''}',
                        ),
                        onTap: event.attachmentId == null
                            ? null
                            : () => context.pushNamed(
                                'circular-attachment',
                                pathParameters: {
                                  'circularId': circular.id,
                                  'attachmentId': event.attachmentId!,
                                },
                                queryParameters: {'page': '${event.page ?? 1}'},
                              ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
