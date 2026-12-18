import 'package:flutter_modbus_kit/flutter_modbus_kit.dart';

/// 演示：连内置模拟从站，按寄存器表读写。
/// 真设备把 LoopbackTransport 换成 TcpTransport.connect('192.168.1.10')。
///
/// BLE 设备自行实现 ModbusTransport 即可，骨架如下（以 flutter_blue_plus 为例）：
/// ```dart
/// class BleTransport implements ModbusTransport {
///   BleTransport(this.writeChar, this.notifyStream);
///   final BluetoothCharacteristic writeChar;
///   final Stream<List<int>> notifyStream;
///   @override
///   Future<List<int>> transact(List<int> pdu) async {
///     final response = notifyStream.first; // 实际需按帧长拼包
///     await writeChar.write(rtuFrame(1, pdu)); // 多数 BLE 透传模块走 RTU 帧
///     return rtuPdu(await response);
///   }
///   @override
///   Future<void> close() async {}
/// }
/// ```
Future<void> main() async {
  final client = ModbusClient(LoopbackTransport());

  const defs = [
    RegisterDef('temperature', 0, RegisterType.int16, scale: 0.1, unit: '°C'),
    RegisterDef('humidity', 1, RegisterType.uint16, scale: 0.1, unit: '%RH'),
    RegisterDef('pressure', 2, RegisterType.float32,
        byteOrder: ByteOrder.cdab, unit: 'kPa'),
    RegisterDef('run_hours', 4, RegisterType.uint32, unit: 'h'),
  ];

  // 模拟设备已有的现场值
  await client.writeDef(defs[0], 25.3);
  await client.writeDef(defs[1], 61.0);
  await client.writeDef(defs[2], 101.3);
  await client.writeDef(defs[3], 12345);

  final values = await client.readMap(defs);
  for (final d in defs) {
    print('${d.name}: ${values[d.name]} ${d.unit}');
  }
}
