import 'package:tablet_clock/assistant/models.dart';

const _noun = r'灯|灯光|电灯|窗帘|帘子|空调|冷气|净化器|空气净化器|空净|热水器|热水|插座|水泵|浇水';

/// Short spoken home commands. Longer sentences stay with the conversation.
HomeCommand? parseHomeCommand(String raw) {
  var text = raw.trim().replaceAll(RegExp(r'[。！？!?，,、\s]'), '');
  text = text.replaceFirst(RegExp(r'^(请|帮我|给我|麻烦)'), '');
  text = text.replaceFirst(RegExp(r'^把'), '');
  if (text.isEmpty || text.length > 28) return null;

  final verbFirst = RegExp(
    '^(打开|拉开|关闭|关上|拉上|关掉|开|关)(一下)?(所有|全部)?(.+?)?($_noun)\$',
  ).firstMatch(text);
  if (verbFirst != null) {
    return _command(
      verb: verbFirst.group(1)!,
      all: verbFirst.group(3),
      name: verbFirst.group(4),
      noun: verbFirst.group(5)!,
    );
  }

  final nounFirst = RegExp(
    '^(所有|全部)?(.+?)?($_noun)(打开|拉开|关闭|关上|拉上|关掉|开|关)\$',
  ).firstMatch(text);
  if (nounFirst != null) {
    return _command(
      verb: nounFirst.group(4)!,
      all: nounFirst.group(1),
      name: nounFirst.group(2),
      noun: nounFirst.group(3)!,
    );
  }
  return null;
}

HomeCommand _command({
  required String verb,
  required String? all,
  required String? name,
  required String noun,
}) {
  var spoken = name;
  if (spoken == '的' || spoken == '一下') spoken = null;
  if (spoken != null && spoken.startsWith('的')) {
    spoken = spoken.substring(1);
  }
  if (spoken != null && spoken.endsWith('的')) {
    spoken = spoken.substring(0, spoken.length - 1);
  }
  if (spoken != null && spoken.isEmpty) spoken = null;
  if (all != null) spoken = null;
  final on = verb == '打开' || verb == '拉开' || verb == '开';
  return HomeCommand(
    kind: _kind(noun),
    action: on ? HomeDeviceAction.turnOn : HomeDeviceAction.turnOff,
    name: spoken,
  );
}

HomeDeviceKind _kind(String noun) {
  if (noun.contains('帘')) return HomeDeviceKind.cover;
  if (noun.contains('空调') || noun.contains('冷气')) return HomeDeviceKind.climate;
  if (noun.contains('净化') || noun.contains('空净')) {
    return HomeDeviceKind.airPurifier;
  }
  if (noun.contains('热水')) return HomeDeviceKind.waterHeater;
  if (noun.contains('插座') || noun.contains('水泵') || noun.contains('浇水')) {
    return HomeDeviceKind.outlet;
  }
  if (noun.contains('灯')) return HomeDeviceKind.light;
  return HomeDeviceKind.outlet;
}

List<HaDevice> devicesForCommand(List<HaDevice> devices, HomeCommand command) {
  final sameKind = devices.where((device) {
    if (device.kind == command.kind) return true;
    if (command.kind == HomeDeviceKind.airPurifier &&
        device.kind == HomeDeviceKind.fan) {
      return true;
    }
    return false;
  });
  final name = command.name;
  if (name == null || name.isEmpty) return sameKind.toList();
  return sameKind
      .where(
        (device) =>
            device.name.contains(name) || device.entityId.contains(name),
      )
      .toList();
}
