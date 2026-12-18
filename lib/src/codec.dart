import 'crc.dart';

/// Modbus 异常响应（功能码最高位置 1）。
class ModbusException implements Exception {
  ModbusException(this.functionCode, this.exceptionCode);
  final int functionCode;
  final int exceptionCode;

  String get message => switch (exceptionCode) {
        1 => 'illegal function',
        2 => 'illegal data address',
        3 => 'illegal data value',
        4 => 'slave device failure',
        5 => 'acknowledge',
        6 => 'slave device busy',
        8 => 'memory parity error',
        10 => 'gateway path unavailable',
        11 => 'gateway target failed to respond',
        _ => 'unknown exception',
      };

  @override
  String toString() =>
      'ModbusException(fc=0x${functionCode.toRadixString(16)}, code=$exceptionCode: $message)';
}

/// 一帧 PDU：功能码 + 数据区。不含从站地址、CRC 和 MBAP 头。
class Pdu {
  Pdu(this.functionCode, this.data);
  final int functionCode;
  final List<int> data;
}

/// 请求构造。返回 PDU 字节（功能码在首字节）。
class ModbusRequest {
  /// 01/02/03/04 读线圈、离散输入、保持寄存器、输入寄存器。
  static List<int> read(int functionCode, int address, int quantity) {
    assert([1, 2, 3, 4].contains(functionCode));
    return [functionCode, address >> 8, address & 0xFF, quantity >> 8, quantity & 0xFF];
  }

  /// 05 写单个线圈。
  static List<int> writeCoil(int address, bool value) =>
      [0x05, address >> 8, address & 0xFF, value ? 0xFF : 0x00, 0x00];

  /// 06 写单个寄存器。
  static List<int> writeRegister(int address, int value) =>
      [0x06, address >> 8, address & 0xFF, (value >> 8) & 0xFF, value & 0xFF];

  /// 0F 写多个线圈。
  static List<int> writeCoils(int address, List<bool> values) {
    final bytes = List<int>.filled((values.length + 7) ~/ 8, 0);
    for (var i = 0; i < values.length; i++) {
      if (values[i]) bytes[i ~/ 8] |= 1 << (i % 8);
    }
    return [0x0F, address >> 8, address & 0xFF, values.length >> 8,
      values.length & 0xFF, bytes.length, ...bytes];
  }

  /// 10 写多个寄存器。
  static List<int> writeRegisters(int address, List<int> values) => [
        0x10, address >> 8, address & 0xFF, values.length >> 8, values.length & 0xFF,
        values.length * 2,
        for (final v in values) ...[(v >> 8) & 0xFF, v & 0xFF],
      ];
}

/// 响应解析。输入 PDU 字节，异常响应抛 [ModbusException]。
class ModbusResponse {
  static Pdu parse(List<int> pdu) {
    if (pdu.isEmpty) throw const FormatException('empty PDU');
    if (pdu[0] & 0x80 != 0) {
      if (pdu.length < 2) throw const FormatException('truncated exception frame');
      throw ModbusException(pdu[0] & 0x7F, pdu[1]);
    }
    return Pdu(pdu[0], pdu.sublist(1));
  }

  /// 解析 03/04 读寄存器响应，返回寄存器值列表。
  static List<int> registers(List<int> pdu) {
    final p = parse(pdu);
    if (p.data.isEmpty || p.data[0] != p.data.length - 1 || p.data[0].isOdd) {
      throw const FormatException('bad register response');
    }
    return [
      for (var i = 1; i < p.data.length; i += 2) (p.data[i] << 8) | p.data[i + 1]
    ];
  }

  /// 解析 01/02 读位响应，[quantity] 为请求的位个数。
  static List<bool> bits(List<int> pdu, int quantity) {
    final p = parse(pdu);
    if (p.data.isEmpty || p.data[0] != p.data.length - 1) {
      throw const FormatException('bad bit response');
    }
    return [
      for (var i = 0; i < quantity; i++)
        (p.data[1 + i ~/ 8] >> (i % 8)) & 1 == 1
    ];
  }
}

/// RTU 帧：从站地址 + PDU + CRC。
List<int> rtuFrame(int unitId, List<int> pdu) => appendCrc([unitId, ...pdu]);

/// 从 RTU 帧提取 PDU 并校验 CRC 与从站地址。
List<int> rtuPdu(List<int> frame, {int? expectUnit}) {
  if (!checkCrc(frame)) throw const FormatException('CRC mismatch');
  if (expectUnit != null && frame[0] != expectUnit) {
    throw FormatException('unit id mismatch: ${frame[0]} != $expectUnit');
  }
  return frame.sublist(1, frame.length - 2);
}

/// TCP 帧：MBAP 头（事务号/协议号/长度/单元号）+ PDU。
List<int> tcpFrame(int transactionId, int unitId, List<int> pdu) => [
      transactionId >> 8, transactionId & 0xFF, 0, 0,
      (pdu.length + 1) >> 8, (pdu.length + 1) & 0xFF, unitId, ...pdu,
    ];

/// 从 TCP 帧提取 PDU，返回 (事务号, PDU)。
(int, List<int>) tcpPdu(List<int> frame) {
  if (frame.length < 8) throw const FormatException('truncated MBAP frame');
  final length = (frame[4] << 8) | frame[5];
  if (frame.length < 6 + length) throw const FormatException('truncated TCP frame');
  return ((frame[0] << 8) | frame[1], frame.sublist(7, 6 + length));
}
