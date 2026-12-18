import 'package:flutter_modbus_kit/flutter_modbus_kit.dart';
import 'package:test/test.dart';

void main() {
  group('CRC16', () {
    test('已知向量', () {
      // 经典示例帧 01 03 00 00 00 0A，CRC 应为 C5 CD（低字节在前）
      expect(appendCrc([1, 3, 0, 0, 0, 10]), [1, 3, 0, 0, 0, 10, 0xC5, 0xCD]);
      expect(checkCrc([1, 3, 0, 0, 0, 10, 0xC5, 0xCD]), isTrue);
      expect(checkCrc([1, 3, 0, 0, 0, 10, 0x00, 0x00]), isFalse);
    });
  });

  group('编解码', () {
    test('RTU 往返', () {
      final pdu = ModbusRequest.read(3, 0x006B, 3);
      expect(rtuPdu(rtuFrame(0x11, pdu), expectUnit: 0x11), pdu);
    });

    test('TCP 往返', () {
      final pdu = ModbusRequest.writeRegisters(1, [0x000A, 0x0102]);
      final (tid, back) = tcpPdu(tcpFrame(7, 1, pdu));
      expect(tid, 7);
      expect(back, pdu);
    });

    test('寄存器响应解析', () {
      expect(ModbusResponse.registers([3, 4, 0x02, 0x2B, 0x00, 0x00]),
          [0x022B, 0]);
    });

    test('异常帧抛 ModbusException', () {
      expect(() => ModbusResponse.parse([0x83, 2]),
          throwsA(isA<ModbusException>()
              .having((e) => e.exceptionCode, 'code', 2)));
    });
  });

  group('数据类型', () {
    test('int16 负数', () {
      expect(decodeValue([0xFF9C], RegisterType.int16), -100);
      expect(encodeValue(-100, RegisterType.int16), [0xFF9C]);
    });

    test('float32 四种字节序往返', () {
      for (final order in ByteOrder.values) {
        final words = encodeValue(25.5, RegisterType.float32, order);
        expect(decodeValue(words, RegisterType.float32, order), closeTo(25.5, 1e-6));
      }
      // 25.5 的 IEEE754 为 0x41CC0000
      expect(encodeValue(25.5, RegisterType.float32), [0x41CC, 0x0000]);
      expect(encodeValue(25.5, RegisterType.float32, ByteOrder.cdab),
          [0x0000, 0x41CC]);
    });

    test('int32 往返', () {
      final words = encodeValue(-123456, RegisterType.int32, ByteOrder.cdab);
      expect(decodeValue(words, RegisterType.int32, ByteOrder.cdab), -123456);
    });
  });

  group('模拟从站闭环', () {
    late ModbusClient client;
    late LoopbackTransport transport;

    setUp(() {
      transport = LoopbackTransport();
      client = ModbusClient(transport);
    });

    test('写读寄存器', () async {
      await client.writeRegisters(100, [111, 222]);
      expect(await client.readRegisters(100, 2), [111, 222]);
      await client.writeRegister(100, 999);
      expect(await client.readRegisters(100, 1), [999]);
    });

    test('写读线圈', () async {
      await client.writeCoils(0, [true, false, true, true]);
      expect(await client.readBits(0, 4), [true, false, true, true]);
      await client.writeCoil(1, true);
      expect(await client.readBits(0, 4), [true, true, true, true]);
    });

    test('越界地址返回异常', () async {
      expect(() => client.readRegisters(9999, 2),
          throwsA(isA<ModbusException>()));
    });

    test('寄存器表批量读写', () async {
      const temp = RegisterDef('temperature', 0, RegisterType.int16,
          scale: 0.1, unit: '°C');
      const pressure = RegisterDef('pressure', 2, RegisterType.float32,
          byteOrder: ByteOrder.cdab, unit: 'kPa');
      await client.writeDef(temp, 25.3);
      await client.writeDef(pressure, 101.3);
      final values = await client.readMap([temp, pressure]);
      expect(values['temperature'], closeTo(25.3, 1e-9));
      expect(values['pressure'], closeTo(101.3, 1e-4));
    });
  });

  group('读取规划', () {
    test('相邻合并、远距离拆分', () {
      final defs = [
        const RegisterDef('a', 0, RegisterType.uint16),
        const RegisterDef('b', 2, RegisterType.uint16),
        const RegisterDef('c', 100, RegisterType.uint16),
      ];
      final plans = planReads(defs);
      expect(plans.length, 2);
      expect(plans.first.quantity, 3);
    });
  });
}
