import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:tablet_clock/assistant/models.dart';

class HomeAssistantClient {
  HomeAssistantClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<List<HaDevice>> listDevices(HaSettings settings) async {
    final response = await _client
        .get(
          Uri.parse('${settings.baseUrl}/api/states'),
          headers: _headers(settings.token),
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw Exception('Home Assistant ${response.statusCode}');
    }
    final body = jsonDecode(response.body);
    if (body is! List) {
      throw Exception('Home Assistant 返回的不是设备列表');
    }
    return devicesFromStates(body);
  }

  Future<void> apply(
    HaSettings settings,
    HaDevice device,
    HomeDeviceAction action,
  ) async {
    final domain = device.domain;
    final service = _service(domain, action);
    final response = await _client
        .post(
          Uri.parse('${settings.baseUrl}/api/services/$domain/$service'),
          headers: _headers(settings.token),
          body: jsonEncode({'entity_id': device.entityId}),
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('Home Assistant ${response.statusCode}');
    }
  }

  void close() => _client.close();
}

Map<String, String> _headers(String token) => {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };

String _service(String domain, HomeDeviceAction action) {
  if (domain == 'cover') {
    return action == HomeDeviceAction.turnOn ? 'open_cover' : 'close_cover';
  }
  return action == HomeDeviceAction.turnOn ? 'turn_on' : 'turn_off';
}

HomeDeviceKind? kindFromEntityId(String entityId, {String name = ''}) {
  if (entityId.startsWith('light.')) return HomeDeviceKind.light;
  if (entityId.startsWith('cover.')) return HomeDeviceKind.cover;
  if (entityId.startsWith('water_heater.')) return HomeDeviceKind.waterHeater;
  if (entityId.startsWith('switch.')) return HomeDeviceKind.outlet;
  if (entityId.startsWith('climate.')) return HomeDeviceKind.climate;
  if (entityId.startsWith('air_purifier.')) return HomeDeviceKind.airPurifier;
  if (entityId.startsWith('fan.')) {
    if (name.contains('净化') ||
        name.contains('空净') ||
        entityId.contains('purifier') ||
        entityId.contains('airpurifier') ||
        entityId.contains('zhimi')) {
      return HomeDeviceKind.airPurifier;
    }
    return HomeDeviceKind.fan;
  }
  return null;
}

List<HaDevice> devicesFromStates(List<dynamic> states) {
  final devices = <HaDevice>[];
  for (final item in states) {
    if (item is! Map) continue;
    final entityId = item['entity_id'];
    if (entityId is! String) continue;
    final attributes = item['attributes'];
    var name = entityId;
    if (attributes is Map && attributes['friendly_name'] is String) {
      final friendly = (attributes['friendly_name'] as String).trim();
      if (friendly.isNotEmpty) name = friendly;
    }
    final kind = kindFromEntityId(entityId, name: name);
    if (kind == null) continue;
    devices.add(
      HaDevice(
        entityId: entityId,
        name: name,
        kind: kind,
        state: item['state'] is String ? item['state'] as String : '',
        detail: _detail(kind, attributes is Map ? attributes : const {}),
      ),
    );
  }
  devices.sort((a, b) => a.name.compareTo(b.name));
  return devices;
}

String _detail(HomeDeviceKind kind, Map attributes) {
  switch (kind) {
    case HomeDeviceKind.climate:
      final current = attributes['current_temperature'];
      final target = attributes['temperature'];
      final mode = attributes['hvac_mode'] ?? attributes['hvac_action'];
      final parts = <String>[];
      if (current is num) parts.add('室内 ${current.round()}°');
      if (target is num) parts.add('设定 ${target.round()}°');
      if (mode is String && mode.isNotEmpty && mode != 'off') parts.add(mode);
      return parts.join(' · ');
    case HomeDeviceKind.waterHeater:
      final temp = attributes['temperature'] ?? attributes['current_temperature'];
      final op = attributes['operation_mode'] ?? attributes['state'];
      final parts = <String>[];
      if (temp is num) parts.add('${temp.round()}°');
      if (op is String && op.isNotEmpty) parts.add(op);
      return parts.join(' · ');
    case HomeDeviceKind.fan:
    case HomeDeviceKind.airPurifier:
      final pct = attributes['percentage'];
      final preset = attributes['preset_mode'];
      final parts = <String>[];
      if (preset is String && preset.isNotEmpty) parts.add(preset);
      if (pct is num) parts.add('${pct.round()}%');
      return parts.join(' · ');
    default:
      return '';
  }
}
