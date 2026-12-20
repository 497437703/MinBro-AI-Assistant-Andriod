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
    final domain = device.kind == HomeDeviceKind.light ? 'light' : 'cover';
    final service = _service(device.kind, action);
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

String _service(HomeDeviceKind kind, HomeDeviceAction action) {
  if (kind == HomeDeviceKind.light) {
    return action == HomeDeviceAction.turnOn ? 'turn_on' : 'turn_off';
  }
  return action == HomeDeviceAction.turnOn ? 'open_cover' : 'close_cover';
}

List<HaDevice> devicesFromStates(List<dynamic> states) {
  final devices = <HaDevice>[];
  for (final item in states) {
    if (item is! Map) continue;
    final entityId = item['entity_id'];
    if (entityId is! String) continue;
    final HomeDeviceKind? kind = entityId.startsWith('light.')
        ? HomeDeviceKind.light
        : entityId.startsWith('cover.')
            ? HomeDeviceKind.cover
            : null;
    if (kind == null) continue;
    final attributes = item['attributes'];
    var name = entityId;
    if (attributes is Map && attributes['friendly_name'] is String) {
      final friendly = (attributes['friendly_name'] as String).trim();
      if (friendly.isNotEmpty) name = friendly;
    }
    devices.add(
      HaDevice(
        entityId: entityId,
        name: name,
        kind: kind,
        state: item['state'] is String ? item['state'] as String : '',
      ),
    );
  }
  devices.sort((a, b) => a.name.compareTo(b.name));
  return devices;
}
