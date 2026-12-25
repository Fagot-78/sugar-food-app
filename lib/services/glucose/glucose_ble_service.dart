import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import '../../utils/app_logger.dart';
import 'glucose_parser.dart';
import 'glucose_import_service.dart';

enum GlucoseStatus { idle, scanning, connecting, connected, notFound, error }

class GlucoseBleService {
  static final instance = GlucoseBleService._();
  GlucoseBleService._();

  static final glucoseSvc = Guid('00001808-0000-1000-8000-00805f9b34fb');
  static final glucoseMeas = Guid('00002a18-0000-1000-8000-00805f9b34fb');
  static final racp = Guid('00002a52-0000-1000-8000-00805f9b34fb');

  final status = ValueNotifier<GlucoseStatus>(GlucoseStatus.idle);
  final log = ValueNotifier<List<String>>([]);

  BluetoothDevice? _dev;
  BluetoothCharacteristic? _racpChar;
  StreamSubscription<List<int>>? _notifySub;
  StreamSubscription<List<ScanResult>>? _scanSub;

  void _addLog(String m) {
    final line = '${DateTime.now().toString().substring(11, 19)}  $m';
    final cur = List<String>.from(log.value)..insert(0, line);
    if (cur.length > 50) cur.removeRange(50, cur.length);
    log.value = cur;
    AppLogger.log('BLE: $m');
  }

  Future<void> scanAndConnect() async {
    status.value = GlucoseStatus.scanning;
    _addLog('Сканирование...');

    // Проверяем, что Bluetooth включён
    try {
      final adapterState = await FlutterBluePlus.adapterState.first;
      if (adapterState != BluetoothAdapterState.on) {
        _addLog('Bluetooth выключен (state=$adapterState). Включаем...');
        try {
          await FlutterBluePlus.turnOn();
        } catch (e) {
          _addLog('Не удалось включить Bluetooth: $e');
          status.value = GlucoseStatus.error;
          return;
        }
      }
    } catch (e) {
      _addLog('Ошибка проверки адаптера: $e');
      status.value = GlucoseStatus.error;
      return;
    }

    // Сканируем. Системный диалог разрешений появится автоматически,
    // если разрешения прописаны в AndroidManifest.xml.
    final completer = Completer<BluetoothDevice?>();
    await _scanSub?.cancel();
    _scanSub = FlutterBluePlus.scanResults.listen((rs) {
      for (final r in rs) {
        final n = r.device.platformName;
        if (n.startsWith('meter+') || n.toLowerCase().contains('accu')) {
          if (!completer.isCompleted) completer.complete(r.device);
        }
      }
    });
    try {
      await FlutterBluePlus.startScan(
        withServices: [glucoseSvc],
        timeout: const Duration(seconds: 12),
      );
    } catch (e) {
      _addLog('Ошибка сканирования: $e');
      _addLog('Проверьте разрешения Bluetooth в настройках приложения');
      await FlutterBluePlus.stopScan();
      status.value = GlucoseStatus.error;
      return;
    }
    final dev = await completer.future.timeout(
      const Duration(seconds: 14),
      onTimeout: () => null,
    );
    await FlutterBluePlus.stopScan();
    if (dev == null) {
      status.value = GlucoseStatus.notFound;
      _addLog('Не найдено');
      return;
    }
    await _connect(dev);
  }

  Future<void> _connect(BluetoothDevice dev) async {
    status.value = GlucoseStatus.connecting;
    _dev = dev;
    try {
      await dev.connect(autoConnect: false);
      try {
        await dev.createBond();
      } catch (_) {}
      await dev.requestMtu(517);
      final svcs = await dev.discoverServices();
      for (final s in svcs) {
        if (s.serviceUuid != glucoseSvc) continue;
        for (final c in s.characteristics) {
          if (c.characteristicUuid == glucoseMeas) {
            await c.setNotifyValue(true);
            await _notifySub?.cancel();
            _notifySub = c.onValueReceived.listen(_onGlucose);
          }
          if (c.characteristicUuid == racp) {
            _racpChar = c;
            await c.setNotifyValue(true);
            c.onValueReceived.listen((v) =>
                _addLog('RACP <- ${_hex(Uint8List.fromList(v))}'));
          }
        }
      }
      status.value = GlucoseStatus.connected;
      _addLog('Подключено ✓');
    } catch (e) {
      status.value = GlucoseStatus.error;
      _addLog('Ошибка: $e');
    }
  }

  void _onGlucose(List<int> bytes) {
    final d = Uint8List.fromList(bytes);
    final cands = <String>[];
    _addLog('Glucose <- ${_hex(d)}');
    final p = parseGlucoseMeasurement(d, debugCandidates: cands);
    if (p == null) {
      _addLog('НЕ РАСПОЗНАНО. кандидаты: ${cands.join(', ')}');
      return;
    }
    GlucoseImportService.instance.importPacket(p).then((added) =>
        _addLog(added ? '+ ${p.valueMmol.toStringAsFixed(1)} ммоль/л' : 'дубль'));
  }

  Future<void> requestHistory() async {
    final c = _racpChar;
    if (c == null) {
      _addLog('Нет RACP — сначала подключитесь');
      return;
    }
    _addLog('Запрос истории (01 01)...');
    await c.write([0x01, 0x01], withoutResponse: false);
  }

  Future<void> disconnect() async {
    await _notifySub?.cancel();
    await _dev?.disconnect();
    _dev = null;
    status.value = GlucoseStatus.idle;
    _addLog('Отключено');
  }

  static String _hex(Uint8List b) =>
      b.map((e) => e.toRadixString(16).padLeft(2, '0')).join(' ');
}
