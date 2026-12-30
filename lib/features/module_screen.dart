import 'package:cloud_firestore/cloud_firestore.dart' hide Field;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/fmt.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../data/store.dart';
import 'modules.dart';

class ModuleScreen extends ConsumerStatefulWidget {
  const ModuleScreen(this.m, {super.key});
  final Module m;
  @override
  ConsumerState<ModuleScreen> createState() => _ModuleScreenState();
}

class _ModuleScreenState extends ConsumerState<ModuleScreen> {
  String _q = '';
  String _side = 'all';
  String _flt = 'all';
  final Set<String> _on = {}; // active Toggle labels

  Module get m => widget.m;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(colProvider(m.col));
    final all = async.value ?? const <Rec>[];
    final stats = m.stats?.call(ref, all) ?? const [];

    var list = all.where((r) {
      if (_side != 'all' && r.side != _side) return false;
      if (_flt != 'all' && m.filterKey != null && r.s(m.filterKey!) != _flt)
        return false;
      for (final t in m.toggles) {
        if (_on.contains(t.label) && !t.test(r)) return false;
      }
      if (_q.isNotEmpty) {
        final hay = r.d.values.whereType<String>().join(' ').toLowerCase();
        if (!hay.contains(_q.toLowerCase())) return false;
      }
      return true;
    }).toList();
    // Open items first for check-off modules
    if (m.toggleKey != null) {
      list.sort((a, b) => (m.isDone(a) ? 1 : 0).compareTo(m.isDone(b) ? 1 : 0));
    }

