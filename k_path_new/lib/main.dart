import 'dart:async';
import 'dart:isolate';
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

// 1. 백그라운드 작업 핸들러
@pragma('vm:entry-point')
void startCallback() {
  FlutterForegroundTask.setTaskHandler(MyTaskHandler());
}

class MyTaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, SendPort? sendPort) async {
    print('K-path 추적 서비스 시작');
  }

  @override
  Future<void> onRepeatEvent(DateTime timestamp, SendPort? sendPort) async {
    Position position = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );

    FlutterForegroundTask.updateService(
      notificationTitle: 'K-path 트레킹 중',
      notificationText: '위도: ${position.latitude.toStringAsFixed(5)}, 경도: ${position.longitude.toStringAsFixed(5)}',
    );

    // Map 형태로 안전하게 데이터 전송
    sendPort?.send({
      'lat': position.latitude,
      'lng': position.longitude,
    });
  }

  @override
  Future<void> onDestroy(DateTime timestamp, SendPort? sendPort) async {
    print('K-path 추적 서비스 종료');
  }
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const KPathApp());
}

class KPathApp extends StatelessWidget {
  const KPathApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'K-path',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.green),
        useMaterial3: true,
      ),
      home: const KPathHomePage(),
    );
  }
}

class KPathHomePage extends StatefulWidget {
  const KPathHomePage({super.key});

  @override
  State<KPathHomePage> createState() => _KPathHomePageState();
}

class _KPathHomePageState extends State<KPathHomePage> {
  ReceivePort? _receivePort;
  String _currentLocation = "정지 상태";

  @override
  void initState() {
    super.initState();
    _initForegroundTask();
    _requestPermissions();
  }

  void _initForegroundTask() {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'k_path_service',
        channelName: 'K-path 추적',
        channelImportance: NotificationChannelImportance.HIGH,
        priority: NotificationPriority.HIGH,
        iconData: const NotificationIconData(
          resType: ResourceType.mipmap,
          resPrefix: ResourcePrefix.ic,
          name: 'launcher',
        ),
      ),
      // [에러 해결 핵심] iOS 옵션을 필수로 넣어줘야 빌드 에러가 나지 않습니다.
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: true,
        playSound: false,
      ),
      foregroundTaskOptions: const ForegroundTaskOptions(
        interval: 5000,
        isOnceEvent: false,
        autoRunOnBoot: true,
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
  }

  Future<void> _requestPermissions() async {
    await [Permission.location, Permission.notification].request();
    if (await Permission.location.isGranted) {
      await Permission.locationAlways.request();
    }
    if (await Permission.ignoreBatteryOptimizations.isDenied) {
      await Permission.ignoreBatteryOptimizations.request();
    }
  }

  Future<void> _startTracking() async {
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.restartService();
    } else {
      final bool success = await FlutterForegroundTask.startService(
        notificationTitle: 'K-path 시작',
        notificationText: '위치 수집 중...',
        callback: startCallback,
      );
      
      if (success) {
        _receivePort = FlutterForegroundTask.receivePort;
        _receivePort?.listen((data) {
          if (data is Map) {
            setState(() {
              _currentLocation = "${data['lat'].toStringAsFixed(5)}, ${data['lng'].toStringAsFixed(5)}";
            });
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return WithForegroundTask(
      child: Scaffold(
        appBar: AppBar(title: const Text('K-path GPS 트레커'), centerTitle: true),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.hiking, size: 100, color: Colors.green),
              const SizedBox(height: 20),
              const Text('현재 좌표 (5초마다 갱신)', style: TextStyle(color: Colors.grey)),
              const SizedBox(height: 10),
              Text(_currentLocation, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
              const SizedBox(height: 40),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ElevatedButton.icon(
                    onPressed: _startTracking, 
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('트레킹 시작')
                  ),
                  const SizedBox(width: 20),
                  ElevatedButton.icon(
                    onPressed: () => FlutterForegroundTask.stopService(),
                    icon: const Icon(Icons.stop),
                    label: const Text('종료'),
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade50),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}