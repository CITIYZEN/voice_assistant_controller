import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:voice_assistant_controller/main.dart';
import 'package:voice_assistant_controller/services/hardware_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const bluetoothChannel = MethodChannel(HardwareBridge.bluetoothChannelName);
  const codec = StandardMethodCodec();

  Future<void> simulateNativeCallback(String method, [dynamic arguments]) async {
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      HardwareBridge.bluetoothChannelName,
      codec.encodeMethodCall(MethodCall(method, arguments)),
      (_) {},
    );
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(bluetoothChannel, null);
  });

  group('M1: MissingPluginException Safety', () {
    test('All Bluetooth methods and hardware TX handle MissingPluginException cleanly', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(bluetoothChannel, null);

      final bridge = HardwareBridge();
      addTearDown(bridge.dispose);

      expect(await bridge.requestBluetoothPermissions(), isFalse);
      expect(bridge.bluetoothError, isNull);

      expect(await bridge.refreshPairedDevices(), isEmpty);
      expect(bridge.pairedDevices, isEmpty);
      expect(bridge.isLoadingPairedDevices, isFalse);
      expect(bridge.bluetoothError, isNull);

      expect(await bridge.connectBluetooth('00:14:03:05:59:12'), isFalse);
      expect(bridge.isBluetoothConnected, isFalse);
      expect(bridge.isBluetoothConnecting, isFalse);
      expect(bridge.bluetoothError, isNull);

      await bridge.disconnectBluetooth();
      expect(bridge.isBluetoothConnected, isFalse);

      expect(await bridge.syncBluetoothStatus(), isFalse);
      expect(bridge.isBluetoothConnected, isFalse);

      bridge.setMode(BridgeMode.hardware);
      bridge.setTransport(HardwareTransport.bluetooth);
      await bridge.sendCommand('R1_ON');
      expect(bridge.relay1On, isTrue);
      expect(
        bridge.serialLogs.any(
          (entry) =>
              entry.direction == 'SYS' &&
              entry.message.contains('Not connected to HC-05 / HC-06'),
        ),
        isTrue,
      );

      await Future<void>.delayed(const Duration(milliseconds: 110));
    });
  });

  group('M1: Paired Devices & Permissions Contract', () {
    test('BluetoothDeviceInfo.fromMap applies safe defaults and value equality', () {
      final unknown = BluetoothDeviceInfo.fromMap({
        'name': '   ',
        'address': ' 00:14:03:05:59:12 ',
        'isHcModule': true,
      });
      expect(unknown.name, 'Unknown Device');
      expect(unknown.address, '00:14:03:05:59:12');
      expect(unknown.isHcModule, isTrue);

      const a = BluetoothDeviceInfo(
        name: 'HC-06',
        address: '00:14:03:05:59:12',
        isHcModule: true,
      );
      const b = BluetoothDeviceInfo(
        name: 'HC-06',
        address: '00:14:03:05:59:12',
        isHcModule: true,
      );
      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
    });

    test('requestBluetoothPermissions returns true on grant and sets bluetoothError on denial/exception', () async {
      bool? nextGrant = true;
      PlatformException? nextException;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(bluetoothChannel, (call) async {
        if (call.method == 'requestPermissions') {
          final exception = nextException;
          if (exception != null) throw exception;
          return nextGrant;
        }
        return null;
      });

      final bridge = HardwareBridge();
      addTearDown(bridge.dispose);

      expect(await bridge.requestBluetoothPermissions(), isTrue);
      expect(bridge.bluetoothError, isNull);

      nextGrant = false;
      expect(await bridge.requestBluetoothPermissions(), isFalse);
      expect(bridge.bluetoothError, 'Bluetooth permission denied.');

      nextException = PlatformException(
        code: 'PERMISSION_DENIED',
        message: 'Nearby devices permission required.',
      );
      expect(await bridge.requestBluetoothPermissions(), isFalse);
      expect(bridge.bluetoothError, 'Nearby devices permission required.');
    });

    test('refreshPairedDevices maps HC-05/HC-06 and non-HC devices and handles PlatformException', () async {
      var shouldThrow = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(bluetoothChannel, (call) async {
        if (call.method == 'getPairedDevices') {
          if (shouldThrow) {
            throw PlatformException(
              code: 'PERMISSION_DENIED',
              message: 'Nearby devices permission required.',
            );
          }
          return [
            {
              'name': 'HC-06',
              'address': '00:14:03:05:59:12',
              'isHcModule': true,
            },
            {
              'name': 'Pixel Buds',
              'address': 'AA:BB:CC:DD:EE:FF',
              'isHcModule': false,
            },
          ];
        }
        return null;
      });

      final bridge = HardwareBridge();
      addTearDown(bridge.dispose);

      final devices = await bridge.refreshPairedDevices();
      expect(devices, hasLength(2));
      expect(bridge.pairedDevices, hasLength(2));
      expect(bridge.pairedDevices[0].name, 'HC-06');
      expect(bridge.pairedDevices[0].address, '00:14:03:05:59:12');
      expect(bridge.pairedDevices[0].isHcModule, isTrue);
      expect(bridge.pairedDevices[1].name, 'Pixel Buds');
      expect(bridge.pairedDevices[1].address, 'AA:BB:CC:DD:EE:FF');
      expect(bridge.pairedDevices[1].isHcModule, isFalse);
      expect(bridge.bluetoothError, isNull);
      expect(bridge.isLoadingPairedDevices, isFalse);
      expect(
        () => bridge.pairedDevices.add(
          const BluetoothDeviceInfo(name: 'X', address: '00:00:00:00:00:00'),
        ),
        throwsUnsupportedError,
      );

      shouldThrow = true;
      final afterError = await bridge.refreshPairedDevices();
      expect(afterError, isEmpty);
      expect(bridge.pairedDevices, isEmpty);
      expect(bridge.bluetoothError, 'Nearby devices permission required.');
      expect(bridge.isLoadingPairedDevices, isFalse);
    });
  });

  group('M1: Connect, Newline-Terminated TX, RX Callback, Disconnect & Sync', () {
    test('connectBluetooth rejects blank address without invoking channel', () async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(bluetoothChannel, (call) async {
        calls.add(call);
        return null;
      });

      final bridge = HardwareBridge();
      addTearDown(bridge.dispose);

      expect(await bridge.connectBluetooth('   '), isFalse);
      expect(bridge.bluetoothError, 'Missing Bluetooth device MAC address.');
      expect(calls, isEmpty);
    });

    test('Full SPP lifecycle: connect, newline-terminated TX, onBluetoothRx, onBluetoothDisconnected, disconnect, syncBluetoothStatus', () async {
      final calls = <MethodCall>[];
      var nativeConnected = false;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(bluetoothChannel, (call) async {
        calls.add(call);
        switch (call.method) {
          case 'connect':
            nativeConnected = true;
            return {
              'connected': true,
              'name': 'HC-06',
              'address': '00:14:03:05:59:12',
              'sppUuid': '00001101-0000-1000-8000-00805f9b34fb',
            };
          case 'send':
            final payload = (call.arguments as Map)['payload'] as String;
            return payload.length;
          case 'disconnect':
            nativeConnected = false;
            return true;
          case 'getConnectionStatus':
            return {
              'connected': nativeConnected,
              'name': nativeConnected ? 'HC-06' : null,
              'address': nativeConnected ? '00:14:03:05:59:12' : null,
              'sppUuid': '00001101-0000-1000-8000-00805f9b34fb',
            };
        }
        return null;
      });

      final bridge = HardwareBridge();
      addTearDown(bridge.dispose);

      // Connect
      final connected = await bridge.connectBluetooth(' 00:14:03:05:59:12 ');
      expect(connected, isTrue);
      expect(bridge.isBluetoothConnected, isTrue);
      expect(bridge.isBluetoothConnecting, isFalse);
      expect(bridge.connectedDeviceName, 'HC-06');
      expect(bridge.connectedDeviceAddress, '00:14:03:05:59:12');
      expect(bridge.bluetoothError, isNull);
      expect(calls[calls.length - 2].method, 'connect');
      expect(calls[calls.length - 2].arguments, {'address': '00:14:03:05:59:12'});
      expect(calls.last.method, 'send');
      expect(calls.last.arguments, {'payload': 'STATUS\n'});

      // Switch to hardware + Bluetooth and send R1_ON -> exact '\n' termination
      bridge.setMode(BridgeMode.hardware);
      bridge.setTransport(HardwareTransport.bluetooth);
      await bridge.sendCommand('R1_ON');

      expect(bridge.relay1On, isTrue);
      expect(calls.last.method, 'send');
      expect(calls.last.arguments, {'payload': 'R1_ON\n'});

      // Switching mode/transport keeps active Bluetooth connection intact
      bridge.setMode(BridgeMode.simulation);
      expect(bridge.isBluetoothConnected, isTrue);
      bridge.setMode(BridgeMode.hardware);
      bridge.setTransport(HardwareTransport.wifiHttp);
      expect(bridge.isBluetoothConnected, isTrue);
      bridge.setTransport(HardwareTransport.bluetooth);

      // Simulate native -> Dart onBluetoothRx
      await simulateNativeCallback('onBluetoothRx', {'line': 'ACK: Relay 1 ON'});
      expect(bridge.rxBlinking, isTrue);
      expect(
        bridge.serialLogs.any(
          (e) => e.direction == 'RX' && e.message == '[RX <- Arduino]: "ACK: Relay 1 ON"',
        ),
        isTrue,
      );

      // Blank RX line should be ignored
      final rxCountBeforeBlank =
          bridge.serialLogs.where((e) => e.direction == 'RX').length;
      await simulateNativeCallback('onBluetoothRx', {'line': '   '});
      expect(
        bridge.serialLogs.where((e) => e.direction == 'RX').length,
        rxCountBeforeBlank,
      );

      // Simulate native -> Dart onBluetoothDisconnected
      await simulateNativeCallback(
        'onBluetoothDisconnected',
        {'name': 'HC-06', 'reason': 'Connection lost'},
      );
      expect(bridge.isBluetoothConnected, isFalse);
      expect(bridge.connectedDeviceName, isNull);
      expect(bridge.connectedDeviceAddress, isNull);
      expect(bridge.bluetoothError, 'Connection lost');

      // Duplicate onBluetoothDisconnected is idempotent (no duplicate disconnect log)
      final disconnectLogsBefore = bridge.serialLogs
          .where((e) => e.message.contains('Disconnected from HC-06'))
          .length;
      await simulateNativeCallback(
        'onBluetoothDisconnected',
        {'name': 'HC-06', 'reason': 'Duplicate reason'},
      );
      expect(bridge.bluetoothError, 'Connection lost');
      expect(
        bridge.serialLogs
            .where((e) => e.message.contains('Disconnected from HC-06'))
            .length,
        disconnectLogsBefore,
      );

      // Send while disconnected must not invoke native send and must log SYS notice
      final sendCountBefore = calls.where((c) => c.method == 'send').length;
      await bridge.sendCommand('R2_ON');
      expect(calls.where((c) => c.method == 'send').length, sendCountBefore);
      expect(
        bridge.serialLogs.any(
          (e) =>
              e.direction == 'SYS' &&
              e.message.contains('Not connected to HC-05 / HC-06'),
        ),
        isTrue,
      );

      // syncBluetoothStatus restores connected state if native socket is connected
      nativeConnected = true;
      expect(await bridge.syncBluetoothStatus(), isTrue);
      expect(bridge.isBluetoothConnected, isTrue);
      expect(bridge.connectedDeviceName, 'HC-06');
      expect(bridge.connectedDeviceAddress, '00:14:03:05:59:12');

      // disconnectBluetooth invokes native disconnect and clears state
      await bridge.disconnectBluetooth();
      expect(calls.any((c) => c.method == 'disconnect'), isTrue);
      expect(bridge.isBluetoothConnected, isFalse);
      expect(bridge.connectedDeviceName, isNull);
      expect(bridge.connectedDeviceAddress, isNull);
      expect(bridge.bluetoothError, isNull);

      // syncBluetoothStatus reflects native disconnected state
      expect(await bridge.syncBluetoothStatus(), isFalse);
      expect(bridge.isBluetoothConnected, isFalse);

      await Future<void>.delayed(const Duration(milliseconds: 110));
    });

    test('send PlatformException SEND_FAILED clears connected state and preserves idempotency with onBluetoothDisconnected', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(bluetoothChannel, (call) async {
        switch (call.method) {
          case 'connect':
            return {
              'connected': true,
              'name': 'HC-05',
              'address': '98:D3:31:F5:12:34',
            };
          case 'send':
            throw PlatformException(
              code: 'SEND_FAILED',
              message: 'Bluetooth write failed: Broken pipe',
            );
          case 'disconnect':
            return true;
        }
        return null;
      });

      final bridge = HardwareBridge();
      addTearDown(bridge.dispose);

      expect(await bridge.connectBluetooth('98:D3:31:F5:12:34'), isTrue);
      bridge.setMode(BridgeMode.hardware);
      bridge.setTransport(HardwareTransport.bluetooth);

      await bridge.sendCommand('R1_ON');
      expect(bridge.isBluetoothConnected, isFalse);
      expect(bridge.connectedDeviceName, isNull);
      expect(bridge.connectedDeviceAddress, isNull);
      expect(bridge.bluetoothError, 'Bluetooth write failed: Broken pipe');

      // Follow-up onBluetoothDisconnected after SEND_FAILED must not overwrite error
      await simulateNativeCallback(
        'onBluetoothDisconnected',
        {'name': 'HC-05', 'reason': 'Connection lost'},
      );
      expect(bridge.bluetoothError, 'Bluetooth write failed: Broken pipe');

      await Future<void>.delayed(const Duration(milliseconds: 110));
    });
  });

  group('M1: Concurrency, Generation & Disposal Race Guards', () {
    test('disconnectBluetooth() during in-flight connect invalidates stale completion and closes native socket', () async {
      final connectCompleter = Completer<Map<dynamic, dynamic>>();
      var disconnectCalls = 0;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(bluetoothChannel, (call) async {
        if (call.method == 'connect') {
          return connectCompleter.future;
        }
        if (call.method == 'disconnect') {
          disconnectCalls++;
          return true;
        }
        return null;
      });

      final bridge = HardwareBridge();
      addTearDown(bridge.dispose);

      final connectFuture = bridge.connectBluetooth('00:14:03:05:59:12');
      expect(bridge.isBluetoothConnecting, isTrue);

      // Disconnect while connect is still awaiting native socket
      await bridge.disconnectBluetooth();
      expect(bridge.isBluetoothConnecting, isFalse);
      expect(bridge.isBluetoothConnected, isFalse);
      expect(disconnectCalls, 1);

      // Native connect finally resolves with connected: true -> must be ignored and disconnected
      connectCompleter.complete({
        'connected': true,
        'name': 'HC-06',
        'address': '00:14:03:05:59:12',
      });

      expect(await connectFuture, isFalse);
      await Future<void>.delayed(Duration.zero);

      expect(bridge.isBluetoothConnected, isFalse);
      expect(bridge.connectedDeviceAddress, isNull);
      expect(disconnectCalls, 2);
    });

    test('Re-entrant refreshPairedDevices and overlapping permission/connect calls are guarded', () async {
      final devicesCompleter = Completer<List<dynamic>>();
      var getPairedCalls = 0;
      var permissionCalls = 0;
      var connectCalls = 0;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(bluetoothChannel, (call) async {
        switch (call.method) {
          case 'getPairedDevices':
            getPairedCalls++;
            return devicesCompleter.future;
          case 'requestPermissions':
            permissionCalls++;
            return true;
          case 'connect':
            connectCalls++;
            return {'connected': true, 'name': 'HC-06', 'address': '00:14:03:05:59:12'};
        }
        return null;
      });

      final bridge = HardwareBridge();
      addTearDown(bridge.dispose);

      final firstRefresh = bridge.refreshPairedDevices();
      expect(bridge.isLoadingPairedDevices, isTrue);

      // Overlapping calls while first refresh is still running must short-circuit
      final secondRefresh = await bridge.refreshPairedDevices();
      expect(secondRefresh, isEmpty);
      expect(await bridge.requestBluetoothPermissions(), isFalse);
      expect(await bridge.connectBluetooth('00:14:03:05:59:12'), isFalse);

      expect(getPairedCalls, 1);
      expect(permissionCalls, 0);
      expect(connectCalls, 0);

      devicesCompleter.complete([
        {
          'name': 'HC-06',
          'address': '00:14:03:05:59:12',
          'isHcModule': true,
        },
      ]);

      final result = await firstRefresh;
      expect(result, hasLength(1));
      expect(bridge.isLoadingPairedDevices, isFalse);
    });

    test('Disposing an older HardwareBridge does not clear a newer instance incoming MethodChannel handler', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(bluetoothChannel, (call) async {
        if (call.method == 'disconnect') return true;
        return null;
      });

      final oldBridge = HardwareBridge();
      final newBridge = HardwareBridge();
      addTearDown(newBridge.dispose);

      // Disposing oldBridge must leave newBridge's handler intact
      oldBridge.dispose();

      await simulateNativeCallback('onBluetoothRx', {'line': 'ACK: Ready'});
      expect(
        newBridge.serialLogs.any(
          (e) => e.direction == 'RX' && e.message == '[RX <- Arduino]: "ACK: Ready"',
        ),
        isTrue,
      );

      await Future<void>.delayed(const Duration(milliseconds: 110));
    });
  });

  group('M2: Hub Settings Bluetooth Picker Widget Tests', () {
    testWidgets(
        'Hub Settings lists bonded HC-06/HC-05 devices, connects, disconnects, and closes cleanly',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      var nativeConnected = false;
      final connectAddresses = <String>[];
      var disconnectCalls = 0;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(bluetoothChannel, (call) async {
        switch (call.method) {
          case 'getPairedDevices':
            return [
              {
                'name': 'HC-06',
                'address': '00:14:03:05:59:12',
                'isHcModule': true,
              },
              {
                'name': 'HC-05',
                'address': '98:D3:31:F5:12:34',
                'isHcModule': true,
              },
            ];
          case 'getConnectionStatus':
            return {
              'connected': nativeConnected,
              'name': nativeConnected ? 'HC-06' : null,
              'address': nativeConnected ? '00:14:03:05:59:12' : null,
            };
          case 'connect':
            final address = (call.arguments as Map)['address'] as String;
            connectAddresses.add(address);
            nativeConnected = true;
            return {
              'connected': true,
              'name': 'HC-06',
              'address': address,
            };
          case 'disconnect':
            disconnectCalls++;
            nativeConnected = false;
            return true;
        }
        return null;
      });

      await tester.pumpWidget(const VoiceAssistantApp());
      await tester.pumpAndSettle();

      // Open Hub Settings -> Hardware Mode -> Bluetooth HC-05/06
      await tester.tap(find.text('Simulation Mode'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Hardware Mode'));
      await tester.tap(find.text('Hardware Mode'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Bluetooth HC-05/06'));
      await tester.tap(find.text('Bluetooth HC-05/06'));
      await tester.pumpAndSettle();

      // Bonded devices and MAC addresses render in the picker
      expect(find.text('HC-06'), findsOneWidget);
      expect(find.text('00:14:03:05:59:12'), findsOneWidget);
      expect(find.text('HC-05'), findsOneWidget);
      expect(find.text('98:D3:31:F5:12:34'), findsOneWidget);
      expect(find.text('HC'), findsNWidgets(2));
      expect(find.text('Not connected'), findsOneWidget);

      // Tap Connect on HC-06 (first device in list)
      final connectButton = find.text('Connect').first;
      await tester.ensureVisible(connectButton);
      await tester.tap(connectButton);
      await tester.pumpAndSettle();

      expect(connectAddresses, ['00:14:03:05:59:12']);
      expect(find.text('Connected: HC-06'), findsOneWidget);
      expect(find.text('Disconnect'), findsNWidgets(2));

      // Tap Disconnect
      final disconnectButton = find.text('Disconnect').first;
      await tester.ensureVisible(disconnectButton);
      await tester.tap(disconnectButton);
      await tester.pumpAndSettle();

      expect(disconnectCalls, 1);
      expect(find.text('Not connected'), findsOneWidget);
      expect(find.text('Connect'), findsNWidgets(2));

      // Close sheet cleanly via Icons.close
      await tester.ensureVisible(find.byIcon(Icons.close));
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(find.text('Hub Settings'), findsNothing);
    });

    testWidgets(
        'Hub Settings displays error banner on getPairedDevices/connect PlatformException and supports Allow/Retry',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      var pairedCallCount = 0;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(bluetoothChannel, (call) async {
        switch (call.method) {
          case 'getPairedDevices':
            pairedCallCount++;
            if (pairedCallCount == 1) {
              throw PlatformException(
                code: 'PERMISSION_DENIED',
                message: 'Bluetooth permission required.',
              );
            }
            return [
              {
                'name': 'HC-06',
                'address': '00:14:03:05:59:12',
                'isHcModule': true,
              },
            ];
          case 'getConnectionStatus':
            return {'connected': false};
          case 'connect':
            throw PlatformException(
              code: 'CONNECT_FAILED',
              message: 'RFCOMM socket timeout.',
            );
        }
        return null;
      });

      await tester.pumpWidget(const VoiceAssistantApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Simulation Mode'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Hardware Mode'));
      await tester.tap(find.text('Hardware Mode'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Bluetooth HC-05/06'));
      await tester.tap(find.text('Bluetooth HC-05/06'));
      await tester.pumpAndSettle();

      // Permission error banner renders with Allow button
      expect(find.text('Bluetooth permission required.'), findsOneWidget);
      expect(find.text('Allow'), findsOneWidget);

      // Tap Allow -> retries getPairedDevices and loads HC-06
      await tester.ensureVisible(find.text('Allow'));
      await tester.tap(find.text('Allow'));
      await tester.pumpAndSettle();

      expect(pairedCallCount, 2);
      expect(find.text('Bluetooth permission required.'), findsNothing);
      expect(find.text('HC-06'), findsOneWidget);

      // Tap Connect -> connect PlatformException renders Retry error banner
      await tester.ensureVisible(find.text('Connect').first);
      await tester.tap(find.text('Connect').first);
      await tester.pumpAndSettle();

      expect(find.text('RFCOMM socket timeout.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Not connected'), findsOneWidget);

      // Close sheet cleanly via Icons.close
      await tester.ensureVisible(find.byIcon(Icons.close));
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.text('Hub Settings'), findsNothing);
    });

    testWidgets(
        'Switching Simulation Mode -> Hardware Mode with persisted Bluetooth transport triggers one-shot fetch and closes cleanly',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        'hvassi_bridge_mode': 'simulation',
        'hvassi_transport': 'bluetooth',
      });

      var getPairedCalls = 0;
      var getStatusCalls = 0;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(bluetoothChannel, (call) async {
        switch (call.method) {
          case 'getPairedDevices':
            getPairedCalls++;
            return [
              {
                'name': 'HC-06',
                'address': '00:14:03:05:59:12',
                'isHcModule': true,
              },
            ];
          case 'getConnectionStatus':
            getStatusCalls++;
            return {'connected': false};
        }
        return null;
      });

      await tester.pumpWidget(const VoiceAssistantApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Simulation Mode'));
      await tester.pumpAndSettle();

      expect(getPairedCalls, 0);
      expect(getStatusCalls, 0);

      // Switch to Hardware Mode while Bluetooth transport is already selected
      await tester.ensureVisible(find.text('Hardware Mode'));
      await tester.tap(find.text('Hardware Mode'));
      await tester.pumpAndSettle();

      expect(getPairedCalls, 1);
      expect(getStatusCalls, 1);
      expect(find.text('Paired Bluetooth Devices'), findsOneWidget);
      expect(find.text('HC-06'), findsOneWidget);
      expect(find.text('00:14:03:05:59:12'), findsOneWidget);

      await tester.ensureVisible(find.byIcon(Icons.close));
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.text('Hub Settings'), findsNothing);
    });

    testWidgets(
        'Narrow 320x568 viewport renders Hub Settings Bluetooth scanning, populated, and connected states without RenderFlex overflow',
        (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      final pairedCompleter = Completer<List<dynamic>>();

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(bluetoothChannel, (call) async {
        switch (call.method) {
          case 'getPairedDevices':
            return pairedCompleter.future;
          case 'getConnectionStatus':
            return {'connected': false};
          case 'connect':
            final address = (call.arguments as Map)['address'] as String;
            return {
              'connected': true,
              'name': 'HC-06 Smart Home Controller Module',
              'address': address,
            };
          case 'disconnect':
            return true;
        }
        return null;
      });

      await tester.pumpWidget(const VoiceAssistantApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Simulation Mode'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Hardware Mode'));
      await tester.tap(find.text('Hardware Mode'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Bluetooth HC-05/06'));
      await tester.tap(find.text('Bluetooth HC-05/06'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Scanning/loading state on 320x568 viewport (no pumpAndSettle while spinner animates)
      expect(find.text('Paired Bluetooth Devices'), findsOneWidget);
      expect(find.text('Scanning paired devices...'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Populate device list (including a long device name) and settle
      pairedCompleter.complete([
        {
          'name': 'HC-06 Smart Home Controller Module',
          'address': '00:14:03:05:59:12',
          'isHcModule': true,
        },
        {
          'name': 'HC-05',
          'address': '98:D3:31:F5:12:34',
          'isHcModule': true,
        },
      ]);
      await tester.pumpAndSettle();

      expect(find.text('HC-06 Smart Home Controller Module'), findsOneWidget);
      expect(find.text('00:14:03:05:59:12'), findsOneWidget);
      expect(find.text('HC-05'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Connected state with long device name on 320x568 viewport
      await tester.ensureVisible(find.text('Connect').first);
      await tester.tap(find.text('Connect').first);
      await tester.pumpAndSettle();

      expect(
        find.text('Connected: HC-06 Smart Home Controller Module'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      // Close sheet cleanly via Icons.close
      await tester.ensureVisible(find.byIcon(Icons.close));
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.text('Hub Settings'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Last-Active-State Sync on Reconnect (STATUS / STATE)', () {
    test('HardwareStateSnapshot.tryParse parses valid STATE lines and ignores invalid lines', () {
      final parsed = HardwareStateSnapshot.tryParse(
        'STATE:R1=1,R2=0,R3=1,RGB=CYCLE',
      );
      expect(
        parsed,
        const HardwareStateSnapshot(
          relay1On: true,
          relay2On: false,
          relay3On: true,
          rgbMode: RgbMode.cycle,
        ),
      );

      final lowerCase = HardwareStateSnapshot.tryParse(
        ' state: r1=0, r2=1, r3=0, rgb=blue ',
      );
      expect(
        lowerCase,
        const HardwareStateSnapshot(
          relay1On: false,
          relay2On: true,
          relay3On: false,
          rgbMode: RgbMode.blue,
        ),
      );

      expect(HardwareStateSnapshot.tryParse('ACK: Relay 1 ON'), isNull);
      expect(HardwareStateSnapshot.tryParse('STATE:R1=2,R2=0,R3=0,RGB=OFF'), isNull);
      expect(HardwareStateSnapshot.tryParse('STATE:R1=1,R2=0,R3=1,RGB=PURPLE'), isNull);
      expect(HardwareStateSnapshot.tryParse('STATE:R1=1,R2=0'), isNull);
    });

    test('connectBluetooth sends STATUS\\n and incoming STATE updates HardwareBridge without re-sending commands', () async {
      final sentPayloads = <String>[];

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(bluetoothChannel, (call) async {
        switch (call.method) {
          case 'connect':
            return {
              'connected': true,
              'name': 'HC-06',
              'address': '00:14:03:05:59:12',
            };
          case 'send':
            final payload = (call.arguments as Map)['payload'] as String;
            sentPayloads.add(payload);
            return payload.length;
          case 'disconnect':
            return true;
        }
        return null;
      });

      final bridge = HardwareBridge();
      addTearDown(bridge.dispose);

      final receivedStates = <HardwareStateSnapshot>[];
      final sub = bridge.stateUpdates.listen(receivedStates.add);
      addTearDown(sub.cancel);

      expect(await bridge.connectBluetooth('00:14:03:05:59:12'), isTrue);
      expect(sentPayloads, ['STATUS\n']);

      // Simulate Arduino replying to STATUS with last-active hardware state
      await simulateNativeCallback(
        'onBluetoothRx',
        {'line': 'STATE:R1=1,R2=1,R3=0,RGB=RED'},
      );
      await Future<void>.delayed(Duration.zero);

      expect(bridge.relay1On, isTrue);
      expect(bridge.relay2On, isTrue);
      expect(bridge.relay3On, isFalse);
      expect(bridge.rgbMode, RgbMode.red);
      expect(
        bridge.lastSyncedState,
        const HardwareStateSnapshot(
          relay1On: true,
          relay2On: true,
          relay3On: false,
          rgbMode: RgbMode.red,
        ),
      );
      expect(receivedStates, hasLength(1));
      expect(receivedStates.first, bridge.lastSyncedState);
      // Confirm no commands were sent back to Arduino during state sync
      expect(sentPayloads, ['STATUS\n']);

      await Future<void>.delayed(const Duration(milliseconds: 110));
    });

    testWidgets('VoiceAssistantApp syncs UI toggles from incoming STATE: without re-sending commands', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final sentPayloads = <String>[];

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(bluetoothChannel, (call) async {
        switch (call.method) {
          case 'getPairedDevices':
            return [
              {
                'name': 'HC-06',
                'address': '00:14:03:05:59:12',
                'isHcModule': true,
              },
            ];
          case 'getConnectionStatus':
            return {'connected': false};
          case 'connect':
            return {
              'connected': true,
              'name': 'HC-06',
              'address': '00:14:03:05:59:12',
            };
          case 'send':
            final payload = (call.arguments as Map)['payload'] as String;
            sentPayloads.add(payload);
            return payload.length;
          case 'disconnect':
            return true;
        }
        return null;
      });

      await tester.pumpWidget(const VoiceAssistantApp());
      await tester.pumpAndSettle();

      // Open Hub Settings -> Hardware Mode -> Bluetooth -> Connect HC-06
      await tester.tap(find.text('Simulation Mode'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Hardware Mode'));
      await tester.tap(find.text('Hardware Mode'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Bluetooth HC-05/06'));
      await tester.tap(find.text('Bluetooth HC-05/06'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Connect').first);
      await tester.tap(find.text('Connect').first);
      await tester.pumpAndSettle();

      expect(sentPayloads, ['STATUS\n']);

      // Close Hub Settings sheet to view the main appliance toggles
      await tester.ensureVisible(find.byIcon(Icons.close));
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      // Simulate Arduino STATE reply turning on Relay 1, Relay 3, and RGB Green
      await simulateNativeCallback(
        'onBluetoothRx',
        {'line': 'STATE:R1=1,R2=0,R3=1,RGB=GREEN'},
      );
      await tester.pumpAndSettle();

      // Verify UI toggles updated to match synced state (ON for R1, R3, RGB green; OFF for R2)
      expect(find.text('ON'), findsNWidgets(3));
      expect(find.text('OFF'), findsOneWidget);
      final onTexts = tester.widgetList<Text>(find.text('ON')).toList();
      expect(
        onTexts.any((t) => t.style?.color == const Color(0xFF10B981)),
        isTrue,
      );
      // Confirm no commands were re-sent back to Arduino during UI sync
      expect(sentPayloads, ['STATUS\n']);

      // Verify subsequent STATE update flips toggles cleanly without sending any command
      await simulateNativeCallback(
        'onBluetoothRx',
        {'line': 'STATE:R1=0,R2=1,R3=0,RGB=OFF'},
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      expect(find.text('ON'), findsOneWidget);
      expect(find.text('OFF'), findsNWidgets(3));
      expect(sentPayloads, ['STATUS\n']);
    });
  });
}
