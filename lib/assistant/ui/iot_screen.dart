import 'package:material_ui/material_ui.dart';
import 'package:tablet_clock/assistant/assistant_state.dart';
import 'package:tablet_clock/assistant/models.dart';
import 'package:tablet_clock/theme/clock_theme.dart';

/// Settings → 物联控制. Home Assistant only — no Xiaomi/Haier cloud login.
class IotControlPanel extends StatelessWidget {
  const IotControlPanel({
    super.key,
    required this.assistant,
    required this.haUrl,
    required this.haToken,
    required this.onSave,
    required this.onChanged,
  });

  final AssistantState assistant;
  final TextEditingController haUrl;
  final TextEditingController haToken;
  final Future<void> Function() onSave;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final grouped = <HomeDeviceKind, List<HaDevice>>{};
    for (final device in assistant.devices) {
      grouped.putIfAbsent(device.kind, () => []).add(device);
    }
    const order = [
      HomeDeviceKind.light,
      HomeDeviceKind.cover,
      HomeDeviceKind.airPurifier,
      HomeDeviceKind.fan,
      HomeDeviceKind.waterHeater,
      HomeDeviceKind.outlet,
      HomeDeviceKind.climate,
    ];
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('物联控制', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        const Text(
          '填写 Home Assistant 地址和长期访问令牌。灯、窗帘、空气净化器、热水器、插座、空调会从 /api/states 列出，点一下调用 /api/services。不登录小米或海尔云。家居设备工程：https://github.com/497437703/MinBro-Smart-Home',
          style: TextStyle(color: ClockColors.secondary),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: haUrl,
          decoration: const InputDecoration(
            labelText: '地址',
            hintText: 'http://192.168.1.10:8123',
          ),
          onSubmitted: (_) => onSave(),
        ),
        TextField(
          controller: haToken,
          decoration: const InputDecoration(labelText: '长期访问令牌'),
          onSubmitted: (_) => onSave(),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: onSave,
            child: const Text('保存并刷新设备'),
          ),
        ),
        const SizedBox(height: 20),
        if (!assistant.prefs.ha.isReady)
          const Text(
            '保存地址和令牌后，会出现已接入 HA 的设备（例如小米净化器、史密斯热水器、阳台浇水插座、海尔空调）。设备接入做在 MinBro-Smart-Home，这里只连 Home Assistant。',
            style: TextStyle(color: ClockColors.secondary),
          )
        else if (assistant.devices.isEmpty)
          const Text(
            '已连接，但没有可控制的灯 / 窗帘 / 净化器 / 热水器 / 插座 / 空调。请在 Home Assistant 里接入这些实体。',
            style: TextStyle(color: ClockColors.secondary),
          )
        else
          for (final kind in order)
            if (grouped[kind]?.isNotEmpty == true) ...[
              Text(
                kind.labelZh,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final device in grouped[kind]!)
                    _DeviceChip(
                      device: device,
                      onTap: () async {
                        await assistant.toggleDevice(device);
                        onChanged();
                      },
                    ),
                ],
              ),
              const SizedBox(height: 16),
            ],
      ],
    );
  }
}

class _DeviceChip extends StatelessWidget {
  const _DeviceChip({required this.device, required this.onTap});

  final HaDevice device;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final on = device.isOn;
    final extra = device.detail.isEmpty ? '' : '  ${device.detail}';
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: on ? const Color(0xFF3A2E14) : ClockColors.surface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          '${on ? '开' : '关'} ${device.name}$extra',
          style: const TextStyle(fontSize: 14),
        ),
      ),
    );
  }
}
