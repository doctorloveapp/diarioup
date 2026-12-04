import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../domain/circulars/circular.dart';
import '../../domain/circulars/circular_expiration.dart';
import '../../domain/homework/school_date.dart';
import '../design_system/diarioup_tokens.dart';
import '../l10n/circular_copy.dart';
import '../providers/circular_providers.dart';
import '../widgets/expired_circulars.dart';

String circularDate(BuildContext context, DateTime date) =>
    MaterialLocalizations.of(
      context,
    ).formatFullDate(DateTime(date.year, date.month, date.day));

final class CircularsPage extends ConsumerStatefulWidget {
  const CircularsPage({super.key, required this.profileId});
  final String profileId;
  @override
  ConsumerState<CircularsPage> createState() => _CircularsPageState();
}

final class _CircularsPageState extends ConsumerState<CircularsPage> {
  final _queryController = TextEditingController();
  String _query = '';
  String? _category;
  CircularTopic? _topic;
  bool _unread = false;
  bool _saved = false;
  DateTimeRange? _period;
  int _view = 0;
  bool _showExpired = false;

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final records = ref.watch(circularsProvider(widget.profileId));
    final sync = ref.watch(circularSyncProvider(widget.profileId));
    final search = _showExpired || _view == 2 || _query.trim().isEmpty
        ? null
        : ref.watch(
            circularSearchProvider((
              profileId: widget.profileId,
              query: _query,
            )),
          );
    final all = records.valueOrNull ?? const <Circular>[];
    final today = circularSchoolDay(DateTime.now());
    final hits =
        (_query.trim().isEmpty
                ? [
                    for (final c in all)
                      CircularSearchHit(circular: c, excerpt: c.body),
                  ]
                : search?.valueOrNull ?? const <CircularSearchHit>[])
            .where(
              (hit) =>
                  (!_unread || !hit.circular.read) &&
                  (!_saved || hit.circular.saved) &&
                  (_category == null ||
                      (hit.circular.category ?? CircularCopy.noCategory) ==
                          _category) &&
                  (_topic == null || hit.circular.topics.contains(_topic)) &&
                  (_period == null ||
                      (hit.circular.publishedAt != null &&
                          !hit.circular.publishedAt!.isBefore(
                            DateTime.utc(
                              _period!.start.year,
                              _period!.start.month,
                              _period!.start.day,
                            ),
                          ) &&
                          hit.circular.publishedAt!.isBefore(
                            DateTime.utc(
                              _period!.end.year,
                              _period!.end.month,
                              _period!.end.day + 1,
                            ),
                          ))),
            )
            .toList();
    final categories = {
      for (final c in all) c.category ?? CircularCopy.noCategory,
    }.toList()..sort();
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(circularSyncProvider(widget.profileId));
        await ref
            .read(circularSyncProvider(widget.profileId).future)
            .catchError((Object _) {});
      },
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.all(DiarioUpSpacing.md),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          CircularCopy.title,
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: CircularCopy.sync,
                        onPressed: sync.isLoading
                            ? null
                            : () => ref.invalidate(
                                circularSyncProvider(widget.profileId),
                              ),
                        icon: const Icon(Icons.sync),
                      ),
                      IconButton(
                        tooltip: CircularCopy.notificationTitle,
                        onPressed: () => _settings(context),
                        icon: const Icon(Icons.notifications_outlined),
                      ),
                    ],
                  ),
                  Text(
                    CircularCopy.scope,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: DiarioUpSpacing.md),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FilterChip(
                      label: const Text(CircularCopy.expired),
                      selected: _showExpired,
                      onSelected: (value) {
                        FocusScope.of(context).unfocus();
                        setState(() => _showExpired = value);
                      },
                    ),
                  ),
                  const SizedBox(height: DiarioUpSpacing.sm),
                  if (!_showExpired && _view != 2) ...[
                    TextField(
                      controller: _queryController,
                      onChanged: (value) => setState(() => _query = value),
                      decoration: InputDecoration(
                        labelText: CircularCopy.search,
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: CircularCopy.clearSearch,
                                icon: const Icon(Icons.clear),
                                onPressed: () {
                                  _queryController.clear();
                                  setState(() => _query = '');
                                },
                              ),
                      ),
                    ),
                    const SizedBox(height: DiarioUpSpacing.sm),
                    Wrap(
                      spacing: DiarioUpSpacing.sm,
                      runSpacing: DiarioUpSpacing.xs,
                      children: [
                        FilterChip(
                          label: const Text(CircularCopy.unread),
                          selected: _unread,
                          onSelected: (v) => setState(() => _unread = v),
                        ),
                        FilterChip(
                          label: const Text(CircularCopy.saved),
                          selected: _saved,
                          onSelected: (v) => setState(() => _saved = v),
                        ),
                        ActionChip(
                          label: Text(
                            _period == null
                                ? CircularCopy.period
                                : '${_period!.start.day}/${_period!.start.month} – ${_period!.end.day}/${_period!.end.month}',
                          ),
                          onPressed: () async {
                            final period = await showDateRangePicker(
                              context: context,
                              firstDate: DateTime(2000),
                              lastDate: DateTime(2100),
                              initialDateRange: _period,
                            );
                            if (mounted && period != null) {
                              setState(() => _period = period);
                            }
                          },
                        ),
                        if (_period != null)
                          ActionChip(
                            label: const Text(CircularCopy.resetPeriod),
                            onPressed: () => setState(() => _period = null),
                          ),
                        PopupMenuButton<String>(
                          tooltip: CircularCopy.category,
                          onSelected: (v) =>
                              setState(() => _category = v.isEmpty ? null : v),
                          itemBuilder: (_) => [
                            const PopupMenuItem(
                              value: '',
                              child: Text(CircularCopy.all),
                            ),
                            for (final c in categories)
                              PopupMenuItem(value: c, child: Text(c)),
                          ],
                          child: Chip(
                            label: Text(_category ?? CircularCopy.category),
                            avatar: const Icon(Icons.filter_list),
                          ),
                        ),
                        PopupMenuButton<CircularTopic?>(
                          tooltip: CircularCopy.topics,
                          onSelected: (v) => setState(() => _topic = v),
                          itemBuilder: (_) => [
                            const PopupMenuItem(
                              value: null,
                              child: Text(CircularCopy.all),
                            ),
                            for (final t in CircularTopic.values)
                              PopupMenuItem(value: t, child: Text(t.label)),
                          ],
                          child: Chip(
                            label: Text(_topic?.label ?? CircularCopy.topics),
                            avatar: const Icon(Icons.label_outline),
                          ),
                        ),
                        if (_topic != null)
                          ActionChip(
                            label: const Text(CircularCopy.all),
                            onPressed: () => setState(() => _topic = null),
                          ),
                      ],
                    ),
                    const SizedBox(height: DiarioUpSpacing.sm),
                  ],
                  if (!_showExpired)
                    SegmentedButton<int>(
                      style: const ButtonStyle(
                        padding: WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: DiarioUpSpacing.xs),
                        ),
                      ),
                      segments: const [
                        ButtonSegment(
                          value: 0,
                          label: Text(CircularCopy.chronological),
                        ),
                        ButtonSegment(
                          value: 1,
                          label: Text(
                            CircularCopy.topics,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        ButtonSegment(
                          value: 2,
                          label: Text(CircularCopy.calendar),
                        ),
                      ],
                      selected: {_view},
                      onSelectionChanged: (v) {
                        FocusScope.of(context).unfocus();
                        setState(() {
                          _view = v.single;
                          if (_view == 0) {
                            _queryController.clear();
                            _query = '';
                            _category = null;
                            _topic = null;
                            _period = null;
                            _unread = false;
                            _saved = false;
                          }
                        });
                      },
                    ),
                  const SizedBox(height: DiarioUpSpacing.md),
                  if (sync.isLoading ||
                      records.isLoading ||
                      search?.isLoading == true)
                    const LinearProgressIndicator(),
                  if (sync.hasError || records.hasError)
                    const Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: DiarioUpSpacing.sm,
                      ),
                      child: Text(CircularCopy.syncError),
                    ),
                  if (all.isNotEmpty)
                    Text(
                      CircularCopy.archiveSummary(
                        all.length,
                        all
                            .expand((circular) => circular.attachments)
                            .where((attachment) => attachment.size > 0)
                            .length,
                      ),
                    ),
                  if (all.any((c) => c.incompleteIndex))
                    const Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: DiarioUpSpacing.sm,
                      ),
                      child: Text(CircularCopy.partial),
                    ),
                ],
              ),
            ),
          ),
          if (_showExpired)
            ExpiredCirculars(
              key: ValueKey(widget.profileId),
              profileId: widget.profileId,
              circulars: all.where((c) => isExpiredCircular(c, today)).toList(),
              loading: records.isLoading,
            )
          else if (_view == 2)
            SliverToBoxAdapter(
              child: CircularCalendar(
                circulars: all,
                profileId: widget.profileId,
              ),
            )
          else if (hits.isEmpty &&
              (records.isLoading || search?.isLoading == true))
            const SliverToBoxAdapter(child: SizedBox.shrink())
          else if (hits.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(DiarioUpSpacing.lg),
                  child: Text(
                    search?.hasError == true
                        ? CircularCopy.searchError
                        : all.isEmpty
                        ? CircularCopy.empty
                        : CircularCopy.noResults,
                  ),
                ),
              ),
            )
          else if (_view == 1)
            SliverList.builder(
              itemCount: CircularTopic.values.length,
              itemBuilder: (context, index) {
                final topic = CircularTopic.values[index];
                final group = hits
                    .where((h) => h.circular.topics.contains(topic))
                    .toList();
                if (group.isEmpty) return const SizedBox.shrink();
                return ExpansionTile(
                  title: Text('${topic.label} (${group.length})'),
                  children: [for (final hit in group) _card(context, hit)],
                );
              },
            )
          else
            SliverList.builder(
              itemCount: hits.length,
              itemBuilder: (context, index) => _card(context, hits[index]),
            ),
        ],
      ),
    );
  }

  Widget _card(BuildContext context, CircularSearchHit hit) {
    final c = hit.circular;
    final attachment = c.attachments
        .where((file) => file.id == hit.attachmentId)
        .firstOrNull;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: DiarioUpSpacing.md,
        vertical: DiarioUpSpacing.xs,
      ),
      child: Card(
        child: InkWell(
          onTap: () => context.pushNamed(
            'circular-detail',
            pathParameters: {'circularId': c.id},
          ),
          borderRadius: BorderRadius.circular(DiarioUpSpacing.md),
          child: Padding(
            padding: const EdgeInsets.all(DiarioUpSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        c.title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    if (c.saved) const Icon(Icons.bookmark),
                    if (!c.read) const Icon(Icons.mark_email_unread_outlined),
                  ],
                ),
                const SizedBox(height: DiarioUpSpacing.sm),
                Text(
                  [
                    if (c.publishedAt != null)
                      circularDate(context, c.publishedAt!),
                    if (c.number != null) 'N. ${c.number}',
                    c.category ?? CircularCopy.noCategory,
                  ].join(' · '),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: DiarioUpSpacing.sm),
                Wrap(
                  spacing: DiarioUpSpacing.xs,
                  runSpacing: DiarioUpSpacing.xs,
                  children: [
                    for (final t in c.topics) Chip(label: Text(t.label)),
                  ],
                ),
                if (_query.trim().isNotEmpty)
                  _HighlightedExcerpt(text: hit.excerpt, query: _query),
                if (hit.attachmentId != null && hit.page != null)
                  TextButton.icon(
                    onPressed: () => context.pushNamed(
                      'circular-attachment',
                      pathParameters: {
                        'circularId': c.id,
                        'attachmentId': hit.attachmentId!,
                      },
                      queryParameters: {'page': '${hit.page}'},
                    ),
                    icon: Icon(
                      attachment?.format == CircularAttachmentFormat.xlsx
                          ? Icons.table_chart_outlined
                          : Icons.picture_as_pdf_outlined,
                    ),
                    label: Text(
                      '${hit.attachmentName} · ${CircularCopy.attachmentPosition(attachment, hit.page!)}',
                    ),
                  ),
                if (c.attachments.isNotEmpty)
                  Text(
                    '${c.attachments.length} allegati · ${c.attachments.where((a) => a.status == AttachmentStatus.indexed).length} ricercabili',
                  ),
                if (c.incompleteIndex) const Text(CircularCopy.partial),
                if (c.officialReadRequested)
                  const Text(CircularCopy.officialRead),
                if (c.officialAdhesionRequested)
                  const Text(CircularCopy.officialAdhesion),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _settings(BuildContext context) async {
    try {
      final repository = await ref.read(circularRepositoryProvider.future);
      var preferences = await repository.preferences(widget.profileId);
      if (!context.mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (sheetContext) => StatefulBuilder(
          builder: (context, update) => SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              DiarioUpSpacing.lg,
              DiarioUpSpacing.lg,
              DiarioUpSpacing.lg,
              DiarioUpSpacing.lg +
                  math.max(
                    MediaQuery.viewPaddingOf(context).bottom,
                    MediaQuery.viewInsetsOf(context).bottom,
                  ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  CircularCopy.notificationTitle,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: DiarioUpSpacing.md),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(CircularCopy.notificationTitle),
                  subtitle: const Text(CircularCopy.notificationBody),
                  value: preferences.enabled,
                  onChanged: (enabled) async {
                    final next = CircularPreferences(
                      enabled: enabled,
                      advanceDays: preferences.advanceDays,
                    );
                    final allowed = await repository.setPreferences(
                      widget.profileId,
                      next,
                    );
                    if (!context.mounted) return;
                    if (allowed) {
                      update(() => preferences = next);
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text(CircularCopy.denied)),
                      );
                    }
                  },
                ),
                Text(
                  '${CircularCopy.advance}: ${preferences.advanceDays} giorni',
                ),
                Slider(
                  min: 0,
                  max: 30,
                  divisions: 30,
                  value: preferences.advanceDays.toDouble(),
                  label: '${preferences.advanceDays}',
                  onChanged: (value) => update(
                    () => preferences = CircularPreferences(
                      enabled: preferences.enabled,
                      advanceDays: value.round(),
                    ),
                  ),
                  onChangeEnd: (value) async {
                    await repository.setPreferences(
                      widget.profileId,
                      preferences,
                    );
                  },
                ),
                const Text(CircularCopy.sameDay),
                const SizedBox(height: DiarioUpSpacing.md),
              ],
            ),
          ),
        ),
      );
    } on Object {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(CircularCopy.operationError)),
        );
      }
    }
  }
}

