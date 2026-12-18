import 'types.dart';

/// 寄存器表中的一项。地址为协议地址（0 起），不是 40001 那种文档编号。
class RegisterDef {
  const RegisterDef(this.name, this.address, this.type,
      {this.byteOrder = ByteOrder.abcd,
      this.scale = 1,
      this.offset = 0,
      this.unit,
      this.functionCode = 3});

  final String name;
  final int address;
  final RegisterType type;
  final ByteOrder byteOrder;

  /// 工程值 = 原始值 * scale + offset。例如温度原始值 253、scale 0.1 => 25.3℃。
  final double scale;
  final double offset;
  final String? unit;

  /// 3 保持寄存器 / 4 输入寄存器。
  final int functionCode;

  int get end => address + type.registers;

  double decode(List<int> words) =>
      decodeValue(words, type, byteOrder) * scale + offset;

  List<int> encode(double engineering) =>
      encodeValue((engineering - offset) / scale, type, byteOrder);
}

/// 一次批量读取的规划结果：连续地址段一次读完，再按定义切分。
class ReadPlan {
  ReadPlan(this.functionCode, this.start, this.quantity, this.defs);
  final int functionCode;
  final int start;
  final int quantity;
  final List<RegisterDef> defs;

  /// 把读回的寄存器段解码成 name -> 工程值。
  Map<String, double> decode(List<int> words) => {
        for (final d in defs)
          d.name: d.decode(words.sublist(d.address - start, d.end - start))
      };
}

/// 把寄存器定义按功能码分组、按地址排序，合并相邻段（间隔 <= [maxGap]
/// 时合并，少发几次请求），单段不超过 Modbus 上限 125 个寄存器。
List<ReadPlan> planReads(List<RegisterDef> defs, {int maxGap = 4}) {
  final plans = <ReadPlan>[];
  for (final fc in {for (final d in defs) d.functionCode}) {
    final sorted = defs.where((d) => d.functionCode == fc).toList()
      ..sort((a, b) => a.address.compareTo(b.address));
    var group = [sorted.first];
    void flush() {
      plans.add(ReadPlan(fc, group.first.address,
          group.map((d) => d.end).reduce((a, b) => a > b ? a : b) - group.first.address,
          List.of(group)));
    }

    for (final d in sorted.skip(1)) {
      final groupEnd = group.map((e) => e.end).reduce((a, b) => a > b ? a : b);
      if (d.address - groupEnd <= maxGap && d.end - group.first.address <= 125) {
        group.add(d);
      } else {
        flush();
        group = [d];
      }
    }
    flush();
  }
  return plans;
}
