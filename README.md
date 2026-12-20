# 时钟（台时钟）

给 10 寸联想智能屏（Lenovo Smart Display，Android 8.1 / API 27）用的时钟 + 助手。四个时钟功能和 iPhone 时钟一样：**世界时钟 / 闹钟 / 秒表 / 计时器**。助手是本仓库里新写的产品代码，不是小智工程的拷贝。

| | |
|---|---|
| 启动器名称 | **时钟** |
| 包名 | `cn.wumin.clock` |
| Flutter 工程名 | `tablet_clock` |
| 方向 | 横屏深色 kiosk |
| 字体 | Noto Sans SC |

底部五个入口：**助手 / 世界时钟 / 闹钟 / 秒表 / 计时器**。时间始终跟 **设备时区**（`DateTime.now()` / `TimeZone.getDefault()`）。本机一行不是钉死的「上海」。天气城市只用于天气，不是时区。

## 助手怎么进

打开应用默认就是 **助手** 页（马尾角色、大时钟、天气、日程、灯/窗帘）。也可以随时点底栏「助手」。页内有 **设置**（通用 / AI模型 / 小智）、**家教**、输入框和按住说话。

助手能力（行为对齐小智产品，实现是新代码）：

- 唤醒词（首帧之后才用系统 SpeechRecognizer；没有识别器时点按输入）
- 对话会话（新对话 / 多轮）
- AI模型：Dify、MiniMax、ChatGPT、豆包、Gemini（HTTP）
- 小智 WebSocket 单独一栏，不和 HTTP 模型混用
- Home Assistant 灯和窗帘
- 家教 / 本机知识库
- 天气（Open-Meteo）和今日日程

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

Android 8.1 约束已写进工程：`minSdk 24`、`armeabi-v7a` + `arm64-v8a`、`extractNativeLibs` / `useLegacyPackaging`、Impeller 关闭。响铃走 `AlarmManager.setAlarmClock` + `MediaPlayer`（首帧之后 / `RingActivity`）。不使用 `sherpa-onnx` / `flutter_pcm_player` / Opus 播放器。