    return Stack(
      children: [
        PageFrame(
          title: m.title,
          subtitle: m.subtitle,
          actions: [
            if (context.wide && !m.readOnly)
              FilledButton.icon(
                onPressed: () => showRecordForm(context, ref, m),
                icon: const Icon(Icons.add_rounded, size: 20),
                label: Text(m.addLabel),
              ),
          ],
          children: [
            if (stats.isNotEmpty)
              Tiles(
                min: 100,
                children: [
                  for (final s in stats)
                    StatTile(
                      label: s.label,
                      value: s.value,
                      icon: s.icon,
                      color: s.color,
                    ),
                ],
              ),
            const SizedBox(height: 18),
            TextField(
              onChanged: (v) => setState(() => _q = v),
              decoration: InputDecoration(
                hintText: 'Search ${m.title.toLowerCase()}',
                prefixIcon: Icon(Icons.search_rounded, color: context.muted),
                isDense: false,
              ),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  if (m.hasSide)
                    for (final s in const ['all', 'groom', 'bride', 'shared'])
                      _chip(
                        s == 'all' ? 'All' : K.sideLabel(s),
                        _side == s,
                        () => setState(() => _side = s),
                        dot: s == 'all' ? null : K.sideColor(s),
                      ),
                  if (m.filterKey != null) ...[
                    if (m.hasSide) const SizedBox(width: 8),
                    for (final o in ['all', ...m.filterOptions])
                      _chip(
                        o == 'all' ? 'Any status' : o,
                        _flt == o,
                        () => setState(() => _flt = o),
                        outline: true,
                      ),
                  ],
                  if (m.toggles.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    for (final t in m.toggles)
                      _chip(
                        t.label,
                        _on.contains(t.label),
                        () => setState(
                          () => _on.contains(t.label)
                              ? _on.remove(t.label)
                              : _on.add(t.label),
                        ),
                        icon: t.icon,
                        outline: true,
                      ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (m.countLabel != null && all.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Text(
                  m.countLabel!(list),
                  style: context.tt.labelLarge?.copyWith(color: context.muted),
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (async.isLoading && all.isEmpty)
              const SkeletonList()
            else if (list.isEmpty)
              AppCard(
                child: EmptyState(
                  icon: m.icon,
                  title: all.isEmpty ? 'Nothing here yet' : 'No matches',
                  text: all.isEmpty
                      ? m.emptyText
                      : 'Try a different search or filter.',
                  action: all.isEmpty && !m.readOnly
                      ? FilledButton.icon(
                          onPressed: () => showRecordForm(context, ref, m),
                          icon: const Icon(Icons.add_rounded),
                          label: Text(m.addLabel),
                        )
                      : null,
                ),
              )
            else
              for (final r in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _Row(m, r),
                ),
          ],
        ),
        if (!context.wide && !m.readOnly)
          Positioned(
            right: 18,
            bottom: 18,
            child: FloatingActionButton.extended(
              onPressed: () => showRecordForm(context, ref, m),
              icon: const Icon(Icons.add_rounded),
              label: Text(m.addLabel),
            ),
          ),
      ],
    );
  }

  Widget _chip(
    String label,
    bool sel,
    VoidCallback onTap, {
    Color? dot,
    IconData? icon,
    bool outline = false,
  }) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: sel
              ? context.accent
              : (outline ? Colors.transparent : context.soft),
          border: Border.all(
            color: sel
                ? context.accent
                : (outline ? context.line : Colors.transparent),
          ),
          borderRadius: BorderRadius.circular(30),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dot != null) ...[
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
            ],
            if (icon != null) ...[
              Icon(
                icon,
                size: 15,
                color: sel
                    ? Theme.of(context).colorScheme.onPrimary
                    : context.muted,
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: context.tt.labelMedium?.copyWith(
                color: sel
                    ? Theme.of(context).colorScheme.onPrimary
                    : context.ink,
                fontWeight: sel ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Row extends ConsumerWidget {
  const _Row(this.m, this.r);
  final Module m;
  final Rec r;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final done = m.isDone(r);
    final badge = m.badge?.call(r);
    final marks = m.marks?.call(r) ?? const <Mark>[];
    final sub = m.sub(r);
    final trailing = m.trailing?.call(r);
    final delta = m.delta?.call(r);
    final sc = K.sideColor(r.side);
    return Dismissible(
      key: ValueKey(r.id),
      direction: m.readOnly
          ? DismissDirection.none
          : DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        decoration: BoxDecoration(
          color: const Color(0xFFC0443C),
          borderRadius: BorderRadius.circular(K.r),
        ),
        child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
      ),
      confirmDismiss: (_) =>
          confirmDelete(context, m.title_(r), note: _deleteNote(m, r)),
      onDismissed: (_) {
        ref.read(repoProvider).remove(m.col, r.id);
        toast(
          context,
          'Deleted',
          action: 'Undo',
          onAction: () => ref.read(repoProvider).restore(m.col, r),
        );
      },
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
        onTap: m.readOnly
            ? null
            : () => showRecordForm(context, ref, m, rec: r),
        child: Row(
          children: [
            if (m.toggleKey != null)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Checkbox(
                  value: done,
                  onChanged: (v) async {
                    final on = v == true;
                    double? actual;
                    final shop = m.id == 'shopping';
                    // Paying in full needs the real price.
                    if (shop && on && r.n('actual') <= 0) {
                      actual = await _askActual(context, r);
                      if (actual == null) return;
                    }
                    await ref.read(repoProvider).update(m.col, r.id, {
                      m.toggleKey!: on
                          ? m.toggleOn
                          // Unticking keeps any advance already recorded.
                          : shop && r.n('advance') > 0
                          ? partPaid
                          : m.toggleOff,
                      if (shop) 'purchased': on,
                      'actual': ?actual,
                    }, before: r);
                  },
                ),
              )
            else
              Container(
                width: 42,
                height: 42,
                margin: const EdgeInsets.only(right: 12),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: sc.withValues(alpha: .15),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  m.title_(r).isEmpty ? '?' : m.title_(r)[0].toUpperCase(),
                  style: context.tt.titleMedium?.copyWith(
                    color: context.dark ? sc : Color.lerp(sc, Colors.black, .3),
                  ),
                ),
              ),
            Expanded(
              child: Opacity(
                opacity: done ? .5 : 1,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      m.title_(r),
                      style: context.tt.titleMedium?.copyWith(
                        decoration: done ? TextDecoration.lineThrough : null,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (sub.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        sub,
                        style: context.tt.bodySmall?.copyWith(
                          color: context.muted,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (m.hasSide) SideChip(r.side, small: true),
                        if (badge != null) Pill(badge.text, badge.color),
                        for (final k in marks)
                          Tooltip(
                            message: k.tooltip,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: k.color.withValues(alpha: .15),
                                borderRadius: BorderRadius.circular(30),
                              ),
                              child: Icon(k.icon, size: 14, color: k.color),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 10),
              // Small phones stack the delta so the item name keeps its room.
              Flex(
                direction: MediaQuery.sizeOf(context).width < 380
                    ? Axis.vertical
                    : Axis.horizontal,
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: MediaQuery.sizeOf(context).width < 380
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.center,
                spacing: 4,
                children: [
                  Text(trailing, style: context.tt.titleMedium),
                  if (delta != null) _Delta(delta),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Small red up / green down marker: how far the actual price is from the
/// estimate.
class _Delta extends StatelessWidget {
  const _Delta(this.value);
  final double value;

  @override
  Widget build(BuildContext context) {
    final over = value > 0;
    final color = over ? const Color(0xFFC0443C) : const Color(0xFF4E9A6B);
    final amount = money(value.abs());
    return Semantics(
      label: '$amount ${over ? 'over' : 'under'} estimate',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            over ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
            size: 12,
            color: color,
          ),
          Text(
            amount,
            style: context.tt.labelSmall?.copyWith(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Extra warning when a delete also changes a linked record.
String? _deleteNote(Module m, Rec r) {
  if ((m.col == 'purchases' && shopPaid(r) > 0) ||
      (m.col == 'vendors' && vendorExpenseOf(r).n('amount') > 0)) {
    return 'Its payment will be removed from Expenses too. '
        'You can undo this right after deleting.';
  }
  return null;
}

/// Asks for the actual price of a shopping item; null if cancelled.
Future<double?> _askActual(BuildContext context, Rec r) {
  final est = r.n('estimate');
  final c = TextEditingController(
    text: est > 0
        ? (est == est.roundToDouble() ? est.round().toString() : '$est')
        : '',
  );
  final key = GlobalKey<FormState>();
  double? parse() => double.tryParse(c.text.replaceAll(',', '').trim());
  void submit(BuildContext ctx) {
    if (key.currentState!.validate()) Navigator.pop(ctx, parse());
  }

  return showDialog<double>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Actual price'),
      content: Form(
        key: key,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'What is the full price of "${r.s('item')}"? It will show as paid in Expenses.',
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: c,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Actual price *',
                prefixText: '₹ ',
              ),
              validator: (_) =>
                  (parse() ?? 0) > 0 ? null : 'Enter the amount paid',
              onFieldSubmitted: (_) => submit(ctx),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => submit(ctx),
          child: const Text('Mark paid'),
        ),
      ],
    ),
  ).whenComplete(c.dispose);
}

Future<void> showRecordForm(
  BuildContext context,
  WidgetRef ref,
  Module m, {
  Rec? rec,
}) {
  final body = _Form(m: m, rec: rec);
  if (context.wide) {
    return showDialog(
      context: context,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 720),
          child: body,
        ),
      ),
    );
  }
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => body,
  );
}

class _Form extends ConsumerStatefulWidget {
  const _Form({required this.m, this.rec});
  final Module m;
  final Rec? rec;
  @override
  ConsumerState<_Form> createState() => _FormState();
}

class _FormState extends ConsumerState<_Form> {
  final _key = GlobalKey<FormState>();
  final Map<String, TextEditingController> _c = {};
  final Map<String, dynamic> _v = {};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final r = widget.rec;
    final me = ref.read(sessionProvider);
    for (final f in widget.m.fields) {
      final raw = r?.d[f.key];
      switch (f.type) {
        case FT.text || FT.multiline:
          _c[f.key] = TextEditingController(
            text: (raw ?? f.def ?? '').toString(),
          );
        case FT.number || FT.money:
          final n = raw is num ? raw : (r == null ? f.def : null);
          _c[f.key] = TextEditingController(
            text: n == null || n == 0 && r == null ? '' : _plain(n),
          );
        case FT.side:
          _v[f.key] = raw ?? me?.side ?? 'shared';
        case FT.select:
          _v[f.key] = raw ?? f.def;
        case FT.date:
          _v[f.key] = raw is Timestamp
              ? raw.toDate()
              : (r == null && f.key == 'date' ? DateTime.now() : null);
        case FT.bool:
          _v[f.key] = raw == true;
      }
    }
  }

  String _plain(num n) =>
      n == n.roundToDouble() ? n.round().toString() : n.toString();

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    setState(() => _saving = true);
    final data = <String, dynamic>{};
    for (final f in widget.m.fields) {
      switch (f.type) {
        case FT.text || FT.multiline:
          data[f.key] = _c[f.key]!.text.trim();
        case FT.number || FT.money:
          data[f.key] =
              double.tryParse(_c[f.key]!.text.replaceAll(',', '').trim()) ?? 0;
        case FT.date:
          final d = _v[f.key] as DateTime?;
          data[f.key] = d == null ? null : Timestamp.fromDate(d);
        default:
          data[f.key] = _v[f.key];
      }
    }
    if (widget.m.id == 'shopping') {
      data['purchased'] = data['status'] == fullyPaid;
    }
    final repo = ref.read(repoProvider);
    final nav = Navigator.of(context);
    final msg = ScaffoldMessenger.of(context);
    // Firestore writes resolve from the local cache instantly, then sync.
    final fut = widget.rec == null
        ? repo.add(widget.m.col, data)
        : repo.update(widget.m.col, widget.rec!.id, data, before: widget.rec);
    nav.pop();
    msg.hideCurrentSnackBar();
    msg.showSnackBar(
      SnackBar(
        content: Text(widget.rec == null ? 'Added' : 'Saved'),
        duration: const Duration(seconds: 2),
      ),
    );
    await fut;
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final editing = widget.rec != null;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _key,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      editing ? 'Edit ${m.title.toLowerCase()}' : m.addLabel,
                      style: context.tt.headlineSmall,
                    ),
                  ),
                  if (editing)
                    IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () async {
                        final r = widget.rec!;
                        final repo = ref.read(repoProvider);
                        final msgr = ScaffoldMessenger.of(context);
                        final nav = Navigator.of(context);
                        final ok = await confirmDelete(
                          context,
                          m.title_(r),
                          note: _deleteNote(m, r),
                        );
                        if (!ok) return;
                        nav.pop();
                        repo.remove(m.col, r.id);
                        msgr.hideCurrentSnackBar();
                        msgr.showSnackBar(
                          SnackBar(
                            content: const Text('Deleted'),
                            action: SnackBarAction(
                              label: 'Undo',
                              onPressed: () => repo.restore(m.col, r),
                            ),
                          ),
                        );
                      },
                    ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final f in m.fields)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: _field(f),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(editing ? 'Save changes' : m.addLabel),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  double _num(String k) =>
      double.tryParse(_c[k]!.text.replaceAll(',', '').trim()) ?? 0;

  /// Keeps a shopping item's status and amounts consistent.
  String? _paymentError(String key) {
    final status = _v['status'];
    if (key == 'actual' && status == fullyPaid && _num('actual') <= 0) {
      return 'Enter the amount paid';
    }
    if (key == 'advance' && status == partPaid) {
      final price = _num('actual') > 0 ? _num('actual') : _num('estimate');
      if (_num('advance') <= 0) return 'Enter the advance paid';
      if (price <= 0) return 'Add an estimated or actual price first';
      if (_num('advance') >= price) return 'Covers the price: choose Paid';
    }
    return null;
  }

  Widget _field(Field f) {
    switch (f.type) {
      case FT.text || FT.multiline:
        return TextFormField(
          controller: _c[f.key],
          minLines: f.type == FT.multiline ? 2 : 1,
          maxLines: f.type == FT.multiline ? 4 : 1,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: f.label + (f.req ? ' *' : '')),
          validator: f.req
              ? (v) => (v == null || v.trim().isEmpty) ? 'Required' : null
              : null,
        );
      case FT.number || FT.money:
        return TextFormField(
          controller: _c[f.key],
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          // Typing an advance on an unbought item makes it partially paid;
          // the status dropdown stays in charge otherwise.
          onChanged: f.key == 'advance'
              ? (v) {
                  if (v.trim().isEmpty) return;
                  if (_v['status'] == toBuy) {
                    setState(() => _v['status'] = partPaid);
                  } else if (_v['status'] == 'Shortlisted') {
                    setState(() => _v['status'] = 'Booked');
                  }
                }
              : null,
          decoration: InputDecoration(
            labelText: f.label + (f.req ? ' *' : ''),
            prefixText: f.type == FT.money ? '₹ ' : null,
          ),
          validator: (v) {
            final t = (v ?? '').replaceAll(',', '').trim();
            if (widget.m.id == 'vendors') {
              if (f.key == 'quote' &&
                  _v['status'] == fullyPaid &&
                  _num('quote') <= 0) {
                return 'Enter the amount paid';
              }
              if (f.key == 'advance' &&
                  _v['status'] == 'Shortlisted' &&
                  _num('advance') > 0) {
                return 'Advance paid: set status to Booked';
              }
            }
            if (widget.m.id == 'shopping') {
              final error = _paymentError(f.key);
              if (error != null) return error;
            }
            if (t.isEmpty) return f.req ? 'Required' : null;
            return double.tryParse(t) == null ? 'Enter a number' : null;
          },
        );
      case FT.select:
        return DropdownButtonFormField<String>(
          // Rebuild when the value is changed from another field.
          key: ValueKey('${f.key}:${_v[f.key]}'),
          initialValue: f.options.contains(_v[f.key])
              ? _v[f.key] as String
              : null,
          items: [
            for (final o in f.options)
              DropdownMenuItem(value: o, child: Text(o)),
          ],
          onChanged: (v) => setState(() {
            _v[f.key] = v;
            if (widget.m.id == 'shopping' && v == toBuy) _c['advance']!.clear();
          }),
          decoration: InputDecoration(labelText: f.label),
          borderRadius: BorderRadius.circular(16),
          dropdownColor: context.card,
          validator: f.req ? (v) => v == null ? 'Required' : null : null,
        );
      case FT.side:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                f.label,
                style: context.tt.bodySmall?.copyWith(color: context.muted),
              ),
            ),
            SidePicker(
              value: _v[f.key] as String,
              onChanged: (s) => setState(() => _v[f.key] = s),
            ),
          ],
        );
      case FT.date:
        final d = _v[f.key] as DateTime?;
        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () async {
            final p = await showDatePicker(
              context: context,
              initialDate: d ?? DateTime.now(),
              firstDate: DateTime(2020),
              lastDate: DateTime(2100),
            );
            if (p != null) setState(() => _v[f.key] = p);
          },
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: f.label,
              suffixIcon: const Icon(Icons.calendar_today_rounded, size: 18),
            ),
            child: Text(
              d == null ? 'Not set' : dateShort(d),
              style: context.tt.bodyLarge?.copyWith(
                color: d == null ? context.muted : null,
              ),
            ),
          ),
        );
      case FT.bool:
        return Container(
          decoration: BoxDecoration(
            color: context.soft,
            borderRadius: BorderRadius.circular(14),
          ),
          child: SwitchListTile(
            value: _v[f.key] == true,
            onChanged: (v) => setState(() => _v[f.key] = v),
            title: Text(f.label, style: context.tt.bodyLarge),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        );
    }
  }
}
