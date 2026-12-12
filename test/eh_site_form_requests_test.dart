import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhentai/src/network/eh_request.dart';

/// Answers every request with an empty page and keeps what was sent.
class _Recorder implements HttpClientAdapter {
  final List<RequestOptions> requests = <RequestOptions>[];
  final List<String> bodies = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final List<int> bytes = <int>[];
    if (requestStream != null) {
      await for (final Uint8List chunk in requestStream) {
        bytes.addAll(chunk);
      }
    }
    requests.add(options);
    bodies.add(utf8.decode(bytes));
    return ResponseBody.fromString(
      '<html></html>',
      200,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>['text/html; charset=UTF-8'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late EHRequest requests;
  late _Recorder recorder;

  setUp(() {
    recorder = _Recorder();
    requests = EHRequest()..useDioForTest(Dio()..httpClientAdapter = recorder);
  });

  String sentType() => '${recorder.requests.single.headers[Headers.contentTypeHeader]}';

  // The site answers 403 to these forms when they arrive as multipart, and
  // does not read JSON: they have to go out the way its own pages send them.
  group('forms the site only takes URL-encoded', () {
    const String archivePage = 'https://e-hentai.org/archiver.php?gid=1&token=0123456789';

    test('unlocking an original archive', () async {
      await requests.requestUnlockArchive<dynamic>(url: archivePage, isOriginal: true);
      expect(sentType(), startsWith('application/x-www-form-urlencoded'));
      expect(Uri.splitQueryString(recorder.bodies.single), <String, String>{
        'dltype': 'org',
        'dlcheck': 'Download Original Archive',
      });
    });

    test('unlocking a resample archive', () async {
      await requests.requestUnlockArchive<dynamic>(url: archivePage, isOriginal: false);
      expect(sentType(), startsWith('application/x-www-form-urlencoded'));
      expect(Uri.splitQueryString(recorder.bodies.single), <String, String>{
        'dltype': 'res',
        'dlcheck': 'Download Resample Archive',
      });
    });

    test('cancelling an unlocked archive', () async {
      await requests.requestCancelArchive<dynamic>(url: archivePage);
      expect(sentType(), startsWith('application/x-www-form-urlencoded'));
      expect(Uri.splitQueryString(recorder.bodies.single), <String, String>{'invalidate_sessions': '1'});
    });

    test('sending a gallery to a H@H client', () async {
      await requests.requestHHDownload<dynamic>(url: archivePage, resolution: '1280');
      expect(sentType(), startsWith('application/x-www-form-urlencoded'));
      expect(Uri.splitQueryString(recorder.bodies.single), <String, String>{'hathdl_xres': '1280'});
    });

    test('resetting the image quota sends the button of the home page', () async {
      await requests.requestResetImageLimit<dynamic>();
      expect(sentType(), startsWith('application/x-www-form-urlencoded'));
      expect(Uri.splitQueryString(recorder.bodies.single), <String, String>{'reset_imagelimit': 'Reset Quota'});
    });
  });
}
