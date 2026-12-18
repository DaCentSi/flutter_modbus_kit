import 'codec.dart';
import 'register_map.dart';
import 'simulator.dart';

/// 传输层抽象：一问一答，输入输出都是 PDU。
/// TCP、串口、BLE 的差异只在帧封装（MBAP 头 / CRC / 分包），
/// 实现时把 PDU 包成对应帧发出去，再把响应帧剥回 PDU 即可。
abstract class ModbusTransport {
  Future<List<int>> transact(List<int> pdu);
  Future<void> close();
}

/// 主站客户端。基于任意 [ModbusTransport]。
class ModbusClient {
  ModbusClient(this.transport);
  final ModbusTransport transport;

  Future<List<int>> readRegisters(int address, int quantity,
          {int functionCode = 3}) async =>
      ModbusResponse.registers(
          await transport.transact(ModbusRequest.read(functionCode, address, quantity)));

  Future<List<bool>> readBits(int address, int quantity,
          {int functionCode = 1}) async =>
      ModbusResponse.bits(
          await transport.transact(ModbusRequest.read(functionCode, address, quantity)),
          quantity);

  Future<void> writeRegister(int address, int value) async =>
      ModbusResponse.parse(
          await transport.transact(ModbusRequest.writeRegister(address, value)));

  Future<void> writeRegisters(int address, List<int> values) async =>
      ModbusResponse.parse(
          await transport.transact(ModbusRequest.writeRegisters(address, values)));

  Future<void> writeCoil(int address, bool value) async => ModbusResponse.parse(
      await transport.transact(ModbusRequest.writeCoil(address, value)));

  Future<void> writeCoils(int address, List<bool> values) async =>
      ModbusResponse.parse(
          await transport.transact(ModbusRequest.writeCoils(address, values)));

  /// 按寄存器表批量读取，返回 name -> 工程值。
  Future<Map<String, double>> readMap(List<RegisterDef> defs) async {
    final result = <String, double>{};
    for (final plan in planReads(defs)) {
      final words = await readRegisters(plan.start, plan.quantity,
          functionCode: plan.functionCode);
      result.addAll(plan.decode(words));
    }
    return result;
  }

  /// 按寄存器定义写入工程值。
  Future<void> writeDef(RegisterDef def, double value) =>
      writeRegisters(def.address, def.encode(value));
}

/// 内存回环传输：直连内置模拟从站，测试和演示不用真设备。
class LoopbackTransport implements ModbusTransport {
  LoopbackTransport([ModbusSlaveSimulator? simulator])
      : simulator = simulator ?? ModbusSlaveSimulator();
  final ModbusSlaveSimulator simulator;

  @override
  Future<List<int>> transact(List<int> pdu) async => simulator.handle(pdu);

  @override
  Future<void> close() async {}
}
