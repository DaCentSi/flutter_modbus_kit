import 'dart:typed_data';

/// 寄存器数据类型。占 2 个寄存器的类型需要指定字节序。
enum RegisterType { int16, uint16, int32, uint32, float32 }

extension RegisterTypeX on RegisterType {
  /// 占用的寄存器个数。
  int get registers => switch (this) {
        RegisterType.int16 || RegisterType.uint16 => 1,
        _ => 2,
      };
}

/// 32 位值的字节排列顺序。不同厂商设备默认不一样，调试时最常踩的坑。
enum ByteOrder { abcd, cdab, badc, dcba }

/// 把寄存器值解码成数值。[words] 长度须与 [type] 占用寄存器数一致。
num decodeValue(List<int> words, RegisterType type,
    [ByteOrder order = ByteOrder.abcd]) {
  if (words.length != type.registers) {
    throw ArgumentError('expected ${type.registers} registers, got ${words.length}');
  }
  if (type == RegisterType.int16) {
    return words[0] >= 0x8000 ? words[0] - 0x10000 : words[0];
  }
  if (type == RegisterType.uint16) return words[0] & 0xFFFF;
  final bytes = _orderedBytes(words, order);
  final bd = ByteData.sublistView(Uint8List.fromList(bytes));
  return switch (type) {
    RegisterType.int32 => bd.getInt32(0),
    RegisterType.uint32 => bd.getUint32(0),
    RegisterType.float32 => bd.getFloat32(0),
    _ => throw StateError('unreachable'),
  };
}

/// 把数值编码成寄存器值，与 [decodeValue] 互逆。
List<int> encodeValue(num value, RegisterType type,
    [ByteOrder order = ByteOrder.abcd]) {
  if (type == RegisterType.int16 || type == RegisterType.uint16) {
    return [value.toInt() & 0xFFFF];
  }
  final bd = ByteData(4);
  switch (type) {
    case RegisterType.int32:
      bd.setInt32(0, value.toInt());
    case RegisterType.uint32:
      bd.setUint32(0, value.toInt());
    case RegisterType.float32:
      bd.setFloat32(0, value.toDouble());
    default:
      throw StateError('unreachable');
  }
  final b = bd.buffer.asUint8List();
  // 编码是解码的逆置换
  final bytes = switch (order) {
    ByteOrder.abcd => b,
    ByteOrder.cdab => [b[2], b[3], b[0], b[1]],
    ByteOrder.badc => [b[1], b[0], b[3], b[2]],
    ByteOrder.dcba => [b[3], b[2], b[1], b[0]],
  };
  return [(bytes[0] << 8) | bytes[1], (bytes[2] << 8) | bytes[3]];
}

List<int> _orderedBytes(List<int> words, ByteOrder order) {
  final a = (words[0] >> 8) & 0xFF, b = words[0] & 0xFF;
  final c = (words[1] >> 8) & 0xFF, d = words[1] & 0xFF;
  return switch (order) {
    ByteOrder.abcd => [a, b, c, d],
    ByteOrder.cdab => [c, d, a, b],
    ByteOrder.badc => [b, a, d, c],
    ByteOrder.dcba => [d, c, b, a],
  };
}
