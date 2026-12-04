import 'package:flutter/material.dart';

import '../../domain/circulars/circular.dart';
import '../design_system/diarioup_tokens.dart';
import '../l10n/circular_copy.dart';
import 'attachment_pinch_zoom.dart';

final class CircularDocumentView extends StatefulWidget {
  const CircularDocumentView({
    super.key,
    required this.pages,
    required this.initialPage,
  });

  final List<CircularPage> pages;
  final int initialPage;

  @override
  State<CircularDocumentView> createState() => _CircularDocumentViewState();
}

final class _CircularDocumentViewState extends State<CircularDocumentView> {
  late int _index = (widget.initialPage - 1).clamp(0, widget.pages.length - 1);
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.pages.isEmpty) {
      return const Center(child: Text(CircularCopy.documentNoText));
    }
    final page = widget.pages[_index];
    return Column(
      children: [
        if (widget.pages.length > 1 || page.label != null)
          Padding(
            padding: const EdgeInsets.all(DiarioUpSpacing.md),
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: page.label == null
                    ? CircularCopy.documentSection
                    : CircularCopy.archiveEntry,
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  isDense: true,
                  isExpanded: true,
                  value: _index,
                  onChanged: (index) {
                    if (index == null) return;
                    if (_scroll.hasClients) _scroll.jumpTo(0);
                    setState(() => _index = index);
                  },
                  items: [
                    for (final (index, item) in widget.pages.indexed)
                      DropdownMenuItem(
                        value: index,
                        child: Text(
                          item.label ?? CircularCopy.sectionNumber(item.number),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        Expanded(
          child: page.text.isEmpty
              ? const Center(child: Text(CircularCopy.documentNoText))
              : AttachmentPinchZoom(
                  builder: (context, scale, physics) {
                    final body = Theme.of(context).textTheme.bodyLarge!;
                    final paragraphs = page.text.split('\n\n');
                    return SelectionArea(
                      child: ListView.separated(
                        controller: _scroll,
                        physics: physics,
                        padding: const EdgeInsets.all(DiarioUpSpacing.md),
                        itemCount: paragraphs.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: DiarioUpSpacing.sm),
                        itemBuilder: (_, index) => Text(
                          paragraphs[index],
                          style: body.copyWith(
                            fontSize: body.fontSize! * scale,
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
