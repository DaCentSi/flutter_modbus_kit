/// Modbus RTU 的 CRC-16（多项式 0xA001，初值 0xFFFF）。
int crc16(List<int> data, [int length = -1]) {
  var crc = 0xFFFF;
  final n = length < 0 ? data.length : length;
  for (var i = 0; i < n; i++) {
    crc ^= data[i] & 0xFF;
    for (var bit = 0; bit < 8; bit++) {
      crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xA001 : crc >> 1;
    }
  }
  return crc & 0xFFFF;
}

/// 校验 RTU 帧尾部 2 字节 CRC（低字节在前）。
bool checkCrc(List<int> frame) {
  if (frame.length < 4) return false;
  final expected = frame[frame.length - 2] | (frame[frame.length - 1] << 8);
  return crc16(frame, frame.length - 2) == expected;
}

/// 给帧体追加 CRC，返回完整 RTU 帧。
List<int> appendCrc(List<int> body) {
  final crc = crc16(body);
  return [...body, crc & 0xFF, (crc >> 8) & 0xFF];
}
