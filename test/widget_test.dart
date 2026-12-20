import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tablet_clock/app.dart';
import 'package:tablet_clock/data/device_zone.dart';
import 'package:tablet_clock/state/clock_state.dart';
import 'package:tablet_clock/widgets/round_control.dart';
import 'package:timezone/data/latest.dart' as tzdata;

void main() {
  setUpAll(tzdata.initializeTimeZones);

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ClockApp(
        state: ClockState.memory(
          zone: const DeviceZone(ianaId: 'UTC', displayName: '协调世界时'),
        ),
      ),
    );
  }

  testWidgets('助手 is first tab; iPhone Clock tabs remain', (tester) async {
    await pumpApp(tester);
    expect(find.byKey(const ValueKey('tab-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('tab-4')), findsOneWidget);
    expect(find.text('助手'), findsWidgets);
    expect(find.text('世界时钟'), findsWidgets);
    expect(find.text('闹钟'), findsWidgets);
    expect(find.text('秒表'), findsWidgets);
    expect(find.text('计时器'), findsWidgets);
  });

  testWidgets('assistant tab shows character, input, 家教 and 设置', (tester) async {
    await pumpApp(tester);
    expect(find.byKey(const ValueKey('assistant-input')), findsOneWidget);
    expect(find.byKey(const ValueKey('assistant-tutor')), findsOneWidget);
    expect(find.byKey(const ValueKey('assistant-settings')), findsOneWidget);
    expect(find.text('按住说话'), findsOneWidget);
    expect(find.text('天气城市未设置（不影响时钟时区）'), findsOneWidget);
  });

  testWidgets('settings is reached from the 助手 tab', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('assistant-settings')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('助手设置'), findsOneWidget);
    expect(find.text('通用'), findsWidgets);
    expect(find.text('AI模型'), findsWidgets);
    expect(find.text('小智'), findsWidgets);
  });

  testWidgets('world clock local row is 本机, not 上海', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tab-1')));
    await tester.pump();
    expect(find.text('本机'), findsOneWidget);
    expect(find.text('上海'), findsNothing);
    expect(find.textContaining('协调世界时'), findsOneWidget);
  });

  testWidgets('alarm tab shows empty state and add control', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tab-2')));
    await tester.pump();
    expect(find.text('没有闹钟'), findsOneWidget);
    expect(find.byTooltip('添加闹钟'), findsOneWidget);
  });

  testWidgets('stopwatch idle has 开始 and disabled 复位', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tab-3')));
    await tester.pump();
    expect(find.text('开始'), findsWidgets);
    expect(find.text('复位'), findsOneWidget);
    await tester.tap(find.text('开始').hitTestable());
    await tester.pump();
    expect(find.text('停止'), findsOneWidget);
    expect(find.text('计次'), findsWidgets);
  });

  testWidgets('timer idle has pickers, 标签, 提示音, 最近, play disabled at zero', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tab-4')));
    await tester.pump();
    expect(find.text('小时'), findsOneWidget);
    expect(find.text('分钟'), findsOneWidget);
    expect(find.text('秒'), findsOneWidget);
    expect(find.text('标签'), findsOneWidget);
    expect(find.text('提示音'), findsOneWidget);
    expect(find.text('最近'), findsOneWidget);
    expect(find.text('雷达'), findsOneWidget);
    expect(find.text('开始'), findsWidgets);
    final play = tester.widget<RoundControl>(find.byKey(const ValueKey('timer-play')));
    expect(play.enabled, isFalse);
  });
}
