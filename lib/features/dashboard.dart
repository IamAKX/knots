import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/fmt.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../data/store.dart';
import 'module_screen.dart';
import 'modules.dart' as mod;

double _sum(Iterable<Rec> l, String k) => l.fold(0.0, (a, r) => a + r.n(k));
int _heads(Iterable<Rec> l) =>
    l.fold(0, (a, r) => a + r.n('adults').round() + r.n('kids').round());

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wed = ref.watch(weddingProvider).value;
    final exp = listOf(ref, 'expenses');
    final guests = listOf(ref, 'guests');
    final gifts = listOf(ref, 'gifts');
    final tasks = listOf(ref, 'tasks');
    final budget = listOf(ref, 'budget');
    final session = ref.watch(sessionProvider);

    final planned = _sum(budget, 'planned');
    final total = (wed?.n('totalBudget') ?? 0) > 0
        ? wed!.n('totalBudget')
        : planned;
    final spent = _sum(exp, 'paid');
    final due = _sum(exp, 'amount') - spent;

    // category slices
    final byCat = <String, double>{};
    for (final e in exp) {
      final c = e.s('category').isEmpty ? 'Misc' : e.s('category');
      byCat[c] = (byCat[c] ?? 0) + e.n('paid');
    }
    final catKeys = byCat.keys.toList()
      ..sort((a, b) => byCat[b]!.compareTo(byCat[a]!));
    final catSlices = [
      for (var i = 0; i < catKeys.length; i++)
        Slice(catKeys[i], byCat[catKeys[i]]!, K.chart[i % K.chart.length]),
    ];

    double bySide(Iterable<Rec> l, String s, String k) =>
        _sum(l.where((r) => r.side == s), k);
    List<Slice> sideSlices(double Function(String) f) => [
      for (final s in const ['groom', 'bride', 'shared'])
        Slice(K.sideLabel(s), f(s), K.sideColor(s)),
    ];

    final rsvp = <String, double>{};
    for (final g in guests) {
      rsvp[g.s('status').isEmpty ? 'Not invited' : g.s('status')] =
          (rsvp[g.s('status').isEmpty ? 'Not invited' : g.s('status')] ?? 0) +
          (g.n('adults') + g.n('kids'));
    }
    final rsvpSlices = [
      for (final s in const ['Confirmed', 'Invited', 'Not invited', 'Declined'])
        Slice(s, rsvp[s] ?? 0, mod.statusColor(s)),
    ];

    final open = tasks.where((t) => t.s('status') != 'Done').toList()
      ..sort(
        (a, b) => (a.dt('due') ?? DateTime(2100)).compareTo(
          b.dt('due') ?? DateTime(2100),
        ),
      );

    final me = session?.name.isNotEmpty == true ? session!.name : null;

    return PageFrame(
      title: me == null ? 'Overview' : 'Hello, $me',
      subtitle: 'Here is where your wedding stands today',
      children: [
        _Hero(wed: wed, total: total, spent: spent),
        const SizedBox(height: 14),
        _QuickActions(ref: ref),
        const SizedBox(height: 18),
        Tiles(
          min: 130,
          children: [
            StatTile(
              label: 'Total budget',
              value: moneyShort(total),
              icon: Icons.account_balance_wallet_rounded,
            ),
            StatTile(
              label: 'Spent',
              value: moneyShort(spent),
              icon: Icons.north_east_rounded,
              color: const Color(0xFFC06C52),
              sub: '${moneyShort(due)} pending',
            ),
            StatTile(
              label: 'Remaining',
              value: moneyShort(total - spent),
              icon: Icons.savings_rounded,
              color: total - spent < 0
                  ? const Color(0xFFC0443C)
                  : const Color(0xFF4E9A6B),
            ),
            StatTile(
              label: 'Guests',
              value: '${_heads(guests)}',
              icon: Icons.groups_rounded,
              color: K.groom,
              sub:
                  '${_heads(guests.where((g) => g.s('status') == 'Confirmed'))} confirmed',
            ),
          ],
        ),
        SectionTitle(
          'Shopping prices',
          trailing: TextButton(
            onPressed: () => context.go('/shopping'),
            child: const Text('See items'),
          ),
        ),
        ShoppingPriceCard(listOf(ref, 'purchases')),
        const SectionTitle('Spending'),
        Tiles(
          min: 320,
          children: [
            _ChartCard(
              title: 'By category',
              child: Donut(slices: catSlices, centerLabel: 'Spent'),
            ),
            _ChartCard(
              title: 'By side',
              child: Donut(
                slices: sideSlices((s) => bySide(exp, s, 'paid')),
                centerLabel: 'Spent',
              ),
            ),
          ],
        ),
        const SizedBox(height: K.gap),
        _ChartCard(
          title: 'Spending over time',
          trailing: Text(
            'cumulative',
            style: context.tt.bodySmall?.copyWith(color: context.muted),
          ),
          child: _TimeLine(exp),
        ),
        const SizedBox(height: K.gap),
        _ChartCard(
          title: 'Groom vs Bride',
          trailing: const Legend(),
          child: Column(
            children: [
              SplitBar(
                label: 'Money spent',
                groom: bySide(exp, 'groom', 'paid'),
                bride: bySide(exp, 'bride', 'paid'),
              ),
              const SizedBox(height: 18),
              SplitBar(
                label: 'Guests invited',
                groom: _heads(guests.where((g) => g.side == 'groom'))
                    .toDouble(),
                bride: _heads(guests.where((g) => g.side == 'bride'))
                    .toDouble(),
                fmt: (v) => '${v.round()}',
              ),
              const SizedBox(height: 18),
              SplitBar(
                label: 'Gifts received',
                groom: bySide(gifts, 'groom', 'value'),
                bride: bySide(gifts, 'bride', 'value'),
              ),
              const SizedBox(height: 18),
              SplitBar(
                label: 'Tasks completed',
                groom: tasks
                    .where((t) => t.side == 'groom' && t.s('status') == 'Done')
                    .length
                    .toDouble(),
                bride: tasks
                    .where((t) => t.side == 'bride' && t.s('status') == 'Done')
                    .length
                    .toDouble(),
                fmt: (v) => '${v.round()}',
              ),
            ],
          ),
        ),
        const SectionTitle('Guests & gifts'),
        Tiles(
          min: 270,
          children: [
            _ChartCard(
              title: 'RSVP status',
              child: Donut(
                slices: rsvpSlices,
                centerLabel: 'People',
                formatter: (v) => '${v.round()}',
              ),
            ),
            _ChartCard(
              title: 'Guests by side',
              child: Donut(
                slices: sideSlices(
                  (s) => _heads(guests.where((g) => g.side == s)).toDouble(),
                ),
                centerLabel: 'People',
                formatter: (v) => '${v.round()}',
              ),
            ),
            _ChartCard(
              title: 'Gifts by side',
              child: Donut(
                slices: sideSlices((s) => bySide(gifts, s, 'value')),
                centerLabel: 'Gifts',
              ),
            ),
          ],
        ),
        const SectionTitle('Budget check'),
        _BudgetBars(budget: budget, exp: exp),
        SectionTitle(
          'Coming up',
          trailing: TextButton(
            onPressed: () => context.go('/tasks'),
            child: const Text('See all'),
          ),
        ),
        if (open.isEmpty)
          AppCard(
            child: Text(
              'Nothing pending. Enjoy the calm.',
              style: context.tt.bodyMedium?.copyWith(color: context.muted),
            ),
          )
        else
          for (final t in open.take(4))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                onTap: () => showRecordForm(context, ref, mod.tasks, rec: t),
                child: Row(
                  children: [
                    Container(
                      width: 4,
                      height: 34,
                      decoration: BoxDecoration(
                        color: K.sideColor(t.side),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.s('title'),
                            style: context.tt.titleMedium,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            mod.tasks.sub(t),
                            style: context.tt.bodySmall?.copyWith(
                              color: context.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SideChip(t.side, small: true),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

/// Live days / hours / minutes / seconds until the wedding day begins.
class Countdown extends StatefulWidget {
  const Countdown(this.date, {super.key, this.now = DateTime.now});
  final DateTime date;
  final DateTime Function() now;

  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Stand still while another tab is showing.
    _timer?.cancel();
    if (TickerMode.valuesOf(context).enabled) _schedule();
  }

  /// Ticks just after each clock second, so no second is skipped or repeated.
  void _schedule() {
    _timer = Timer(Duration(milliseconds: 1005 - widget.now().millisecond), () {
      setState(() {});
      _schedule();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFE3C58A);
    final now = widget.now();
    // The saved date can carry a time of day; count to the start of that day.
    final d = widget.date;
    final day = DateTime(d.year, d.month, d.day);
    final left = day.difference(now);
    if (left <= Duration.zero) {
      final today = DateTime(now.year, now.month, now.day) == day;
      return Text(
        today ? 'Today is the day!' : 'Married',
        style: context.tt.displayMedium?.copyWith(color: gold),
      );
    }
    final h = left.inHours % 24, m = left.inMinutes % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    // Under an open form or dialog, tick without sliding to keep typing smooth.
    final slide = ModalRoute.isCurrentOf(context) ?? true;
    final parts = [
      ('${left.inDays}', 'Days'),
      (two(h), 'Hours'),
      (two(m), 'Mins'),
      (two(left.inSeconds % 60), 'Secs'),
    ];
    return Semantics(
      label: '${left.inDays} days, $h hours and $m minutes to go',
      excludeSemantics: true,
      child: Row(
        children: [
          for (var i = 0; i < parts.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .07),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: _SlidingNumber(
                        parts[i].$1,
                        slide: slide,
                        style: context.tt.headlineLarge?.copyWith(
                          color: gold,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      parts[i].$2,
                      style: context.tt.bodySmall?.copyWith(
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A number whose changed digits slide down: the new digit drops in from above
/// while the old one leaves below.
class _SlidingNumber extends StatelessWidget {
  const _SlidingNumber(this.text, {this.slide = true, this.style});
  final String text;
  final bool slide;
  final TextStyle? style;

  static const _curve = Curves.easeOutCubic;

  @override
  Widget build(BuildContext context) {
    final still = !slide || MediaQuery.disableAnimationsOf(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < text.length; i++)
          ClipRect(
            // Keyed from the right, so units stay units when 100 becomes 99.
            key: ValueKey(text.length - i),
            child: AnimatedSwitcher(
              duration: still
                  ? Duration.zero
                  : const Duration(milliseconds: 300),
              switchInCurve: _curve,
              switchOutCurve: _curve.flipped,
              transitionBuilder: (child, a) => AnimatedBuilder(
                animation: a,
                child: child,
                builder: (_, child) => FractionalTranslation(
                  translation: Offset(
                    0,
                    a.status == AnimationStatus.reverse
                        ? 1 - a.value
                        : a.value - 1,
                  ),
                  child: child,
                ),
              ),
              child: Text(text[i], key: ValueKey(text[i]), style: style),
            ),
          ),
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.wed, required this.total, required this.spent});
  final Rec? wed;
  final double total, spent;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF26323A);
    const gold = Color(0xFFE3C58A);
    final g = wed?.s('groomName') ?? 'Groom';
    final b = wed?.s('brideName') ?? 'Bride';
    final pct = total == 0 ? 0.0 : spent / total;
    final wide = context.wide;
    final names = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'WEDDING OF',
          style: context.tt.labelSmall?.copyWith(color: gold, letterSpacing: 2),
        ),
        const SizedBox(height: 10),
        Text(
          '$b & $g',
          style: (wide ? context.tt.displayMedium : context.tt.headlineLarge)
              ?.copyWith(color: Colors.white),
        ),
        const SizedBox(height: 6),
        Text(
          [
            if (wed?.dt('date') != null) dateShort(wed!.dt('date')!),
            if ((wed?.s('city') ?? '').isNotEmpty) wed!.s('city'),
          ].join(' · '),
          style: context.tt.bodyMedium?.copyWith(color: Colors.white70),
        ),
      ],
    );
    final date = wed?.dt('date');
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: Container(
        color: ink,
        padding: EdgeInsets.all(wide ? 32 : 22),
        child: Stack(
          children: [
            Positioned(
              right: -60,
              top: -80,
              child: Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: gold.withValues(alpha: .22),
                    width: 1.5,
                  ),
                ),
              ),
            ),
            Positioned(
              right: -20,
              top: -40,
              child: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: gold.withValues(alpha: .15),
                    width: 1.5,
                  ),
                ),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LayoutBuilder(
                  builder: (_, box) => date == null
                      ? names
                      : box.maxWidth >= 620
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(child: names),
                            const SizedBox(width: 24),
                            SizedBox(width: 312, child: Countdown(date)),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            names,
                            const SizedBox(height: 18),
                            Countdown(date),
                          ],
                        ),
                ),
                const SizedBox(height: 24),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: pct.clamp(0, 1).toDouble(),
                    minHeight: 6,
                    backgroundColor: Colors.white12,
                    color: pct > 1 ? const Color(0xFFE57373) : gold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  total == 0
                      ? 'Set your budget in Settings'
                      : '${moneyShort(spent)} spent of ${moneyShort(total)}  ·  ${(pct * 100).round()}%',
                  style: context.tt.bodySmall?.copyWith(color: Colors.white70),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Total estimated vs actual shopping price: red when over, green when under.
class ShoppingPriceCard extends StatelessWidget {
  const ShoppingPriceCard(this.items, {super.key});
  final List<Rec> items;

  @override
  Widget build(BuildContext context) {
    final t = shopTotals(items);
    final muted = context.tt.bodySmall?.copyWith(color: context.muted);
    if (t.compared == 0) {
      return AppCard(
        child: Text(
          t.listed > 0
              ? 'Estimated ${money(t.listed)} in total. Add actual prices to '
                    'see if you are over or under.'
              : 'Add estimated and actual prices to your shopping items to '
                    'compare them here.',
          style: context.tt.bodyMedium?.copyWith(color: context.muted),
        ),
      );
    }
    final diff = t.actual - t.estimated;
    final color = diff > 0
        ? const Color(0xFFC0443C)
        : diff < 0
        ? const Color(0xFF4E9A6B)
        : context.muted;
    final pct = (diff.abs() / t.estimated * 100).round();
    Widget figure(String label, double v, [Color? c]) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: muted),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              money(v),
              style: context.tt.headlineSmall?.copyWith(color: c),
            ),
          ),
        ],
      ),
    );
    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              figure('Estimated', t.estimated),
              const SizedBox(width: 16),
              figure('Actual', t.actual, diff == 0 ? null : color),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              if (diff != 0) ...[
                Icon(
                  diff > 0
                      ? Icons.arrow_upward_rounded
                      : Icons.arrow_downward_rounded,
                  size: 18,
                  color: color,
                ),
                const SizedBox(width: 4),
              ],
              Expanded(
                child: Text(
                  diff == 0
                      ? 'Exactly on estimate'
                      : '${money(diff.abs())} '
                            '${diff > 0 ? 'over' : 'under'} estimate'
                            '${pct > 0 ? ' ($pct%)' : ''}',
                  style: context.tt.titleSmall?.copyWith(color: color),
                ),
              ),
            ],
          ),
          if (t.compared < items.length) ...[
            const SizedBox(height: 6),
            Text(
              'Compares the ${t.compared} of ${items.length} items with both '
              'prices. Whole list estimate: ${money(t.listed)}.',
              style: muted,
            ),
          ],
        ],
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.ref});
  final WidgetRef ref;
  @override
  Widget build(BuildContext context) {
    final items = [
      ('Item', Icons.add_shopping_cart_rounded, mod.purchases),
      ('Guest', Icons.person_add_alt_1_rounded, mod.guests),
      ('Task', Icons.add_task_rounded, mod.tasks),
      ('Gift', Icons.card_giftcard_rounded, mod.gifts),
    ];
    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: AppCard(
              padding: const EdgeInsets.symmetric(vertical: 12),
              onTap: () => showRecordForm(context, ref, items[i].$3),
              child: Column(
                children: [
                  Icon(items[i].$2, size: 22, color: context.accent),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '+ ${items[i].$1}',
                        style: context.tt.labelMedium,
                        maxLines: 1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.title, required this.child, this.trailing});
  final String title;
  final Widget child;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: context.tt.titleMedium)),
            if (trailing != null) trailing!,
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: Center(child: child),
        ),
      ],
    ),
  );
}

