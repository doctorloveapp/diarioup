import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../design_system/diarioup_tokens.dart';
import '../l10n/circular_copy.dart';
import '../providers/circular_providers.dart';

typedef CircularPdfRequest = ({
  String profileId,
  String circularId,
  String attachmentId,
  int page,
});
final _renderedPageProvider = FutureProvider.autoDispose
    .family<Uint8List, CircularPdfRequest>((ref, r) async {
      final repository = await ref.watch(circularRepositoryProvider.future);
      final bytes = await repository.pdfBytes(
        r.profileId,
        r.circularId,
        r.attachmentId,
      );
      return ref.watch(circularPdfProvider).render(bytes, r.page);
    });

final class CircularPdfPage extends ConsumerStatefulWidget {
  const CircularPdfPage({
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
  ConsumerState<CircularPdfPage> createState() => _CircularPdfPageState();
}

final class _CircularPdfPageState extends ConsumerState<CircularPdfPage> {
  late int _page = widget.initialPage.clamp(1, 120);
  @override
  Widget build(BuildContext context) {
    final circular = ref
        .watch(circularsProvider(widget.profileId))
        .asData
        ?.value
        .where((c) => c.id == widget.circularId)
        .firstOrNull;
    final file = circular?.attachments
        .where((a) => a.id == widget.attachmentId)
        .firstOrNull;
    final request = (
      profileId: widget.profileId,
      circularId: widget.circularId,
      attachmentId: widget.attachmentId,
      page: _page,
    );
    final rendered = ref.watch(_renderedPageProvider(request));
    return Scaffold(
      appBar: AppBar(
        title: Text(file?.name ?? CircularCopy.openPdf),
        actions: [
          IconButton(
            tooltip: CircularCopy.saveCopy,
            icon: const Icon(Icons.save_alt),
            onPressed: file == null
                ? null
                : () async {
                    try {
                      final bytes =
                          await (await ref.read(
                            circularRepositoryProvider.future,
                          )).pdfBytes(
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
        child: Column(
          children: [
            Expanded(
              child: rendered.when(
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
                      const Text(CircularCopy.pdfError),
                      TextButton(
                        onPressed: () =>
                            ref.invalidate(_renderedPageProvider(request)),
                        child: const Text(CircularCopy.retry),
                      ),
                    ],
                  ),
                ),
              ),
            ),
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
                    'Pagina $_page${file?.pages.isNotEmpty == true ? ' di ${file!.pages.length}' : ''}',
                  ),
                  IconButton(
                    onPressed: _page < (file?.pages.length ?? 1)
                        ? () => setState(() => _page++)
                        : null,
                    icon: const Icon(Icons.chevron_right),
                    tooltip: 'Pagina successiva',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
