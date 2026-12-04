import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/circulars/circular.dart';
import '../design_system/diarioup_tokens.dart';
import '../l10n/circular_copy.dart';
import '../providers/circular_providers.dart';

Future<bool> confirmCircularDeletion(BuildContext context, int count) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text(CircularCopy.deleteOnDevice),
        content: Text(CircularCopy.confirmLocalDeletion(count)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(CircularCopy.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(CircularCopy.deleteOnDevice),
          ),
        ],
      ),
    ) ??
    false;

final class ExpiredCirculars extends ConsumerStatefulWidget {
  const ExpiredCirculars({
    super.key,
    required this.profileId,
    required this.circulars,
    required this.loading,
  });

  final String profileId;
  final List<Circular> circulars;
  final bool loading;

  @override
  ConsumerState<ExpiredCirculars> createState() => _ExpiredCircularsState();
}

final class _ExpiredCircularsState extends ConsumerState<ExpiredCirculars> {
  final _selected = <CircularDeletionTarget>{};
  bool _deleting = false;

  static CircularDeletionTarget _target(Circular circular) =>
      (id: circular.id, revision: circular.archiveRevision);

  @override
  Widget build(BuildContext context) {
    final eligible = widget.circulars.map(_target).toSet();
    final selected = _selected.intersection(eligible);
    if (eligible.isEmpty) {
      return SliverToBoxAdapter(
        child: widget.loading
            ? const SizedBox.shrink()
            : const Padding(
                padding: EdgeInsets.all(DiarioUpSpacing.md),
                child: Text(CircularCopy.noExpired),
              ),
      );
    }

    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: DiarioUpSpacing.md),
            child: Wrap(
              spacing: DiarioUpSpacing.sm,
              children: [
                TextButton(
                  onPressed: _deleting || selected.isEmpty
                      ? null
                      : () => _confirm(selected),
                  child: const Text(CircularCopy.deleteSelected),
                ),
                TextButton(
                  onPressed: _deleting ? null : () => _confirm(eligible),
                  child: const Text(CircularCopy.deleteAllExpired),
                ),
              ],
            ),
          ),
        ),
        SliverList.builder(
          itemCount: widget.circulars.length,
          itemBuilder: (context, index) {
            final circular = widget.circulars[index];
            final target = _target(circular);
            return CheckboxListTile(
              value: selected.contains(target),
              title: Text(circular.title),
              onChanged: _deleting
                  ? null
                  : (checked) => setState(() {
                      if (checked == true) {
                        _selected.add(target);
                      } else {
                        _selected.remove(target);
                      }
                    }),
            );
          },
        ),
      ],
    );
  }

  Future<void> _confirm(Set<CircularDeletionTarget> targets) async {
    final profileId = widget.profileId;
    final confirmed = await confirmCircularDeletion(context, targets.length);
    if (!mounted || !confirmed) return;
    setState(() => _deleting = true);
    try {
      final repository = await ref.read(circularRepositoryProvider.future);
      final count = await repository.deleteExpired(profileId, targets);
      if (!mounted) return;
      setState(() => _selected.removeAll(targets));
      if (count > 0) _feedback(CircularCopy.deleted(count));
    } on Object {
      if (mounted) _feedback(CircularCopy.deleteError);
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  void _feedback(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}