class _TimeLine extends StatelessWidget {
  const _TimeLine(this.exp);
  final List<Rec> exp;
  @override
  Widget build(BuildContext context) {
    final payments = exp.where((e) => e.n('paid') > 0);
    if (payments.isEmpty) {
      return SizedBox(
        height: 140,
        child: Center(
          child: Text(
            'Payments will show the trend here',
            style: context.tt.bodyMedium?.copyWith(color: context.muted),
          ),
        ),
      );
    }
    final byMonth = <DateTime, double>{};
    for (final e in payments) {
      final d = e.dt('date') ?? e.created;
      final k = DateTime(d.year, d.month);
      byMonth[k] = (byMonth[k] ?? 0) + e.n('paid');
    }
    final months = byMonth.keys.toList()..sort();
    var run = 0.0;
    final spots = <FlSpot>[];
    for (var i = 0; i < months.length; i++) {
      run += byMonth[months[i]]!;
      spots.add(FlSpot(i.toDouble(), run));
    }
    if (spots.length == 1) spots.insert(0, FlSpot(-1, 0));
    final off = spots.first.x < 0 ? 1 : 0;
    final c = context.accent;
    final step = (months.length / 5).ceil().clamp(1, 99);
    return Padding(
      padding: const EdgeInsets.only(right: 20),
      child: SizedBox(
        height: 220,
        child: LineChart(
          LineChartData(
            minY: 0,
            gridData: FlGridData(
              drawVerticalLine: false,
              getDrawingHorizontalLine: (_) => FlLine(
                color: context.line,
                strokeWidth: 1,
                dashArray: [4, 4],
              ),
            ),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(),
              rightTitles: const AxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 52,
                  getTitlesWidget: (v, m) => v == m.max || v == m.min && v != 0
                      ? const SizedBox()
                      : Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Text(
                            moneyShort(v),
                            style: context.tt.bodySmall?.copyWith(
                              color: context.muted,
                              fontSize: 10.5,
                            ),
                            textAlign: TextAlign.right,
                          ),
                        ),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  interval: 1,
                  reservedSize: 28,
                  getTitlesWidget: (v, m) {
                    final i = v.toInt() - off;
                    if (v != v.roundToDouble() ||
                        i < 0 ||
                        i >= months.length ||
                        i % step != 0)
                      return const SizedBox();
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        monthKey(months[i]),
                        style: context.tt.bodySmall?.copyWith(
                          color: context.muted,
                          fontSize: 10.5,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            lineTouchData: LineTouchData(
              touchTooltipData: LineTouchTooltipData(
                getTooltipColor: (_) => const Color(0xFF26323A),
                getTooltipItems: (t) => [
                  for (final s in t)
                    LineTooltipItem(
                      money(s.y),
                      const TextStyle(
                        color: Colors.white,
                        fontFamily: 'Roboto',
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                ],
              ),
            ),
            lineBarsData: [
              LineChartBarData(
                spots: spots,
                isCurved: true,
                curveSmoothness: .25,
                preventCurveOverShooting: true,
                color: c,
                barWidth: 3,
                dotData: FlDotData(
                  getDotPainter: (s, p, b, i) => FlDotCirclePainter(
                    radius: 4,
                    color: context.card,
                    strokeWidth: 2.5,
                    strokeColor: c,
                  ),
                ),
                belowBarData: BarAreaData(
                  show: true,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [c.withValues(alpha: .18), c.withValues(alpha: 0)],
                  ),
                ),
              ),
            ],
          ),
          duration: const Duration(milliseconds: 300),
        ),
      ),
    );
  }
}

class _BudgetBars extends StatelessWidget {
  const _BudgetBars({required this.budget, required this.exp});
  final List<Rec> budget, exp;
  @override
  Widget build(BuildContext context) {
    if (budget.isEmpty) {
      return AppCard(
        child: Text(
          'Add budget categories to compare planned vs actual.',
          style: context.tt.bodyMedium?.copyWith(color: context.muted),
        ),
      );
    }
    final rows = budget.toList()
      ..sort((a, b) => b.n('planned').compareTo(a.n('planned')));
    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          for (var i = 0; i < rows.length && i < 6; i++) ...[
            if (i > 0) const SizedBox(height: 16),
            Builder(
              builder: (_) {
                final c = rows[i].s('category');
                final a = exp
                    .where((e) => e.s('category') == c)
                    .fold(0.0, (s, e) => s + e.n('paid'));
                final p = rows[i].n('planned');
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(c, style: context.tt.titleSmall)),
                        Text(
                          '${moneyShort(a)} / ${moneyShort(p)}',
                          style: context.tt.bodySmall?.copyWith(
                            color: a > p
                                ? const Color(0xFFC0443C)
                                : context.muted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ProgressBar(
                      value: p == 0 ? 0 : a / p,
                      color: K.chart[i % K.chart.length],
                    ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
