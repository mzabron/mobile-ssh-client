import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mobile_ssh_client/charts.dart';
import 'package:mobile_ssh_client/theme.dart';

Widget host(Widget child) => MaterialApp(
      home: Scaffold(
        body: Padding(padding: const EdgeInsets.all(20), child: child),
      ),
    );

void main() {
  final t0 = DateTime(2026, 1, 1, 12);

  TimeSeriesChart cpu(List<double?> values, {double? threshold}) =>
      TimeSeriesChart(
        times: [
          for (var i = 0; i < values.length; i++)
            t0.add(Duration(seconds: 30 * i)),
        ],
        series: [ChartSeries('CPU', AppColors.textPrimary, values)],
        window: const Duration(minutes: 15),
        maxY: 100,
        threshold: threshold,
        format: (v) => '${v.toStringAsFixed(0)}%',
        semanticLabel: 'CPU',
      );

  testWidgets('shows a placeholder until there are two samples',
      (tester) async {
    await tester.pumpWidget(host(cpu([40])));
    expect(find.text('Collecting data…'), findsOneWidget);

    await tester.pumpWidget(host(cpu([40, 60])));
    expect(find.text('Collecting data…'), findsNothing);
    expect(find.text('now'), findsOneWidget);
    expect(find.text('−15m'), findsOneWidget);
  });

  testWidgets('touching the chart shows the nearest value until released',
      (tester) async {
    await tester.pumpWidget(host(cpu([10, 20, 30, 95])));
    final chart = find.byType(TimeSeriesChart);
    final right = tester.getTopRight(chart) + const Offset(-2, 60);

    final gesture = await tester.startGesture(right);
    await tester.pump();
    expect(find.text('95%'), findsOneWidget);
    expect(find.text('now'), findsNWidgets(2));

    await gesture.up();
    await tester.pump();
    expect(find.text('95%'), findsNothing);
  });

  testWidgets('ranked bars sort largest first and scale to max',
      (tester) async {
    await tester.pumpWidget(host(const RankedBars(
      valueHeader: 'CPU',
      trailingHeader: 'Mem',
      max: 100,
      items: [
        RankedBarItem('sshd', 1, '1.0%', '0.1%'),
        RankedBarItem('node', 50, '50.0%', '18.4%'),
      ],
    )));
    final node = tester.getTopLeft(find.text('node')).dy;
    final sshd = tester.getTopLeft(find.text('sshd')).dy;
    expect(node, lessThan(sshd));

    final bars = tester
        .widgetList<Container>(find.byWidgetPredicate((w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration! as BoxDecoration).color == AppColors.textPrimary))
        .map((c) => c.constraints!.maxWidth)
        .toList();
    expect(bars.first, greaterThan(bars.last * 10));
  });
}
