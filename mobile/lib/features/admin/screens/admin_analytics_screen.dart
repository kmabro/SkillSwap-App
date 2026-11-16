import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/states.dart';
import '../../../services/repositories/admin_repository.dart';
import '../../../services/repository_providers.dart';

/// Admin → Analytics: KPI cards + charts over a selectable range, all
/// computed client-side from Firestore (web admin panel parity).
class AdminAnalyticsScreen extends ConsumerStatefulWidget {
  const AdminAnalyticsScreen({super.key});

  @override
  ConsumerState<AdminAnalyticsScreen> createState() =>
      _AdminAnalyticsScreenState();
}

class _AdminAnalyticsScreenState extends ConsumerState<AdminAnalyticsScreen> {
  static const _ranges = [7, 14, 30, 90];
  int _rangeDays = 7;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final provider = adminAnalyticsProvider(_rangeDays);
    final analytics = ref.watch(provider);

    return Scaffold(
      appBar: AppBar(title: const Text('Analytics')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Wrap(
              spacing: 8,
              children: [
                for (final days in _ranges)
                  ChoiceChip(
                    label: Text('$days days'),
                    selected: _rangeDays == days,
                    onSelected: (_) => setState(() => _rangeDays = days),
                  ),
              ],
            ),
          ),
          Expanded(
            child: analytics.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorView(
                error: e,
                onRetry: () => ref.invalidate(provider),
              ),
              data: (a) => RefreshIndicator(
                onRefresh: () async => ref.invalidate(provider),
                child: ListView(
                  padding: const EdgeInsets.only(top: 8, bottom: 16),
                  children: [
                    FadeIn(child: _metricsGrid(context, a)),
                    _sectionCard(
                      context,
                      title: 'Requests trend',
                      subtitle:
                          'Exchange requests created per day · max ${_maxCount(
                              a.requestsTrend.map((d) => d.count))}',
                      child: _FilledLineChart(
                        values: [
                          for (final d in a.requestsTrend) d.count.toDouble()
                        ],
                        color: cs.primary,
                      ),
                      axisLabels: _axisLabels(a.rangeStart, a.rangeDays),
                    ),
                    _sectionCard(
                      context,
                      title: 'User growth',
                      subtitle:
                          'New users per day vs cumulative total · '
                          '${a.totalUsers} total',
                      child: _GrowthChart(
                        daily: [for (final d in a.newUsersTrend) d.count],
                        cumulative: a.cumulativeUsers,
                        barColor: cs.secondary,
                        lineColor: cs.primary,
                      ),
                      axisLabels: _axisLabels(a.rangeStart, a.rangeDays),
                    ),
                    _sectionCard(
                      context,
                      title: 'Status distribution',
                      subtitle: 'All-time exchange requests by status group',
                      child: _DoughnutChart(
                        segments: [
                          (
                            color: Colors.amber.shade700,
                            value: a.statusDistribution.pending.toDouble(),
                            label: 'Pending / countered',
                          ),
                          (
                            color: Colors.green,
                            value: a.statusDistribution.accepted.toDouble(),
                            label: 'Accepted / awaiting',
                          ),
                          (
                            color: cs.primary,
                            value: a.statusDistribution.completed.toDouble(),
                            label: 'Completed',
                          ),
                          (
                            color: Colors.redAccent,
                            value: a.statusDistribution.rejected.toDouble(),
                            label: 'Rejected / terminated',
                          ),
                        ],
                      ),
                    ),
                    _sectionCard(
                      context,
                      title: 'Demand vs supply',
                      subtitle: 'Top ${a.topSkills.length} skills by demand '
                          '(wanted) with supply (offered) alongside',
                      child: a.topSkills.isEmpty
                          ? const Padding(
                              padding: EdgeInsets.symmetric(vertical: 20),
                              child: Text('No skill listings yet.'),
                            )
                          : _DemandSupplyBars(skills: a.topSkills),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _metricsGrid(BuildContext context, AdminAnalytics a) {
    final cards = <(IconData, String, int)>[
      (Icons.people_outline, 'Total users', a.totalUsers),
      (Icons.swap_horiz, 'Total requests', a.totalRequests),
      (Icons.done_all_outlined, 'Completed', a.completedExchanges),
      (Icons.podcasts_outlined, 'Active users (15 min)', a.activeUsers),
      (Icons.hourglass_top_outlined, 'Pending requests', a.pendingRequests),
      (Icons.videocam_outlined, 'Active sessions', a.activeSessions),
      (Icons.flag_outlined, 'Total reports', a.totalReports),
      (Icons.school_outlined, 'Total skills', a.totalSkills),
    ];
    return GridView.count(
      crossAxisCount: MediaQuery.of(context).size.width > 420 ? 4 : 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.6,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      children: [
        for (final (icon, label, value) in cards)
          Container(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            padding: const EdgeInsets.all(10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('$value',
                      style: const TextStyle(
                          fontSize: 19, fontWeight: FontWeight.w800)),
                ),
                Text(label,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
      ],
    );
  }

  Widget _sectionCard(
    BuildContext context, {
    required String title,
    required String subtitle,
    required Widget child,
    List<String>? axisLabels,
  }) {
    return FadeIn(
      delay: const Duration(milliseconds: 60),
      child: Card(
        margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(subtitle,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: Colors.grey.shade600)),
              const SizedBox(height: 12),
              child,
              if (axisLabels != null) ...[
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final label in axisLabels)
                      Text(label, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  List<String> _axisLabels(DateTime rangeStart, int days) {
    String fmt(DateTime d) =>
        '${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
    final end = rangeStart.add(Duration(days: days - 1));
    return days <= 14
        ? [fmt(rangeStart), fmt(end)]
        : [fmt(rangeStart), fmt(rangeStart.add(Duration(days: days ~/ 2))),
            fmt(end)];
  }
}

int _maxCount(Iterable<int> values) =>
    values.isEmpty ? 0 : values.reduce(math.max);

/// Filled line chart for daily counts (CustomPainter, no chart deps).
class _FilledLineChart extends StatelessWidget {
  const _FilledLineChart({required this.values, required this.color});

  final List<double> values;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 140,
      child: CustomPaint(
        size: Size.infinite,
        painter: _FilledLinePainter(values: values, color: color),
      ),
    );
  }
}

class _FilledLinePainter extends CustomPainter {
  _FilledLinePainter({required this.values, required this.color});

  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final maxV = math.max(1.0, values.reduce(math.max));
    final n = values.length;
    double dx(int i) =>
        n == 1 ? size.width / 2 : i * (size.width / (n - 1));
    double dy(double v) => size.height - (v / maxV) * (size.height - 8) - 4;

    final line = Path()..moveTo(dx(0), dy(values.first));
    for (var i = 1; i < n; i++) {
      line.lineTo(dx(i), dy(values[i]));
    }

    final fill = Path.from(line)
      ..lineTo(dx(n - 1), size.height)
      ..lineTo(dx(0), size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0.35),
            color.withValues(alpha: 0.04)
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = color
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_FilledLinePainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.color != color;
}

/// New-user bars + cumulative-total line; each series is scaled to its own
/// maximum (the legend notes this) so both stay readable on one canvas.
class _GrowthChart extends StatelessWidget {
  const _GrowthChart({
    required this.daily,
    required this.cumulative,
    required this.barColor,
    required this.lineColor,
  });

  final List<int> daily;
  final List<int> cumulative;
  final Color barColor;
  final Color lineColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _legendSwatch(barColor, 'New users / day'),
            const SizedBox(width: 14),
            _legendSwatch(lineColor, 'Total users'),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 140,
          child: CustomPaint(
            size: Size.infinite,
            painter: _GrowthPainter(
              daily: daily,
              cumulative: cumulative,
              barColor: barColor,
              lineColor: lineColor,
            ),
          ),
        ),
      ],
    );
  }

  Widget _legendSwatch(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(fontSize: 11, color: Colors.grey.shade700)),
      ],
    );
  }
}

