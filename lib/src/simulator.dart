/// 模拟从站：内存里维护线圈和寄存器，处理 01/02/03/04/05/06/0F/10。
/// 供测试、演示和上位机联调使用，不模拟时序和电气特性。
class ModbusSlaveSimulator {
  ModbusSlaveSimulator({int size = 10000})
      : coils = List.filled(size, false),
        discreteInputs = List.filled(size, false),
        holdingRegisters = List.filled(size, 0),
        inputRegisters = List.filled(size, 0);

  final List<bool> coils;
  final List<bool> discreteInputs;
  final List<int> holdingRegisters;
  final List<int> inputRegisters;

  /// 处理一帧请求 PDU，返回响应 PDU。非法请求返回异常帧。
  List<int> handle(List<int> pdu) {
    if (pdu.length < 5) return _exception(pdu.isEmpty ? 0 : pdu[0], 3);
    final fc = pdu[0];
    final address = (pdu[1] << 8) | pdu[2];
    try {
      return switch (fc) {
        1 => _readBits(fc, coils, address, _qty(pdu)),
        2 => _readBits(fc, discreteInputs, address, _qty(pdu)),
        3 => _readRegs(fc, holdingRegisters, address, _qty(pdu)),
        4 => _readRegs(fc, inputRegisters, address, _qty(pdu)),
        5 => _writeCoil(address, pdu),
        6 => _writeReg(address, pdu),
        15 => _writeCoils(address, pdu),
        16 => _writeRegs(address, pdu),
        _ => _exception(fc, 1),
      };
    } on RangeError {
      return _exception(fc, 2);
    }
  }

  int _qty(List<int> pdu) => (pdu[3] << 8) | pdu[4];

  List<int> _exception(int fc, int code) => [fc | 0x80, code];

  void _check(int address, int quantity, int size) {
    if (quantity < 1 || address + quantity > size) throw RangeError('out of range');
  }

  List<int> _readBits(int fc, List<bool> table, int address, int qty) {
    _check(address, qty, table.length);
    final bytes = List<int>.filled((qty + 7) ~/ 8, 0);
    for (var i = 0; i < qty; i++) {
      if (table[address + i]) bytes[i ~/ 8] |= 1 << (i % 8);
    }
    return [fc, bytes.length, ...bytes];
  }

  List<int> _readRegs(int fc, List<int> table, int address, int qty) {
    _check(address, qty, table.length);
    return [
      fc, qty * 2,
      for (var i = 0; i < qty; i++) ...[
        (table[address + i] >> 8) & 0xFF, table[address + i] & 0xFF
      ],
    ];
  }

  List<int> _writeCoil(int address, List<int> pdu) {
    _check(address, 1, coils.length);
    coils[address] = pdu[3] == 0xFF;
    return pdu.sublist(0, 5);
  }

  List<int> _writeReg(int address, List<int> pdu) {
    _check(address, 1, holdingRegisters.length);
    holdingRegisters[address] = (pdu[3] << 8) | pdu[4];
    return pdu.sublist(0, 5);
  }

  List<int> _writeCoils(int address, List<int> pdu) {
    final qty = _qty(pdu);
    _check(address, qty, coils.length);
    for (var i = 0; i < qty; i++) {
      coils[address + i] = (pdu[6 + i ~/ 8] >> (i % 8)) & 1 == 1;
    }
    return pdu.sublist(0, 5);
  }

  List<int> _writeRegs(int address, List<int> pdu) {
    final qty = _qty(pdu);
    _check(address, qty, holdingRegisters.length);
    for (var i = 0; i < qty; i++) {
      holdingRegisters[address + i] = (pdu[6 + i * 2] << 8) | pdu[7 + i * 2];
    }
    return pdu.sublist(0, 5);
  }
}
