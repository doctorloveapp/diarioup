import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/circulars/circular.dart';
import '../design_system/diarioup_tokens.dart';
import '../l10n/circular_copy.dart';
import '../providers/circular_providers.dart';
import '../widgets/circular_workbook_view.dart';
import '../widgets/circular_document_view.dart';

typedef CircularPdfRequest = ({
  String profileId,
  String circularId,
  String attachmentId,
  int page,
  bool image,
});
final _renderedPageProvider = FutureProvider.autoDispose
    .family<Uint8List, CircularPdfRequest>((ref, r) async {
      final repository = await ref.watch(circularRepositoryProvider.future);
      final bytes = await repository.attachmentBytes(
        r.profileId,
        r.circularId,
        r.attachmentId,
      );
      final renderer = ref.watch(circularPdfProvider);
      return r.image
          ? renderer.previewImage(bytes)
          : renderer.render(bytes, r.page);
    });

final _workbookProvider = FutureProvider.autoDispose
    .family<
      CircularWorkbook,
      ({
        String profileId,
        String circularId,
        String attachmentId,
        String revision,
      })
    >((ref, request) async {
      final repository = await ref.watch(circularRepositoryProvider.future);
      return repository.readWorkbook(
        request.profileId,
        request.circularId,
        request.attachmentId,
      );
    });

final class CircularAttachmentPage extends ConsumerStatefulWidget {
  const CircularAttachmentPage({
    super.key,
    required this.profileId,
    required this.circularId,
    required this.attachmentId,
    this.initialPage = 1,
  });
  final String profileId;
  final String circularId;
  final String attachmentId;
  final int initialPage;
  @override
  ConsumerState<CircularAttachmentPage> createState() =>
      _CircularAttachmentPageState();
}

final class _CircularAttachmentPageState
    extends ConsumerState<CircularAttachmentPage> {
  late int _page = widget.initialPage.clamp(1, 120);
  @override
  Widget build(BuildContext context) {
    final archive = ref.watch(circularsProvider(widget.profileId));
    final circular = archive.valueOrNull
        ?.where((c) => c.id == widget.circularId)
        .firstOrNull;
    final file = circular?.attachments
        .where((a) => a.id == widget.attachmentId)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(
        title: Text(file?.name ?? CircularCopy.openAttachment),
        actions: [
          IconButton(
            tooltip: CircularCopy.saveCopy,
            icon: const Icon(Icons.save_alt),
            onPressed: file == null || file.size == 0
                ? null
                : () async {
                    try {
                      final bytes =
                          await (await ref.read(
                            circularRepositoryProvider.future,
                          )).attachmentBytes(
                            widget.profileId,
                            widget.circularId,
                            widget.attachmentId,
                          );
                      await ref
                          .read(circularPdfProvider)
                          .saveCopy(bytes, file.name);
                    } on Object {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(CircularCopy.operationError),
                          ),
                        );
                      }
                    }
                  },
          ),
        ],
      ),
      body: SafeArea(
        child: switch (file?.format) {
          CircularAttachmentFormat.pdf => _pdf(file!),
          CircularAttachmentFormat.xlsx => _workbook(file!),
          CircularAttachmentFormat.jpeg ||
          CircularAttachmentFormat.png => _preview(image: true),
          CircularAttachmentFormat.docx ||
          CircularAttachmentFormat.odt ||
          CircularAttachmentFormat.txt ||
          CircularAttachmentFormat.csv ||
          CircularAttachmentFormat.zip => CircularDocumentView(
            key: ValueKey(file!.revision),
            pages: file.pages,
            initialPage: widget.initialPage,
          ),
          null => Center(
            child: archive.isLoading
                ? const CircularProgressIndicator()
                : const Text(CircularCopy.operationError),
          ),
        },
      ),
    );
  }

  Widget _workbook(CircularAttachment file) {
    final request = (
      profileId: widget.profileId,
      circularId: widget.circularId,
      attachmentId: widget.attachmentId,
      revision: file.revision,
    );
    return ref
        .watch(_workbookProvider(request))
        .when(
          data: (sheets) => CircularWorkbookView(
            key: ValueKey(file.revision),
            sheets: sheets,
            initialSheet: widget.initialPage - 1,
          ),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(CircularCopy.workbookError),
                TextButton(
                  onPressed: () => ref.invalidate(_workbookProvider(request)),
                  child: const Text(CircularCopy.retry),
                ),
              ],
            ),
          ),
        );
  }

  Widget _preview({required bool image}) {
    final request = (
      profileId: widget.profileId,
      circularId: widget.circularId,
      attachmentId: widget.attachmentId,
      page: _page,
      image: image,
    );
    final rendered = ref.watch(_renderedPageProvider(request));
    return rendered.when(
      data: (image) => InteractiveViewer(
        minScale: 1,
        maxScale: 5,
        child: Center(
          child: Image.memory(
            image,
            gaplessPlayback: false,
            fit: BoxFit.contain,
          ),
        ),
      ),
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(image ? CircularCopy.imageError : CircularCopy.pdfError),
            TextButton(
              onPressed: () => ref.invalidate(_renderedPageProvider(request)),
              child: const Text(CircularCopy.retry),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pdf(CircularAttachment file) {
    return Column(
      children: [
        Expanded(child: _preview(image: false)),
        Padding(
          padding: const EdgeInsets.all(DiarioUpSpacing.sm),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                onPressed: _page > 1 ? () => setState(() => _page--) : null,
                icon: const Icon(Icons.chevron_left),
                tooltip: 'Pagina precedente',
              ),
              Text(
                'Pagina $_page${file.pages.isNotEmpty ? ' di ${file.pages.length}' : ''}',
              ),
              IconButton(
                onPressed: _page < file.pages.length
                    ? () => setState(() => _page++)
                    : null,
                icon: const Icon(Icons.chevron_right),
                tooltip: 'Pagina successiva',
              ),
            ],
          ),
        ),
      ],
    );
  }
}