class _GrowthPainter extends CustomPainter {
  _GrowthPainter({
    required this.daily,
    required this.cumulative,
    required this.barColor,
    required this.lineColor,
  });

  final List<int> daily;
  final List<int> cumulative;
  final Color barColor;
  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (daily.isEmpty) return;
    final n = daily.length;
    final maxDaily = math.max(1, daily.reduce(math.max));
    final maxCumulative =
        math.max(1.0, cumulative.reduce(math.max).toDouble());
    final slot = size.width / n;
    final barWidth = slot * 0.55;
    final barPaint = Paint()..color = barColor.withValues(alpha: 0.85);

    for (var i = 0; i < n; i++) {
      final h = daily[i] <= 0 ? 0.0 : (daily[i] / maxDaily) * (size.height - 8);
      if (h <= 0) continue;
      final left = i * slot + (slot - barWidth) / 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, size.height - h, barWidth, h),
          const Radius.circular(3),
        ),
        barPaint,
      );
    }

    double dx(int i) => i * slot + slot / 2;
    double dy(int v) =>
        size.height - (v / maxCumulative) * (size.height - 8) - 4;
    final line = Path()..moveTo(dx(0), dy(cumulative.first));
    for (var i = 1; i < n; i++) {
      line.lineTo(dx(i), dy(cumulative[i]));
    }
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = lineColor
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_GrowthPainter oldDelegate) =>
      oldDelegate.daily != daily ||
      oldDelegate.cumulative != cumulative ||
      oldDelegate.barColor != barColor ||
      oldDelegate.lineColor != lineColor;
}

