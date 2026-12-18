# flutter_modbus_kit

传输无关的 Modbus 工具包，纯 Dart 实现，Flutter 和命令行都能用。

做设备调试 App 时反复遇到同一个问题：pub.dev 上的 Modbus 包要么只支持 TCP，要么把编解码和蓝牙/串口绑死，换个传输就得重写。这个包把事情拆开：编解码、数据类型、寄存器表是核心，传输只是一个接口，TCP 给了现成实现，BLE 和串口自己接十几行。

## 安装

```yaml
dependencies:
  flutter_modbus_kit:
    git: https://github.com/DaCentSi/flutter_modbus_kit
```

## 快速开始

```dart
import 'package:flutter_modbus_kit/flutter_modbus_kit.dart';

final client = ModbusClient(
  await TcpTransport.connect('192.168.1.10', unitId: 1),
);

const defs = [
  RegisterDef('temperature', 0, RegisterType.int16, scale: 0.1, unit: '°C'),
  RegisterDef('pressure', 2, RegisterType.float32,
      byteOrder: ByteOrder.cdab, unit: 'kPa'),
];

final values = await client.readMap(defs);
print(values['temperature']); // 25.3

await client.writeDef(defs[0], 26.0);
```

没有真设备时用内置模拟从站，接口完全一样：

```dart
final client = ModbusClient(LoopbackTransport());
```

完整演示见 `example/main.dart`，`dart run example/main.dart` 直接跑。

## 功能

- RTU / TCP 帧编解码，CRC-16 校验
- 功能码 01、02、03、04、05、06、0F、10
- 异常响应解析为 `ModbusException`，带异常码说明
- 寄存器类型 int16、uint16、int32、uint32、float32，字节序 ABCD / CDAB / BADC / DCBA
- 寄存器表：名称、地址、类型、字节序、缩放、偏移、单位
- 批量读取规划：相邻地址自动合并成一次请求，单段不超 125 个寄存器
- TCP 传输（dart:io），请求串行化、超时处理、粘包拆包
- 模拟从站：内存线圈/寄存器，联调和写测试不用接设备

## 寄存器表

地址是协议地址（0 起），不是手册里的 40001 编号。工程值 = 原始值 × scale + offset。

```dart
const defs = [
  // 40001 温度，原始值 253 表示 25.3°C
  RegisterDef('temperature', 0, RegisterType.int16, scale: 0.1, unit: '°C'),
  // 输入寄存器区的流量，功能码 04
  RegisterDef('flow', 10, RegisterType.float32, functionCode: 4, unit: 'm3/h'),
];
```

## 自定义传输（BLE / 串口）

实现 `ModbusTransport` 一个方法即可，输入输出都是 PDU，帧封装自己处理。多数 BLE 透传模块走 RTU 帧：

```dart
class BleTransport implements ModbusTransport {
  // writeChar / notifyStream 来自你用的蓝牙库
  @override
  Future<List<int>> transact(List<int> pdu) async {
    final response = notifyStream.first; // 实际使用需按帧长拼包
    await writeChar.write(rtuFrame(1, pdu));
    return rtuPdu(await response);
  }

  @override
  Future<void> close() async {}
}
```

本包不引入蓝牙和串口依赖，避免和你的选型冲突。

## 限制

- 只做主站（client），模拟从站仅供测试和联调，不模拟时序
- TCP 传输基于 dart:io，Web 平台不可用；核心编解码与平台无关
- 不处理 RTU 的帧间隔时序，串口实现时自行按波特率控制

## License

MIT
