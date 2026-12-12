import 'package:flutter_test/flutter_test.dart';
import 'package:jhentai/src/service/log.dart';
import 'package:jhentai/src/utils/proxy_util.dart';
// ignore: depend_on_referenced_packages
import 'package:system_network_proxy_platform_interface/system_network_proxy_platform_interface.dart';

class _SystemProxy extends SystemNetworkProxyPlatform {
  _SystemProxy({required this.enabled, required this.server});

  final bool enabled;
  final String server;

  @override
  Future<bool> getProxyEnable() async => enabled;

  @override
  Future<String> getProxyServer() async => server;
}

class _SilentLogService extends LogService {
  @override
  void trace(Object msg, [bool withStack = false]) {}
  @override
  void debug(Object msg, [bool withStack = false]) {}
  @override
  void info(Object msg, [bool withStack = false]) {}
  @override
  void warning(Object msg, [Object? error, bool withStack = false]) {}
  @override
  void error(Object msg, [Object? error, StackTrace? stackTrace]) {}
}

void main() {
  setUp(() => log = _SilentLogService());

  // Desktop only: the tests run on a desktop host.
  test('a system proxy that is switched on is used', () async {
    SystemNetworkProxyPlatform.instance = _SystemProxy(enabled: true, server: '127.0.0.1:7890');
    expect(await getSystemProxyAddress(), '127.0.0.1:7890');
  });

  test('the address left behind by a switched-off system proxy is not used', () async {
    SystemNetworkProxyPlatform.instance = _SystemProxy(enabled: false, server: '127.0.0.1:7890');
    expect(await getSystemProxyAddress(), '');
  });
}