/// Doughnut chart with a total in the hole (CustomPainter).
class _DoughnutChart extends StatelessWidget {
  const _DoughnutChart({required this.segments});

  final List<({Color color, double value, String label})> segments;

  @override
  Widget build(BuildContext context) {
    final total = segments.fold<double>(0, (sum, s) => sum + s.value);
    return Column(
      children: [
        SizedBox(
          height: 160,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: Size.infinite,
                painter: _DoughnutPainter(segments: segments),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(total.round().toString(),
                      style: const TextStyle(
                          fontSize: 24, fontWeight: FontWeight.w800)),
                  Text('requests',
                      style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 14,
          runSpacing: 6,
          children: [
            for (final s in segments)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration:
                        BoxDecoration(color: s.color, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 5),
                  Text('${s.label} · ${s.value.round()}',
                      style: TextStyle(
                          fontSize: 11, color: Colors.grey.shade700)),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

class _DoughnutPainter extends CustomPainter {
  _DoughnutPainter({required this.segments});

  final List<({Color color, double value, String label})> segments;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 2;
    final innerRadius = radius * 0.62;
    final outer = Rect.fromCircle(center: center, radius: radius);
    final inner = Rect.fromCircle(center: center, radius: innerRadius);
    final total = segments.fold<double>(0, (sum, s) => sum + s.value);

    if (total <= 0) {
      canvas.drawCircle(
        center,
        (radius + innerRadius) / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = radius - innerRadius
          ..color = Colors.grey.shade300,
      );
      return;
    }

    var start = -math.pi / 2;
    for (final s in segments) {
      if (s.value <= 0) continue;
      final sweep = s.value / total * 2 * math.pi;
      final path = Path()
        ..arcTo(outer, start, sweep, true)
        ..arcTo(inner, start + sweep, -sweep, true)
        ..close();
      canvas.drawPath(path, Paint()..color = s.color);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DoughnutPainter oldDelegate) =>
      oldDelegate.segments != segments;
}

/// Top skills: demand (wanted, magenta) vs supply (offered, purple) bars on
/// one shared scale so the two counts are directly comparable.
class _DemandSupplyBars extends StatelessWidget {
  const _DemandSupplyBars({required this.skills});

  final List<AdminSkillDemand> skills;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final maxCount = math.max(
        1, skills.reduce((a, b) => a.wanted > b.wanted ? a : b).wanted);

    Widget bar(String label, int value, Color color) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Row(
          children: [
            SizedBox(
                width: 56,
                child: Text(label,
                    style: Theme.of(context).textTheme.bodySmall)),
            const SizedBox(width: 6),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  // Supply can exceed the demand-driven scale maximum.
                  value: (value / maxCount).clamp(0.0, 1.0).toDouble(),
                  minHeight: 8,
                  backgroundColor: color.withValues(alpha: 0.12),
                  valueColor: AlwaysStoppedAnimation(color),
                ),
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
                width: 28,
                child: Text('$value',
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700))),
          ],
        ),
      );
    }

    return Column(
      children: [
        for (final skill in skills)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(skill.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 3),
                bar('Demand', skill.wanted, cs.secondary),
                bar('Supply', skill.offered, cs.primary),
              ],
            ),
          ),
      ],
    );
  }
}
