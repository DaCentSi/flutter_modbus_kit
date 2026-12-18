import 'dart:async';
import 'dart:io';

import 'codec.dart';
import 'transport.dart';

/// Modbus TCP 传输。同一连接上请求串行执行，避免响应串话。
class TcpTransport implements ModbusTransport {
  TcpTransport._(this._socket, this.unitId, this.timeout) {
    _sub = _socket.listen(_onData, onError: _fail, onDone: () => _fail('closed'));
  }

  final Socket _socket;
  final int unitId;
  final Duration timeout;
  late final StreamSubscription<List<int>> _sub;

  final _buffer = <int>[];
  Completer<List<int>>? _pending;
  int _transactionId = 0;
  Future<void> _queue = Future.value();

  static Future<TcpTransport> connect(String host,
      {int port = 502,
      int unitId = 1,
      Duration timeout = const Duration(seconds: 3)}) async {
    final socket = await Socket.connect(host, port, timeout: timeout);
    return TcpTransport._(socket, unitId, timeout);
  }

  void _onData(List<int> data) {
    _buffer.addAll(data);
    if (_buffer.length < 7) return;
    final length = (_buffer[4] << 8) | _buffer[5];
    if (_buffer.length < 6 + length) return;
    final frame = _buffer.sublist(0, 6 + length);
    _buffer.removeRange(0, 6 + length);
    final pending = _pending;
    _pending = null;
    pending?.complete(tcpPdu(frame).$2);
  }

  void _fail(Object error) {
    final pending = _pending;
    _pending = null;
    pending?.completeError(error);
  }

  @override
  Future<List<int>> transact(List<int> pdu) {
    final result = _queue.then((_) async {
      _transactionId = (_transactionId + 1) & 0xFFFF;
      _pending = Completer<List<int>>();
      _socket.add(tcpFrame(_transactionId, unitId, pdu));
      return _pending!.future.timeout(timeout, onTimeout: () {
        _pending = null;
        throw TimeoutException('modbus tcp timeout', timeout);
      });
    });
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  @override
  Future<void> close() async {
    await _sub.cancel();
    await _socket.close();
  }
}
