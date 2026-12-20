import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tablet_clock/data/city_catalog.dart';
import 'package:tablet_clock/data/device_zone.dart';
import 'package:tablet_clock/data/world_clock_store.dart';
import 'package:tablet_clock/state/clock_state.dart';
import 'package:tablet_clock/theme/clock_theme.dart';

class WorldClockTab extends StatefulWidget {
  const WorldClockTab({super.key, required this.state});

  final ClockState state;

  @override
  State<WorldClockTab> createState() => _WorldClockTabState();
}

class _WorldClockTabState extends State<WorldClockTab> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _addCity() async {
    final city = await showModalBottomSheet<CatalogCity>(
      context: context,
      isScrollControlled: true,
      backgroundColor: ClockColors.surface,
      builder: (context) => const CityPickerSheet(),
    );
    if (city == null) return;
    await widget.state.world.add(
      WorldCity(
        id: '${city.ianaId}-${DateTime.now().microsecondsSinceEpoch}',
        label: city.labelZh,
        ianaId: city.ianaId,
      ),
    );
    await widget.state.saveWorld();
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.state.deviceZone.now();
    final zone = widget.state.deviceZone;
    final localLabel = zone.displayName.isEmpty ? '本机' : zone.displayName;
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 20, 28, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text(
                '世界时钟',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              IconButton(
                onPressed: _addCity,
                iconSize: 32,
                tooltip: '添加城市',
                icon: const Icon(Icons.add, color: ClockColors.orange),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView(
              children: [
                _CityRow(
                  title: '本机',
                  subtitle: localLabel,
                  time: formatHmm(now),
                  relative: '本地时间',
                ),
                for (final city in widget.state.world.cities)
                  Dismissible(
                    key: ValueKey(city.id),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 24),
                      color: ClockColors.red,
                      child: const Text('删除', style: TextStyle(fontSize: 18)),
                    ),
                    onDismissed: (_) async {
                      await widget.state.world.remove(city.id);
                      await widget.state.saveWorld();
                    },
                    child:                     _CityRow(
                      title: city.label,
                      subtitle: city.ianaId,
                      time: formatHmm(cityNow(city.ianaId, now)),
                      relative: relativeLine(
                        cityNow: cityNow(city.ianaId, now),
                        deviceNow: now,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CityRow extends StatelessWidget {
  const _CityRow({
    required this.title,
    required this.subtitle,
    required this.time,
    required this.relative,
  });

  final String title;
  final String subtitle;
  final String time;
  final String relative;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: ClockColors.hairline)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 4),
                Text(
                  '$relative · $subtitle',
                  style: const TextStyle(color: ClockColors.secondary, fontSize: 16),
                ),
              ],
            ),
          ),
          Text(
            time,
            style: const TextStyle(fontSize: 56, fontWeight: FontWeight.w300, height: 1),
          ),
        ],
      ),
    );
  }
}

class CityPickerSheet extends StatefulWidget {
  const CityPickerSheet({super.key});

  @override
  State<CityPickerSheet> createState() => _CityPickerSheetState();
}

class _CityPickerSheetState extends State<CityPickerSheet> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final results = searchCities(query);
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.86,
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('添加城市', style: TextStyle(fontSize: 22)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                autofocus: true,
                style: const TextStyle(color: ClockColors.text, fontSize: 18),
                decoration: InputDecoration(
                  hintText: '输入城市',
                  hintStyle: const TextStyle(color: ClockColors.secondary),
                  filled: true,
                  fillColor: ClockColors.bg,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (v) => setState(() => query = v),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: results.length,
                itemBuilder: (context, i) {
                  final city = results[i];
                  return ListTile(
                    title: Text(city.labelZh, style: const TextStyle(fontSize: 20)),
                    subtitle: Text(
                      city.ianaId,
                      style: const TextStyle(color: ClockColors.secondary),
                    ),
                    onTap: () => Navigator.pop(context, city),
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
