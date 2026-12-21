import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tablet_clock/app.dart';
import 'package:tablet_clock/assistant/civil_time.dart';
import 'package:tablet_clock/data/device_zone.dart';
import 'package:tablet_clock/state/clock_state.dart';
import 'package:tablet_clock/widgets/round_control.dart';
import 'package:timezone/data/latest.dart' as tzdata;

void main() {
  setUpAll(tzdata.initializeTimeZones);

  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = const Size(800, 1280),
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('cn.wumin.clock/voice'),
      (call) async => call.method == 'isAvailable' ? false : null,
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('cn.wumin.clock/voice'),
        null,
      );
    });
    tester.view.physicalSize = size;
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

  testWidgets('assistant home has clock, weather city, gear; no 家教 or hold-to-talk', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.byKey(const ValueKey('assistant-input')), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(find.byKey(const ValueKey('assistant-mic')), findsNothing);
    expect(find.byIcon(Icons.mic), findsNothing);
    expect(find.byIcon(Icons.mic_none), findsNothing);
    expect(find.byKey(const ValueKey('assistant-settings')), findsOneWidget);
    expect(find.byKey(const ValueKey('assistant-weather-city')), findsOneWidget);
    expect(find.byKey(const ValueKey('assistant-album')), findsOneWidget);
    expect(find.byKey(const ValueKey('assistant-album-status')), findsNothing);
    expect(find.textContaining('网盘未登录'), findsNothing);
    expect(find.textContaining('默认照片'), findsNothing);
    expect(find.textContaining('授权'), findsNothing);
    final albumBox = tester.getSize(find.byKey(const ValueKey('assistant-album')));
    expect(albumBox.width, albumBox.height);
    expect(albumBox.width, inInclusiveRange(180, 280));
    expect(albumBox.width, lessThan(tester.view.physicalSize.height * 0.9));
    final images = tester.widgetList<Image>(
      find.descendant(
        of: find.byKey(const ValueKey('assistant-album')),
        matching: find.byType(Image),
      ),
    );
    expect(images, isNotEmpty);
    for (final image in images) {
      expect(image.fit, BoxFit.cover);
    }
    expect(find.byKey(const ValueKey('assistant-today-agenda')), findsOneWidget);
    expect(find.text('今日日程'), findsWidgets);
    expect(find.text('没有日程'), findsOneWidget);
    expect(find.byKey(const ValueKey('assistant-agenda-add')), findsOneWidget);
    expect(find.text('添加日程'), findsOneWidget);
    expect(find.byKey(const ValueKey('assistant-agenda-sync')), findsOneWidget);
    expect(find.text('同步'), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);
    expect(find.byKey(const ValueKey('assistant-tutor')), findsNothing);
    expect(find.text('按住说话'), findsNothing);
    expect(find.byKey(const ValueKey('assistant-app-row')), findsOneWidget);
    expect(find.byKey(const ValueKey('assistant-app-pager')), findsNothing);
    expect(find.text('QQ音乐'), findsOneWidget);
    expect(find.text('英语听说'), findsOneWidget);
    expect(find.text('央视新闻'), findsOneWidget);
    expect(find.text('1 / 3'), findsNothing);
    final clock = tester.getTopLeft(find.byKey(const ValueKey('assistant-time')));
    final agenda = tester.getTopLeft(find.byKey(const ValueKey('assistant-today-agenda')));
    expect(agenda.dy, greaterThan(clock.dy + 40));
    expect(find.text('家教'), findsNothing);
    expect(find.textContaining('北京'), findsWidgets);
    final now = DateTime.now();
    if (isPlausibleCivil(now)) {
      if (now.month != 1 || now.day != 1) {
        expect(find.textContaining('1月1日'), findsNothing);
      }
      expect(find.textContaining('${now.month}月${now.day}日'), findsOneWidget);
    } else {
      expect(find.textContaining('1月1日'), findsNothing);
      expect(find.text('时间同步中'), findsOneWidget);
    }
  });

  testWidgets('landscape puts 今日日程 to the right of the clock', (tester) async {
    await pumpApp(tester, size: const Size(1280, 800));
    final clock = tester.getTopLeft(find.byKey(const ValueKey('assistant-time')));
    final agenda = tester.getTopLeft(find.byKey(const ValueKey('assistant-today-agenda')));
    expect(agenda.dx, greaterThan(clock.dx + 40));
    expect(find.text('QQ音乐'), findsOneWidget);
  });

  testWidgets('app icons say when missing and can add an installed app', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('cn.wumin.clock/apps'),
      (call) async {
        if (call.method == 'installed') {
          return [
            {'package': 'com.example.radio', 'label': '收音机'},
          ];
        }
        if (call.method == 'launch') return false;
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('cn.wumin.clock/apps'),
        null,
      );
    });
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('assistant-app-QQ音乐')));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('这台设备上没有安装QQ音乐'), findsOneWidget);
    expect(find.textContaining('http'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('assistant-app-add')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('assistant-app-picker')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('assistant-app-pick-com.example.radio')));
    await tester.pumpAndSettle();
    expect(find.text('收音机'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('assistant-app-extra-com.example.radio')));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('这台设备上没有安装收音机'), findsOneWidget);
  });

  testWidgets('return from another app asks before ending it', (tester) async {
    final choices = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('cn.wumin.clock/apps'),
      (call) async {
        if (call.method == 'launch') return true;
        if (call.method == 'choose') {
          choices.add((call.arguments as Map)['action'] as String);
          return true;
        }
        if (call.method == 'installed') return <Map<String, String>>[];
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('cn.wumin.clock/apps'),
        null,
      );
    });
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('assistant-app-QQ音乐')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('assistant-app-missing')), findsNothing);
    final message = const StandardMethodCodec().encodeMethodCall(
      const MethodCall('returned', {
        'package': 'com.tencent.qqmusic',
        'label': 'QQ音乐',
      }),
    );
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'cn.wumin.clock/apps',
      message,
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('assistant-app-return')), findsOneWidget);
    expect(find.text('留在后台'), findsOneWidget);
    expect(find.text('结束应用'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('assistant-app-keep')));
    await tester.pumpAndSettle();
    expect(choices, ['keep']);
    expect(find.byKey(const ValueKey('assistant-app-return')), findsNothing);
  });

  testWidgets('a return that arrived before the listener still asks', (tester) async {
    var shownWhileVisible = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('cn.wumin.clock/apps'),
      (call) async {
        if (call.method == 'pending') {
          return {'package': 'com.tencent.qqmusic', 'label': 'QQ音乐'};
        }
        if (call.method == 'shown') {
          shownWhileVisible = tester.any(find.byKey(const ValueKey('assistant-app-return')));
          return true;
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('cn.wumin.clock/apps'),
        null,
      );
    });
    await pumpApp(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('assistant-app-return')), findsOneWidget);
    expect(shownWhileVisible, isTrue);
    expect(find.text('留在后台'), findsOneWidget);
    expect(find.text('结束应用'), findsOneWidget);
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
    expect(find.text('物联'), findsWidgets);
    expect(find.text('唤醒短语'), findsOneWidget);
    expect(find.text('网盘路径'), findsOneWidget);
    expect(find.byKey(const ValueKey('assistant-baidu-path')), findsOneWidget);
    await tester.tap(find.text('AI模型'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('doubao-api-key')), findsNothing);
    expect(find.byKey(const ValueKey('doubao-settings-row')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('doubao-settings-row')));
    await tester.pumpAndSettle();
    expect(find.text('API Key'), findsOneWidget);
    expect(find.text('接入点/模型'), findsOneWidget);
    expect(find.text('语音合成 Key'), findsOneWidget);
    expect(find.byKey(const ValueKey('doubao-api-key')), findsOneWidget);
    expect(find.byKey(const ValueKey('doubao-endpoint')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('物联'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.textContaining('https://github.com/497437703/MinBro-Smart-Home'),
      findsOneWidget,
    );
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
