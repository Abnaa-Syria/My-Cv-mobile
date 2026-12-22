import 'dart:async';

import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../core/format.dart';
import '../core/lookups.dart';
import 'icons.dart';
import 'widgets.dart';

// ───────────────────────────── Paged list ─────────────────────────────

class PageResult {
  const PageResult(this.items, {required this.total, required this.totalPages});
  final List<Map<String, dynamic>> items;
  final int total;
  final int totalPages;

  /// The backend's list shape: { data: [...], meta: { page, pageSize, total, totalPages } }.
  factory PageResult.fromJson(Map<String, dynamic> r) => PageResult(
    [for (final e in r['data'] as List) Map<String, dynamic>.from(e as Map)],
    total: (r['meta']?['total'] as num?)?.toInt() ?? (r['data'] as List).length,
    totalPages: (r['meta']?['totalPages'] as num?)?.toInt() ?? 1,
  );
}

/// Infinite list with pull to refresh, skeletons, empty and error states.
/// When [query] changes (filters, search) the list starts again from page 1.
class PagedList extends StatefulWidget {
  const PagedList({
    super.key,
    required this.query,
    required this.fetch,
    required this.itemBuilder,
    required this.empty,
    this.onTotal,
    this.header,
    this.padding = const EdgeInsets.fromLTRB(20, 4, 20, 110),
    this.skeletonHeight = 120,
  });

  final Object query;
  final Future<PageResult> Function(int page) fetch;
  final Widget Function(BuildContext context, Map<String, dynamic> item) itemBuilder;
  final Widget empty;
  final ValueChanged<int>? onTotal;

  /// Scrolls with the items (e.g. "Showing 4 of 138").
  final Widget? header;
  final EdgeInsets padding;
  final double skeletonHeight;

  @override
  State<PagedList> createState() => PagedListState();
}

class PagedListState extends State<PagedList> {
  final _items = <Map<String, dynamic>>[];
  final _scroll = ScrollController();
  int _page = 0;
  int _totalPages = 1;
  bool _loading = false;
  bool _firstLoad = true;
  Object? _error;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) _next();
    });
    reload();
  }

  @override
  void didUpdateWidget(PagedList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query) reload();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> reload() async {
    _generation++;
    setState(() {
      _items.clear();
      _page = 0;
      _totalPages = 1;
      _loading = false;
      _firstLoad = true;
      _error = null;
    });
    await _next();
  }

  Future<void> _next() async {
    if (_loading || _page >= _totalPages) return;
    final gen = _generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await widget.fetch(_page + 1);
      if (!mounted || gen != _generation) return; // an older request finished after the filters changed
      setState(() {
        _items.addAll(r.items);
        _page++;
        _totalPages = r.totalPages;
      });
      widget.onTotal?.call(r.total);
    } catch (e) {
      if (mounted && gen == _generation) setState(() => _error = e);
    } finally {
      if (mounted && gen == _generation) {
        setState(() {
          _loading = false;
          _firstLoad = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      if (widget.header != null) widget.header!,
      if (_firstLoad && _loading)
        for (var i = 0; i < 4; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SkeletonCard(height: widget.skeletonHeight),
          )
      else if (_error != null && _items.isEmpty)
        ErrorState(error: _error!, onRetry: reload)
      else if (_items.isEmpty)
        widget.empty
      else ...[
        for (final item in _items) Padding(padding: const EdgeInsets.only(bottom: 12), child: widget.itemBuilder(context, item)),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)),
          ),
        if (_error != null && !_loading)
          Center(
            child: TextLink('Couldn’t load more. Try again', icon: AppIcons.refresh, onTap: _next),
          ),
      ],
    ];
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(controller: _scroll, physics: const AlwaysScrollableScrollPhysics(), padding: widget.padding, children: children),
    );
  }
}

// ───────────────────────────── Search & filters ─────────────────────────────

/// White rounded search field. [onChanged] fires 400 ms after typing stops.
class SearchBox extends StatefulWidget {
  const SearchBox({super.key, required this.hint, required this.onChanged, this.initial = '', this.autofocus = false, this.trailing});
  final String hint;
  final ValueChanged<String> onChanged;
  final String initial;
  final bool autofocus;
  final Widget? trailing;
  @override
  State<SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<SearchBox> {
  late final _c = TextEditingController(text: widget.initial);
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _c.dispose();
    super.dispose();
  }

