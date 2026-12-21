import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android 8.1 packaging, Impeller off, both ABIs, clock package', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('applicationId = "cn.wumin.clock"'));
    expect(gradle, contains('minSdk = 24'));
    expect(gradle, contains('targetSdk = 28'));
    expect(gradle, contains('armeabi-v7a'));
    expect(gradle, contains('arm64-v8a'));
    expect(gradle, contains('useLegacyPackaging = true'));
    expect(gradle, contains('isShrinkResources = false'));
    expect(gradle, isNot(contains('x86_64')));
    expect(gradle, contains('implementation(files("libs/sherpa-onnx.aar"))'));
    expect(gradle, contains('androidx.appcompat:appcompat'));
    expect(gradle, isNot(contains('**/libonnxruntime.so')));
    expect(File('android/app/libs/sherpa-onnx.aar').existsSync(), isTrue);
    expect(File('android/app/src/main/assets/sherpa/kws/encoder.onnx').existsSync(), isTrue);

    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('io.flutter.embedding.android.EnableImpeller'));
    expect(manifest, contains('android:value="false"'));
    expect(manifest, contains('android:extractNativeLibs="true"'));
    expect(manifest, contains('android:label="时钟"'));
    expect(manifest, isNot(contains('screenOrientation')));
    expect(manifest, isNot(contains('sensorLandscape')));
    expect(manifest, isNot(contains('landscape')));
    expect(manifest, contains('.AlarmReceiver'));
    expect(manifest, contains('BOOT_COMPLETED'));
    expect(manifest, contains('enableOnBackInvokedCallback'));
    expect(manifest, contains('android:process=":wake"'));
    expect(manifest, contains('.WakeService'));
    expect(manifest, contains('TTS_SERVICE'));
    expect(manifest, isNot(contains('SCHEDULE_EXACT_ALARM')));

    final styles = File('android/app/src/main/res/values/styles.xml').readAsStringSync();
    expect(styles, contains('Theme.AppCompat.NoActionBar'));

    final mainActivity =
        File('android/app/src/main/kotlin/cn/wumin/clock/MainActivity.kt').readAsStringSync();
    expect(mainActivity, contains('class MainActivity : FlutterFragmentActivity'));
    expect(mainActivity, contains('onRequestPermissionsResult'));
    expect(mainActivity, isNot(contains('import io.flutter.embedding.android.FlutterActivity')));
    final ringActivity =
        File('android/app/src/main/kotlin/cn/wumin/clock/RingActivity.kt').readAsStringSync();
    expect(ringActivity, contains('class RingActivity : FlutterFragmentActivity'));
    expect(ringActivity, isNot(contains('import io.flutter.embedding.android.FlutterActivity')));

    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, isNot(contains('sherpa')));
    expect(pubspec, isNot(contains('opus')));
    expect(pubspec, isNot(contains('flutter_pcm_player')));
    expect(pubspec, isNot(contains('flutter_blue_plus')));
    expect(pubspec, contains('NotoSansSC'));
    expect(pubspec, contains('assets/character/'));
    expect(pubspec, contains('assets/album/'));
    expect(File('assets/album/family.jpg').existsSync(), isTrue);
    // Sofa family portrait (1920x1280), not the 768x1024 Gulangyu street photo.
    expect(_jpegSize(File('assets/album/family.jpg').readAsBytesSync()), (1920, 1280));

    final album = File('lib/assistant/album.dart').readAsStringSync();
    expect(album, contains("'/照片/全家福'"));
    expect(album, contains('assets/album/family.jpg'));

    final frame = File('lib/assistant/ui/circular_album.dart').readAsStringSync();
    expect(frame, contains('BoxFit.cover'));
    expect(frame, contains('ClipOval'));
    expect(frame, isNot(contains('BoxFit.fill')));
    expect(frame, isNot(contains('BoxFit.fitWidth')));
    expect(frame, isNot(contains('BoxFit.fitHeight')));
    expect(frame, isNot(contains('cacheHeight:')));

    final civil = File('lib/assistant/civil_time.dart').readAsStringSync();
    expect(civil, contains('时间同步中'));
    expect(civil, contains('isPlausibleCivil'));
  });

  test('main() does not init audio or mic before runApp', () {
    final main = File('lib/main.dart').readAsStringSync();
    expect(main, contains('runApp'));
    final before = main.split('runApp').first;
    expect(before, isNot(contains('MediaPlayer')));
    expect(before, isNot(contains('AudioPlayer')));
    expect(before, isNot(contains('AudioTrack')));
    expect(before, isNot(contains('requestMicrophonePermission')));
    expect(before, isNot(contains('flutter_pcm_player')));
    expect(before, isNot(contains('opus')));
    expect(before, isNot(contains('SherpaVoice')));
    expect(before, isNot(contains('KeywordSpotter')));
    expect(main, contains('immersiveSticky'));
    expect(main, isNot(contains('setPreferredOrientations')));
    expect(main, isNot(contains('DeviceOrientation')));
    expect(before, isNot(contains('VoiceBridge')));
    expect(before, isNot(contains('SpeechRecognizer')));
    expect(before, isNot(contains('RECORD_AUDIO')));
  });

  test('wake word starts only after first frame', () {
    expect(
      File('android/app/src/main/kotlin/cn/wumin/clock/SherpaVoice.kt').existsSync(),
      isTrue,
    );
    final sherpa =
        File('android/app/src/main/kotlin/cn/wumin/clock/SherpaVoice.kt').readAsStringSync();
    expect(sherpa, contains('loadLibrary'));
    expect(sherpa, contains('KeywordSpotter'));
    expect(sherpa, contains('silenceCommitMs'));
    final wakeService =
        File('android/app/src/main/kotlin/cn/wumin/clock/WakeService.kt').readAsStringSync();
    expect(wakeService, contains('SherpaVoice'));
    final ipc = File('android/app/src/main/kotlin/cn/wumin/clock/WakeIpc.kt').readAsStringSync();
    expect(ipc, contains('cn.wumin.clock.WakeService'));
    expect(ipc, isNot(contains('KeywordSpotter')));
    expect(ipc, isNot(contains('loadLibrary')));
    final tts = File('android/app/src/main/kotlin/cn/wumin/clock/ClockTts.kt').readAsStringSync();
    expect(tts, contains('TextToSpeech'));
    expect(tts, contains('STREAM_MUSIC'));
    expect(tts, contains('playCue'));
    expect(tts, contains('R.raw.chime'));
    expect(tts, isNot(contains('OnBackInvokedCallback')));
    final tab = File('lib/assistant/ui/assistant_tab.dart').readAsStringSync();
    expect(tab, contains('addPostFrameCallback'));
    expect(tab, contains('bootstrapAfterFirstFrame'));
    expect(tab, contains('CircularAlbum'));
    expect(tab, contains('clamp(180.0, 280.0)'));
    expect(tab, contains('今日日程'));
    expect(tab, contains('AppShortcutStrip'));
    expect(tab, contains('Orientation.landscape'));
    expect(tab, contains('flex: 2'));
    expect(tab, contains('flex: 1'));
    expect(tab, isNot(contains('clamp(112.0, 156.0)')));
    expect(tab, isNot(contains('CharacterFace')));
    expect(tab, isNot(contains('onLongPressStart')));
    expect(tab, isNot(contains('beginHoldTalk')));
    expect(tab, isNot(contains('assistant-input')));
    expect(tab, isNot(contains('也可以打字')));
    expect(tab, isNot(contains('assistant-album-status')));
    expect(tab, isNot(contains('albumStatus')));
    expect(tab, isNot(contains('assistant-mic')));
    expect(tab, isNot(contains('toggleConversation')));
    expect(tab, isNot(contains('Icons.mic')));

    final state = File('lib/assistant/assistant_state.dart').readAsStringSync();
    expect(state, contains('startWake'));
    expect(state, contains('startConversation'));
    expect(state, contains('bootstrapAfterFirstFrame'));
    expect(state, contains('Duration(seconds: 2)'));
    expect(state, contains('voice.speak'));
    expect(state, contains("voice.speak('我在'"));
    expect(state, contains('onRecordingStarted'));
    expect(state, contains('if (wakeReady && _wakeArmedPhrase == phrase) return;'));
    expect(state, contains('if (!_clockInFront) return;'));
    expect(state, contains('_acceptRecording != _micGeneration'));
    expect(state, contains('Wake first. The album download must not delay the microphone.'));
    final wakeFirst = state.indexOf('Wake first. The album download must not delay the microphone.');
    expect(state.indexOf('await _maybeStartWake();', wakeFirst), lessThan(state.indexOf('await _refreshAlbum();', wakeFirst)));
    expect(state, contains('pauseForOtherApp'));
    expect(state, contains('isSpokenEnd'));
    expect(state, contains('listenIdle'));
    expect(state, isNot(contains('toggleConversation')));
    expect(state, contains('synthesizeVolcTts'));
    expect(state, contains('answerClock'));
    expect(state, isNot(contains('SherpaVoice')));
    expect(state, isNot(contains('beginHoldTalk')));

    final kotlin = File(
      'android/app/src/main/kotlin/cn/wumin/clock/VoiceBridge.kt',
    ).readAsStringSync();
    expect(kotlin, contains('startWake'));
    expect(kotlin, contains('onRequestPermissionsResult'));
    expect(kotlin, contains('scheduleRestart'));
    expect(kotlin, isNot(contains('SpeechRecognizer')));
    expect(kotlin, contains('WakeIpc'));
    expect(kotlin, contains('ClockTts'));
    expect(kotlin, contains('setClassName'));
    expect(kotlin, isNot(contains('SherpaVoice')));
    expect(kotlin, isNot(contains('KeywordSpotter')));
    expect(kotlin, isNot(contains('loadLibrary')));
    expect(kotlin, isNot(contains('onnxruntime')));
    expect(kotlin, isNot(contains('FlutterActivity')));
    expect(kotlin, isNot(contains('OnBackInvokedCallback')));
    expect(kotlin, isNot(contains('WakeService::class')));

    final shortcuts = File('lib/assistant/ui/app_shortcuts.dart').readAsStringSync();
    expect(shortcuts, contains('QQ音乐'));
    expect(shortcuts, contains('英语听说'));
    expect(shortcuts, contains('央视新闻'));
    expect(shortcuts, contains('assistant-app-add'));
    expect(shortcuts, isNot(contains('PageView')));
    expect(shortcuts, isNot(contains('http://')));
    expect(shortcuts, isNot(contains('https://')));
    final launcher = File('lib/native/app_launcher.dart').readAsStringSync();
    expect(launcher, contains('cn.wumin.clock/apps'));
    expect(launcher, contains('installed'));
    expect(launcher, isNot(contains('http')));
    final nativeLauncher = File(
      'android/app/src/main/kotlin/cn/wumin/clock/AppLauncher.kt',
    ).readAsStringSync();
    expect(nativeLauncher, contains('getLaunchIntentForPackage'));
    expect(nativeLauncher, contains('queryIntentActivities'));
    expect(nativeLauncher, contains('recycle = false'));
    expect(nativeLauncher, contains('killBackgroundProcesses'));
    expect(nativeLauncher, contains('removeTask'));
    expect(nativeLauncher, contains('forceStopPackage'));
    expect(nativeLauncher, contains('moveTaskToFront'));
    expect(nativeLauncher, contains('current(context)?.announced = true'));
    expect(nativeLauncher, isNot(contains('open.announced = true')));
    expect(nativeLauncher, isNot(contains('KEYCODE_MEDIA_STOP')));
    expect(nativeLauncher, isNot(contains('dispatchMediaKeyEvent')));
    expect(nativeLauncher, isNot(contains('ACTION_VIEW')));
    final settings = File('lib/assistant/ui/settings_screen.dart').readAsStringSync();
    expect(settings, contains('doubao-settings-row'));
    expect(settings, contains('class DoubaoSettingsPage'));
    expect(
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
      contains('KILL_BACKGROUND_PROCESSES'),
    );
    expect(nativeLauncher, isNot(contains('http')));
    expect(nativeLauncher, isNot(contains('SherpaVoice')));
    final host = File(
      'android/app/src/main/kotlin/cn/wumin/clock/MainActivity.kt',
    ).readAsStringSync();
    expect(host, contains('AppLauncher.handle'));
    expect(host, contains('FlutterFragmentActivity'));
  });

  test('native ring uses MediaPlayer, STREAM_MUSIC and setAlarmClock', () {
    final scheduler = File(
      'android/app/src/main/kotlin/cn/wumin/clock/AlarmScheduler.kt',
    ).readAsStringSync();
    expect(scheduler, contains('setAlarmClock'));
    expect(scheduler, contains('TimeZone.getDefault()'));
    expect(scheduler, contains('Calendar.getInstance()'));
    expect(scheduler, contains('%04d-%02d-%02dT%02d:%02d:%02d'));
    expect(scheduler, isNot(contains('Asia/Shanghai')));

    final player = File(
      'android/app/src/main/kotlin/cn/wumin/clock/RingPlayer.kt',
    ).readAsStringSync();
    expect(player, contains('MediaPlayer'));
    expect(player, contains('STREAM_MUSIC'));
    expect(player, contains('isLooping = true'));
    expect(player, contains('R.raw.radar'));
    expect(player, contains('flutter_assets/assets/sounds/'));
    expect(player, isNot(contains('AudioTrack')));
    expect(player, isNot(contains('SystemSound')));
  });
}

(int, int) _jpegSize(List<int> bytes) {
  var i = 2;
  while (i + 8 < bytes.length && bytes[i] == 0xFF) {
    final marker = bytes[i + 1];
    if (marker == 0xC0 || marker == 0xC1 || marker == 0xC2) {
      final height = (bytes[i + 5] << 8) | bytes[i + 6];
      final width = (bytes[i + 7] << 8) | bytes[i + 8];
      return (width, height);
    }
    if (marker == 0xD8 || marker == 0xD9 || (marker >= 0xD0 && marker <= 0xD7)) {
      i += 2;
      continue;
    }
    final len = (bytes[i + 2] << 8) | bytes[i + 3];
    i += 2 + len;
  }
  fail('JPEG SOF not found');
}
