# 时钟（台时钟）

给 10 寸联想智能屏（Lenovo Smart Display，Android 8.1 / API 27）用的时钟。四个功能和 iPhone 时钟一样：**世界时钟 / 闹钟 / 秒表 / 计时器**。

不是小智，也不天气、不唤醒、不家教。可与助手 APK 同时安装。

| | |
|---|---|
| 启动器名称 | **时钟** |
| 包名 | `cn.wumin.clock` |
| Flutter 工程名 | `tablet_clock` |
| 方向 | 横屏深色 kiosk |
| 字体 | Noto Sans SC |

时间始终跟 **设备时区**（`DateTime.now()` / `TimeZone.getDefault()`）。本机一行不是钉死的「上海」。

## 运行

```bash
flutter pub get
flutter test
flutter analyze
```

联想智能屏没有 Play 商店，用 `adb` 安装 release APK（请先跑完测试与 analyze）：

```bash
flutter build apk --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

Android 8.1 约束已写进工程：`minSdk 24`、`armeabi-v7a` + `arm64-v8a`、`extractNativeLibs` / `useLegacyPackaging`、Impeller 关闭。响铃走 `AlarmManager.setAlarmClock` + `MediaPlayer`（首帧之后 / `RingActivity`），不用 `flutter_pcm_player` / Opus。

## 开发

- Dart UI：`lib/`
- Kotlin 调度：`android/app/src/main/kotlin/cn/wumin/clock/`
- 提示音：`android/app/src/main/res/raw/*.ogg`（默认 **雷达**）