  void _changed(String v) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => widget.onChanged(v.trim()));
  }

  @override
  Widget build(BuildContext context) => Container(
    height: 50,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      border: Border.all(color: AppColors.border),
    ),
    child: Row(
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 14),
          child: Icon(AppIcons.search, size: 20, color: AppColors.textSecondary),
        ),
        Expanded(
          child: TextField(
            controller: _c,
            autofocus: widget.autofocus,
            onChanged: _changed,
            textInputAction: TextInputAction.search,
            style: AppText.bodyLarge,
            decoration: InputDecoration(
              isDense: true,
              hintText: widget.hint,
              hintStyle: AppText.bodyLarge.copyWith(color: AppColors.textTertiary),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
            ),
          ),
        ),
        if (_c.text.isNotEmpty)
          IconButton(
            tooltip: 'Clear search',
            icon: const Icon(AppIcons.close, size: 18, color: AppColors.textSecondary),
            onPressed: () {
              _c.clear();
              _changed('');
            },
          ),
        if (widget.trailing != null) ...[Container(width: 1, height: 24, color: AppColors.border), widget.trailing!],
      ],
    ),
  );
}

/// Horizontal pills; the selected one is dark (as in the Figma lists).
class ChipFilterRow<T> extends StatelessWidget {
  const ChipFilterRow({super.key, required this.options, required this.value, required this.onChanged, this.padding = const EdgeInsets.symmetric(horizontal: 20)});
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 40,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: padding,
      itemCount: options.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (_, i) {
        final (v, label) = options[i];
        final on = v == value;
        return Semantics(
          selected: on,
          button: true,
          child: Material(
            color: on ? AppColors.ink : Colors.white,
            shape: StadiumBorder(side: BorderSide(color: on ? AppColors.ink : AppColors.border)),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () => onChanged(v),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Center(
                  child: Text(label, style: AppText.label.copyWith(color: on ? Colors.white : AppColors.ink)),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// Two or three equal segments on a grey track.
class SegmentedTabs<T> extends StatelessWidget {
  const SegmentedTabs({super.key, required this.options, required this.value, required this.onChanged});
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(color: AppColors.muted, borderRadius: BorderRadius.circular(AppRadius.md)),
    child: Row(
      children: [
        for (final (v, label) in options)
          Expanded(
            child: Semantics(
              selected: v == value,
              button: true,
              child: GestureDetector(
                onTap: () => onChanged(v),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(color: v == value ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(9), boxShadow: v == value ? AppShadows.xs : null),
                  alignment: Alignment.center,
                  child: Text(label, style: AppText.label.copyWith(color: v == value ? AppColors.ink : AppColors.textSecondary)),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Square filter button with a count badge when filters are on.
class FilterButton extends StatelessWidget {
  const FilterButton({super.key, required this.onTap, this.active = 0, this.solid = false});
  final VoidCallback onTap;
  final int active;
  final bool solid;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: active > 0 ? 'Filters, $active on' : 'Filters',
    child: Material(
      color: solid || active > 0 ? AppColors.primary : Colors.transparent,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onTap,
        child: SizedBox(
          width: 50,
          height: 50,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(AppIcons.settings, size: 22, color: solid || active > 0 ? Colors.white : AppColors.ink),
              if (active > 0)
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    width: 16,
                    height: 16,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: Text(
                      '$active',
                      style: AppText.caption.copyWith(color: AppColors.primaryDark, fontWeight: FontWeight.w700, fontSize: 10),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

// ───────────────────────────── Form pickers ─────────────────────────────

/// Looks like [AppTextField] but opens a searchable list in a bottom sheet.
class SelectField extends StatelessWidget {
  const SelectField({
    super.key,
    required this.label,
    required this.items,
    required this.value,
    required this.onChanged,
    this.icon,
    this.hint = 'Choose',
    this.error,
    this.required = false,
    this.allowClear = false,
  });
  final String label;
  final List<LookupItem> items;
  final int? value;
  final ValueChanged<int?> onChanged;
  final IconData? icon;
  final String hint;
  final String? error;
  final bool required;
  final bool allowClear;

  @override
  Widget build(BuildContext context) {
    final selected = items.where((i) => i.id == value).firstOrNull;
    Future<void> open() async {
      final picked = await showPicker(context, title: label, items: items, selected: value, allowClear: allowClear);
      if (picked != null) onChanged(picked == -1 ? null : picked);
    }

    return FieldShell(
      label: label,
      required: required,
      error: error,
      child: Semantics(
        container: true,
        button: true,
        label: '$label: ${selected?.label ?? 'not chosen'}',
        excludeSemantics: true,
        onTap: open,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md + 2),
          onTap: open,
          child: _FieldBox(
            error: error != null,
            child: Row(
              children: [
                if (icon != null) ...[Icon(icon, size: 20, color: AppColors.textSecondary), const SizedBox(width: 12)],
                Expanded(
                  child: Text(
                    selected?.label ?? hint,
                    style: AppText.bodyLarge.copyWith(color: selected == null ? AppColors.textTertiary : AppColors.ink),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(AppIcons.arrowDown, size: 18, color: AppColors.textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet list with search. Returns the chosen id, -1 for "clear", or null when dismissed.
Future<int?> showPicker(BuildContext context, {required String title, required List<LookupItem> items, int? selected, bool allowClear = false}) {
  return showModalBottomSheet<int>(
    useRootNavigator: true,
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (c) => _PickerSheet(title: title, items: items, selected: selected, allowClear: allowClear),
  );
}

class _PickerSheet extends StatefulWidget {
  const _PickerSheet({required this.title, required this.items, required this.selected, required this.allowClear});
  final String title;
  final List<LookupItem> items;
  final int? selected;
  final bool allowClear;
  @override
  State<_PickerSheet> createState() => _PickerSheetState();
}

class _PickerSheetState extends State<_PickerSheet> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final shown = widget.items.where((i) => _q.isEmpty || i.label.toLowerCase().contains(_q.toLowerCase())).toList();
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.75,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Row(
                children: [
                  Expanded(child: Text(widget.title, style: AppText.h3)),
                  if (widget.allowClear && widget.selected != null) TextLink('Clear', onTap: () => Navigator.pop(context, -1)),
                ],
              ),
            ),
            if (widget.items.length > 8)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: SearchBox(hint: 'Search', autofocus: false, onChanged: (v) => setState(() => _q = v)),
              ),
            Expanded(
              child: shown.isEmpty
                  ? const EmptyState(icon: AppIcons.search, title: 'No matches', message: 'Try another word.')
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                      itemCount: shown.length,
                      itemBuilder: (_, i) {
                        final it = shown[i];
                        final on = it.id == widget.selected;
                        return ListTile(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
                          selected: on,
                          selectedTileColor: AppColors.brandSofter,
                          title: Text(
                            it.label,
                            style: AppText.bodyLarge.copyWith(color: on ? AppColors.primaryDark : AppColors.ink, fontWeight: on ? FontWeight.w600 : null),
                          ),
                          trailing: on ? const Icon(AppIcons.tickCircle, color: AppColors.primary, size: 20) : null,
                          onTap: () => Navigator.pop(context, it.id),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Date of birth and other dates: opens the calendar, shows "12 Mar 1994".
class DateField extends StatelessWidget {
  const DateField({super.key, required this.label, required this.value, required this.onChanged, this.first, this.last, this.error, this.helper, this.required = false});
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final DateTime? first;
  final DateTime? last;
  final String? error;
  final String? helper;
  final bool required;
  @override
  Widget build(BuildContext context) => FieldShell(
    label: label,
    required: required,
    error: error,
    helper: helper,
    child: Semantics(
      container: true,
      button: true,
      label: '$label: ${value == null ? 'not chosen' : fmtDate(value!.toIso8601String())}',
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md + 2),
        onTap: () async {
          final now = DateTime.now();
          final lastDate = last ?? now;
          final d = await showDatePicker(
            context: context,
            initialDate: value ?? (lastDate.isBefore(now) ? lastDate : now),
            firstDate: first ?? DateTime(1940),
            lastDate: lastDate,
            initialEntryMode: DatePickerEntryMode.calendar,
          );
          if (d != null) onChanged(d);
        },
        child: _FieldBox(
          error: error != null,
          child: Row(
            children: [
              const Icon(AppIcons.calendar, size: 20, color: AppColors.textSecondary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(value == null ? 'Choose a date' : fmtDate(value!.toIso8601String()), style: AppText.bodyLarge.copyWith(color: value == null ? AppColors.textTertiary : AppColors.ink)),
              ),
              if (value != null && !required)
                InkWell(
                  onTap: () => onChanged(null),
                  child: const Icon(AppIcons.close, size: 18, color: AppColors.textSecondary),
                )
              else
                const Icon(AppIcons.arrowDown, size: 18, color: AppColors.textSecondary),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Label (with optional red *), the field, then the error or helper text.
class FieldShell extends StatelessWidget {
  const FieldShell({super.key, required this.label, required this.child, this.required = false, this.error, this.helper});
  final String label;
  final Widget child;
  final bool required;
  final String? error;
  final String? helper;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      RequiredLabel(label, required: required),
      const SizedBox(height: 8),
      child,
      if (error != null) ...[
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 1),
              child: Icon(AppIcons.info, size: 14, color: AppColors.error),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(error!, style: AppText.bodySmall.copyWith(color: AppColors.errorFg)),
            ),
          ],
        ),
      ] else if (helper != null) ...[
        const SizedBox(height: 6),
        Text(helper!, style: AppText.bodySmall.copyWith(color: AppColors.textTertiary)),
      ],
    ],
  );
}

class RequiredLabel extends StatelessWidget {
  const RequiredLabel(this.label, {super.key, this.required = false});
  final String label;
  final bool required;
  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(text: label, style: AppText.label),
        if (required)
          TextSpan(
            text: ' *',
            style: AppText.label.copyWith(color: AppColors.error),
          ),
      ],
    ),
    semanticsLabel: required ? '$label, required' : label,
  );
}

class _FieldBox extends StatelessWidget {
  const _FieldBox({required this.child, this.error = false});
  final Widget child;
  final bool error;
  @override
  Widget build(BuildContext context) => Container(
    height: 52,
    padding: const EdgeInsets.symmetric(horizontal: 14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AppRadius.md + 2),
      border: Border.all(color: error ? AppColors.error : AppColors.border, width: error ? 1.5 : 1),
    ),
    child: child,
  );
}

// ───────────────────────────── Page pieces ─────────────────────────────

/// Big title + subtitle at the top of a tab, with an optional action on the right.
class TabHeader extends StatelessWidget {
  const TabHeader({super.key, required this.title, required this.subtitle, this.trailing});
  final String title;
  final String subtitle;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppText.h1),
              Text(subtitle, style: AppText.body.copyWith(color: AppColors.textSecondary)),
            ],
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// White panel stuck to the bottom with a short note and the main action (Figma "sticky footer").
class BottomActionBar extends StatelessWidget {
  const BottomActionBar({super.key, required this.child, this.note, this.noteIcon});
  final Widget child;
  final String? note;
  final IconData? noteIcon;
  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xxxl)),
      boxShadow: AppShadows.nav,
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (note != null) ...[
              Row(
                children: [
                  Icon(noteIcon ?? AppIcons.info, size: 16, color: AppColors.textSecondary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(note!, style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            child,
          ],
        ),
      ),
    ),
  );
}

/// Small grey icon + text (e.g. "8 yrs exp.", "Egypt").
class MetaItem extends StatelessWidget {
  const MetaItem(this.icon, this.text, {super.key});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 15, color: AppColors.textSecondary),
      const SizedBox(width: 5),
      Flexible(
        child: Text(
          text,
          style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ],
  );
}

/// Coloured note box (warning / info / error / success) with an icon.
class NoteBox extends StatelessWidget {
  const NoteBox({super.key, required this.text, this.tone = Tone.info, this.icon, this.title});
  final String text;
  final String? title;
  final Tone tone;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final (fg, bg, _) = toneColors(tone);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: fg.withValues(alpha: 0.18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon ?? AppIcons.info, size: 18, color: fg),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null) Text(title!, style: AppText.label.copyWith(color: fg)),
                Text(text, style: AppText.bodySmall.copyWith(color: fg, height: 1.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Pale-blue gradient card used at the top of detail screens.
class HeroCard extends StatelessWidget {
  const HeroCard({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFEEF0FE), Color(0xFFE4E8FD)]),
      borderRadius: BorderRadius.circular(AppRadius.xl),
      border: Border.all(color: AppColors.brandBorder),
    ),
    child: child,
  );
}

/// "47 : 59 : 12" hours/minutes/seconds boxes with a bar showing how much of the 72 h is left.
class CountdownPanel extends StatefulWidget {
  const CountdownPanel({super.key, required this.startedAt, required this.expiresAt, required this.title, this.subtitle});
  final dynamic startedAt;
  final dynamic expiresAt;
  final String title;
  final String? subtitle;
  @override
  State<CountdownPanel> createState() => _CountdownPanelState();
}

class _CountdownPanelState extends State<CountdownPanel> {
  late final Timer _t = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final end = parseDate(widget.expiresAt);
    final start = parseDate(widget.startedAt);
    var left = end == null ? Duration.zero : end.difference(DateTime.now());
    if (left.isNegative) left = Duration.zero;
    final total = (end != null && start != null) ? end.difference(start).inSeconds : 72 * 3600;
    final frac = total <= 0 ? 0.0 : (left.inSeconds / total).clamp(0.0, 1.0);
    final urgent = left.inHours < 12;
    final color = urgent ? AppColors.warningFg : AppColors.primaryDark;
    String two(int n) => n.toString().padLeft(2, '0');
    Widget box(String v, String l) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(color: urgent ? AppColors.warningBg : AppColors.brandSofter, borderRadius: BorderRadius.circular(AppRadius.md)),
        child: Column(
          children: [
            Text(v, style: AppText.numLarge.copyWith(color: color)),
            Text(l, style: AppText.caption.copyWith(color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
    Widget colon() => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Text(':', style: AppText.h3.copyWith(color: AppColors.textTertiary)),
    );
    return Semantics(
      label: '${widget.title}: ${left.inHours} hours ${left.inMinutes % 60} minutes left',
      excludeSemantics: true,
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconBadge(AppIcons.timerStart, tone: urgent ? Tone.warning : Tone.brand, size: 38),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.title, style: AppText.labelLarge),
                      if (widget.subtitle != null) Text(widget.subtitle!, style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(children: [box(two(left.inHours), 'Hours'), colon(), box(two(left.inMinutes % 60), 'Minutes'), colon(), box(two(left.inSeconds % 60), 'Seconds')]),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(value: frac, minHeight: 6, backgroundColor: AppColors.muted, color: urgent ? AppColors.warning : AppColors.primary),
            ),
          ],
        ),
      ),
    );
  }
}

/// Segmented bar: done steps solid, the current one outlined, the rest grey.
class StepBar extends StatelessWidget {
  const StepBar({super.key, required this.total, required this.done});
  final int total;
  final int done;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < total; i++) ...[
        if (i > 0) const SizedBox(width: 4),
        Expanded(
          child: Container(
            height: 7,
            decoration: BoxDecoration(
              color: i < done ? AppColors.primary : (i == done ? Colors.white : AppColors.muted),
              borderRadius: BorderRadius.circular(99),
              border: i == done ? Border.all(color: AppColors.primary, width: 1.2) : null,
            ),
          ),
        ),
      ],
    ],
  );
}

/// Wrap of small soft chips (skills).
class TagWrap extends StatelessWidget {
  const TagWrap(this.tags, {super.key, this.onRemove});
  final List<String> tags;
  final ValueChanged<String>? onRemove;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final t in tags)
        Container(
          padding: EdgeInsets.fromLTRB(12, 6, onRemove == null ? 12 : 6, 6),
          decoration: BoxDecoration(
            color: AppColors.brandSofter,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: AppColors.brandBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(t, style: AppText.label.copyWith(color: AppColors.primaryDark)),
              if (onRemove != null) ...[
                const SizedBox(width: 4),
                InkWell(
                  onTap: () => onRemove!(t),
                  customBorder: const CircleBorder(),
                  child: Semantics(
                    label: 'Remove $t',
                    button: true,
                    child: const Icon(AppIcons.close, size: 16, color: AppColors.primaryDark),
                  ),
                ),
              ],
            ],
          ),
        ),
    ],
  );
}

/// Three-dots menu for secondary actions on detail screens.
class MoreMenu extends StatelessWidget {
  const MoreMenu({super.key, required this.items});
  final List<(String, IconData, VoidCallback, bool)> items; // label, icon, action, danger
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(AppRadius.md),
    child: PopupMenuButton<int>(
      tooltip: 'More actions',
      icon: const Icon(AppIcons.more, color: AppColors.ink),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
      color: Colors.white,
      onSelected: (i) => items[i].$3(),
      itemBuilder: (_) => [
        for (var i = 0; i < items.length; i++)
          PopupMenuItem(
            value: i,
            child: Row(
              children: [
                Icon(items[i].$2, size: 20, color: items[i].$4 ? AppColors.error : AppColors.ink),
                const SizedBox(width: 10),
                Text(items[i].$1, style: AppText.body.copyWith(color: items[i].$4 ? AppColors.errorFg : AppColors.ink)),
              ],
            ),
          ),
      ],
    ),
  );
}

int ageFrom(dynamic dob) {
  final d = parseDate(dob);
  if (d == null) return 0;
  final now = DateTime.now();
  var a = now.year - d.year;
  if (now.month < d.month || (now.month == d.month && now.day < d.day)) a--;
  return a;
}

/// One count in a summary card; tapping filters the list.
class CountCell extends StatelessWidget {
  const CountCell(this.label, this.value, this.dot, {super.key, this.onTap});
  final String label;
  final int? value;
  final Color? dot;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      container: true,
      button: onTap != null,
      label: '$label: ${value ?? 'loading'}',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (dot != null) ...[
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 4),
                ],
                Flexible(
                  child: Text(
                    label,
                    style: AppText.caption.copyWith(color: AppColors.textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            value == null ? const Skeleton(width: 28, height: 20) : Text(fmtNumber(value), style: AppText.h3),
          ],
        ),
      ),
    ),
  );
}
