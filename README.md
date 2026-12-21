# 时钟（台时钟）

给 10 寸联想智能屏（Lenovo Smart Display，Android 8.1 / API 27）用的时钟 + 助手。四个时钟功能和 iPhone 时钟一样：**世界时钟 / 闹钟 / 秒表 / 计时器**。助手是本仓库里新写的产品代码，不是小智工程的拷贝。

| | |
|---|---|
| 启动器名称 | **时钟** |
| 包名 | `cn.wumin.clock` |
| Flutter 工程名 | `tablet_clock` |
| 方向 | 横屏深色 kiosk |
| 字体 | Noto Sans SC |

底部五个入口：**助手 / 世界时钟 / 闹钟 / 秒表 / 计时器**。时间始终跟 **设备时区**（`DateTime.now()` / `TimeZone.getDefault()` / `Calendar.getInstance()`），每秒刷新。本机一行不是钉死的「上海」。天气默认城市 **北京**，只用于天气，不是时区。

## 助手怎么进

打开应用默认就是 **助手** 页（马尾角色、大时钟、天气城市、输入框）。右下角小齿轮进入 **设置**（通用 / AI模型 / 小智 / 物联）。**家教** 不在首页。唤醒后保持对话，不用按着说话。

助手能力（行为对齐小智产品，实现是新代码）：

- 唤醒词（设置 → 通用；首帧之后才听。没有系统识别器时用打包的 sherpa-onnx）
- 对话会话（唤醒后一直听，可语音建/改/删今日日程）
- AI模型：语音提问默认走豆包（火山方舟 HTTP）。设置 → AI模型 里填写 **API Key**、**接入点/模型** 和单独的 **语音合成 Key**。方舟 Key 不会拿去合成语音。语音 Key 留空就用系统语音，没有中文语音就响一声再继续听。现在的时间、今天的天气、今天的日程在本机回答。
- 小智 WebSocket 仍是可选栏，不是默认
- 物联控制：Home Assistant 灯、窗帘、空气净化器、热水器、插座、空调（不登录小米/海尔云）。家居设备仓库：[MinBro-Smart-Home](https://github.com/497437703/MinBro-Smart-Home)
- 天气（Open-Meteo，默认北京）和今日日程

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

Android 8.1 约束已写进工程：`minSdk 24`、`armeabi-v7a` + `arm64-v8a`、`extractNativeLibs` / `useLegacyPackaging`、Impeller 关闭。响铃走 `AlarmManager.setAlarmClock` + `MediaPlayer`（STREAM_MUSIC 循环，前台也响）。sherpa-onnx 只在首帧之后、用户开启唤醒时才加载 JNI。不使用 `flutter_pcm_player` / Opus 播放器。
