import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/cross_record.dart';
import '../../state/providers.dart';

class StatisticsScreen extends ConsumerWidget {
  const StatisticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    final crosses = controller.crosses;
    final photoCount = crosses.fold<int>(
      0,
      (total, cross) => total + cross.photoCount,
    );
    final statistics = <Widget>[
      _SummaryCard(
        label: 'Kreuze',
        value: crosses.length,
        icon: Icons.add_location_alt_outlined,
      ),
      _SummaryCard(
        label: 'Gemeinden',
        value: controller.municipalities.length,
        icon: Icons.location_city_outlined,
      ),
      _SummaryCard(
        label: 'Fotos',
        value: photoCount,
        icon: Icons.photo_library_outlined,
      ),
      _SummaryCard(
        label: 'Benutzer',
        value: controller.users.length,
        icon: Icons.people_outline,
      ),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        Text(
          'Statistiken',
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        Wrap(spacing: 12, runSpacing: 12, children: statistics),
        const SizedBox(height: 20),
        _BreakdownCard(
          title: 'Kreuze pro Gemeinde',
          values: _countBy(
            crosses,
            (cross) => cross.municipality,
            includeZeroValues: controller.municipalities,
          ),
          emptyText: 'Noch keine Kreuze erfasst.',
        ),
        const SizedBox(height: 12),
        _BreakdownCard(
          title: 'Kreuze pro Zustand',
          values: _countBy(crosses, (cross) => cross.condition.name),
          emptyText: 'Noch keine Zustände vorhanden.',
        ),
        const SizedBox(height: 12),
        _BreakdownCard(
          title: 'Kreuze pro Typ',
          values: _countBy(crosses, (cross) => cross.type),
          emptyText: 'Noch keine Kreuztypen vorhanden.',
        ),
        const SizedBox(height: 12),
        _BreakdownCard(
          title: 'Datensätze pro Benutzer',
          values: _countBy(
            crosses,
            (cross) => cross.creatorName,
            includeZeroValues: controller.users.map((user) => user.fullName),
          ),
          emptyText: 'Noch keine Benutzer vorhanden.',
        ),
      ],
    );
  }

  Map<String, int> _countBy(
    List<CrossRecord> crosses,
    String Function(CrossRecord cross) keyFor, {
    Iterable<String> includeZeroValues = const [],
  }) {
    final counts = <String, int>{
      for (final value in includeZeroValues) value: 0,
    };
    for (final cross in crosses) {
      counts.update(keyFor(cross), (count) => count + 1, ifAbsent: () => 1);
    }
    return counts;
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final int value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 170,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            Text(
              '$value',
              style: Theme.of(context).textTheme.headlineMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            Text(label),
          ],
        ),
      ),
    ),
  );
}

class _BreakdownCard extends StatelessWidget {
  const _BreakdownCard({
    required this.title,
    required this.values,
    required this.emptyText,
  });

  final String title;
  final Map<String, int> values;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final sorted = values.entries.toList()
      ..sort((first, second) {
        final byCount = second.value.compareTo(first.value);
        return byCount != 0 ? byCount : first.key.compareTo(second.key);
      });
    final maximum = sorted.isEmpty || sorted.first.value == 0
        ? 1
        : sorted.first.value;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            if (sorted.isEmpty)
              Text(emptyText)
            else
              for (final entry in sorted)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 130,
                        child: Text(
                          entry.key,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Expanded(
                        child: LinearProgressIndicator(
                          value: entry.value / maximum,
                          minHeight: 8,
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 28,
                        child: Text('${entry.value}', textAlign: TextAlign.end),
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
