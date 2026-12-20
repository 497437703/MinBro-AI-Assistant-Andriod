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

  testWidgets('four iPhone Clock tabs are labeled in Chinese', (tester) async {
    await pumpApp(tester);
    expect(find.byKey(const ValueKey('tab-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('tab-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('tab-3')), findsOneWidget);
    expect(find.text('世界时钟'), findsWidgets);
    expect(find.text('闹钟'), findsWidgets);
    expect(find.text('秒表'), findsWidgets);
    expect(find.text('计时器'), findsWidgets);
  });

  testWidgets('world clock local row is 本机, not 上海', (tester) async {
    await pumpApp(tester);
    expect(find.text('本机'), findsOneWidget);
    expect(find.text('上海'), findsNothing);
    expect(find.textContaining('协调世界时'), findsOneWidget);
  });

  testWidgets('alarm tab shows empty state and add control', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tab-1')));
    await tester.pumpAndSettle();
    expect(find.text('没有闹钟'), findsOneWidget);
    expect(find.byTooltip('添加闹钟'), findsOneWidget);
  });

  testWidgets('stopwatch idle has 开始 and disabled 复位', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tab-2')));
    await tester.pumpAndSettle();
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
    await tester.tap(find.byKey(const ValueKey('tab-3')));
    await tester.pumpAndSettle();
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