final class _HighlightedExcerpt extends StatelessWidget {
  const _HighlightedExcerpt({required this.text, required this.query});
  final String text;
  final String query;
  @override
  Widget build(BuildContext context) {
    final words = query
        .split(RegExp(r'\W+', unicode: true))
        .where((v) => v.isNotEmpty)
        .map(RegExp.escape)
        .toList();
    if (words.isEmpty) return Text(text);
    final regex = RegExp(words.join('|'), caseSensitive: false);
    var cursor = 0;
    final spans = <TextSpan>[];
    for (final match in regex.allMatches(text)) {
      spans.add(TextSpan(text: text.substring(cursor, match.start)));
      spans.add(
        TextSpan(
          text: match.group(0),
          style: TextStyle(
            backgroundColor: Theme.of(context).colorScheme.primaryContainer,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
      cursor = match.end;
    }
    spans.add(TextSpan(text: text.substring(cursor)));
    return Text.rich(
      TextSpan(children: spans),
      maxLines: 4,
      overflow: TextOverflow.ellipsis,
    );
  }
}

final class CircularCalendar extends ConsumerStatefulWidget {
  const CircularCalendar({
    super.key,
    required this.circulars,
    required this.profileId,
  });
  final List<Circular> circulars;
  final String profileId;
  @override
  ConsumerState<CircularCalendar> createState() => _CircularCalendarState();
}

final class _CircularCalendarState extends ConsumerState<CircularCalendar> {
  bool _updatingReview = false;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _selected = DateTime.utc(
    DateTime.now().year,
    DateTime.now().month,
    DateTime.now().day,
  );
  List<CircularEvent> _on(DateTime day) => [
    for (final c in widget.circulars)
      for (final e in c.events)
        if (!e.needsReview &&
            !e.cancelled &&
            e.startsAt != null &&
            !day.isBefore(
              DateTime.utc(
                e.startsAt!.year,
                e.startsAt!.month,
                e.startsAt!.day,
              ),
            ) &&
            !day.isAfter(
              e.endsAt ??
                  DateTime.utc(
                    e.startsAt!.year,
                    e.startsAt!.month,
                    e.startsAt!.day,
                  ),
            ))
          e,
  ];
  @override
  Widget build(BuildContext context) {
    final first = DateTime.utc(_month.year, _month.month, 1);
    final start = first.subtract(Duration(days: first.weekday - 1));
    final events = _on(_selected);
    final allEvents = widget.circulars.expand((circular) => circular.events);
    final certain =
        allEvents
            .where(
              (event) =>
                  !event.needsReview &&
                  !event.cancelled &&
                  event.startsAt != null,
            )
            .toList()
          ..sort((a, b) => a.startsAt!.compareTo(b.startsAt!));
    final review = widget.circulars.where((c) => c.datesToReview.isNotEmpty);
    final nearest =
        certain
            .where((event) => !event.startsAt!.isBefore(_selected))
            .firstOrNull ??
        certain.lastOrNull;
    return Padding(
      padding: const EdgeInsets.all(DiarioUpSpacing.md),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: CircularCopy.previousMonth,
                onPressed: () => setState(
                  () => _month = DateTime(_month.year, _month.month - 1),
                ),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  MaterialLocalizations.of(context).formatMonthYear(_month),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: CircularCopy.nextMonth,
                onPressed: () => setState(
                  () => _month = DateTime(_month.year, _month.month + 1),
                ),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          Row(
            children: [
              for (final day in const ['L', 'M', 'M', 'G', 'V', 'S', 'D'])
                Expanded(child: Text(day, textAlign: TextAlign.center)),
            ],
          ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: 42,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: DiarioUpSpacing.xs,
              crossAxisSpacing: DiarioUpSpacing.xs,
            ),
            itemBuilder: (context, index) {
              final day = start.add(Duration(days: index));
              final count = _on(day).length;
              return OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: EdgeInsets.zero,
                  backgroundColor: day == _selected
                      ? Theme.of(context).colorScheme.primaryContainer
                      : null,
                ),
                onPressed: () => setState(() => _selected = day),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '${day.day}',
                      style: TextStyle(
                        color: day.month == _month.month
                            ? null
                            : Theme.of(context).colorScheme.outline,
                      ),
                    ),
                    if (count > 0)
                      Text(
                        '• $count',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                  ],
                ),
              );
            },
          ),
          if (certain.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: DiarioUpSpacing.sm),
              child: Text(CircularCopy.noCertainDates),
            )
          else if (events.isEmpty && nearest != null)
            TextButton(
              onPressed: () => setState(() {
                final date = nearest.startsAt!;
                _month = DateTime(date.year, date.month);
                _selected = DateTime.utc(date.year, date.month, date.day);
              }),
              child: Text(
                CircularCopy.goToDate(circularDate(context, nearest.startsAt!)),
              ),
            ),
          const SizedBox(height: DiarioUpSpacing.md),
          Text(
            circularDate(context, _selected),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (events.isEmpty && certain.isNotEmpty)
            const Padding(
              padding: EdgeInsets.all(DiarioUpSpacing.md),
              child: Text(CircularCopy.noEvents),
            ),
          if (review.isNotEmpty)
            ExpansionTile(
              title: Text(
                CircularCopy.reviewCount(
                  review.fold(
                    0,
                    (total, circular) => total + circular.datesToReview.length,
                  ),
                ),
              ),
              children: [for (final circular in review) _reviewCard(circular)],
            ),
          for (final e in events)
            Card(
              child: ListTile(
                title: Text(e.description),
                subtitle: Text(
                  '${e.topic.label}${e.hasTime ? ' · ${e.startsAt!.hour.toString().padLeft(2, '0')}:${e.startsAt!.minute.toString().padLeft(2, '0')}' : ''}'
                  '${e.page != null ? ' · ${CircularCopy.attachmentPosition(widget.circulars.where((c) => c.id == e.circularId).firstOrNull?.attachments.where((a) => a.id == e.attachmentId).firstOrNull, e.page!)}' : ''}'
                  '${e.confirmedLocally ? ' · ${CircularCopy.confirmedDate}' : ''}',
                ),
                onTap: () => context.pushNamed(
                  e.attachmentId == null
                      ? 'circular-detail'
                      : 'circular-attachment',
                  pathParameters: {
                    'circularId': e.circularId,
                    if (e.attachmentId != null) 'attachmentId': e.attachmentId!,
                  },
                  queryParameters: {if (e.page != null) 'page': '${e.page}'},
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _reviewCard(Circular circular) => Card(
    child: Padding(
      padding: const EdgeInsets.all(DiarioUpSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(circular.title, style: Theme.of(context).textTheme.titleMedium),
          for (final event in circular.datesToReview) ...[
            const SizedBox(height: DiarioUpSpacing.sm),
            Text(event.evidence),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: _updatingReview
                    ? null
                    : () => _chooseDate(circular, event),
                icon: const Icon(Icons.event_outlined),
                label: const Text(CircularCopy.confirmDate),
              ),
            ),
          ],
          Wrap(
            spacing: DiarioUpSpacing.sm,
            children: [
              TextButton(
                onPressed: () => context.pushNamed(
                  'circular-detail',
                  pathParameters: {'circularId': circular.id},
                ),
                child: const Text(CircularCopy.openNotice),
              ),
              TextButton(
                onPressed: _updatingReview
                    ? null
                    : () => _deleteReview(circular),
                child: const Text(CircularCopy.deleteOnDevice),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Future<void> _chooseDate(Circular circular, CircularEvent event) async {
    final first = DateTime(2000);
    final last = DateTime(2100, 12, 31);
    final suggested = event.startsAt;
    final date = await showDatePicker(
      context: context,
      firstDate: first,
      lastDate: last,
      initialDate:
          suggested != null &&
              !suggested.isBefore(first) &&
              !suggested.isAfter(last)
          ? suggested
          : null,
      helpText: CircularCopy.confirmDate,
    );
    if (!mounted || date == null) return;
    await _reviewAction((repository) async {
      await repository.confirmDate(
        widget.profileId,
        (id: circular.id, revision: circular.archiveRevision),
        event.id,
        SchoolDate(date.year, date.month, date.day),
      );
      if (!mounted) return;
      setState(() {
        _month = DateTime(date.year, date.month);
        _selected = DateTime.utc(date.year, date.month, date.day);
      });
    });
  }

  Future<void> _deleteReview(Circular circular) async {
    final confirmed = await confirmCircularDeletion(context, 1);
    if (!mounted || !confirmed) return;
    await _reviewAction((repository) async {
      final count = await repository.deletePendingReview(widget.profileId, (
        id: circular.id,
        revision: circular.archiveRevision,
      ));
      if (mounted && count > 0) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(CircularCopy.deleted(count))));
      }
    });
  }

  Future<void> _reviewAction(
    Future<void> Function(CircularRepository) action,
  ) async {
    setState(() => _updatingReview = true);
    try {
      await action(await ref.read(circularRepositoryProvider.future));
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(CircularCopy.operationError)),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingReview = false);
    }
  }
}
