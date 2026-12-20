import 'package:flutter_test/flutter_test.dart';
import 'package:tablet_clock/assistant/calendar_command.dart';
import 'package:tablet_clock/assistant/wake_keywords.dart';

void main() {
  final now = DateTime(2026, 12, 20, 10, 0);

  test('create agenda from spoken 下午三点开会', () {
    final cmd = parseAgendaCommand('添加日程下午三点开会', now: now);
    expect(cmd, isNotNull);
    expect(cmd!.op, AgendaOp.create);
    expect(cmd.title, '开会');
    expect(cmd.start!.hour, 15);
    expect(cmd.start!.minute, 0);
  });

  test('delete agenda by title', () {
    final cmd = parseAgendaCommand('删除开会的日程', now: now);
    expect(cmd, isNotNull);
    expect(cmd!.op, AgendaOp.delete);
    expect(cmd.title, '开会');
  });

  test('update agenda time', () {
    final cmd = parseAgendaCommand('把开会日程改到下午四点', now: now);
    expect(cmd, isNotNull);
    expect(cmd!.op, AgendaOp.update);
    expect(cmd.title, '开会');
    expect(cmd.start!.hour, 16);
  });

  test('weather is not a calendar command', () {
    expect(parseAgendaCommand('今天天气怎么样', now: now), isNull);
  });

  test('wake keywords encode 小智 as kws tokens', () {
    expect(encodeWakeKeywords('小智'), 'x iǎo zh ì @小智');
  });
}
