import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hamstapp/models/remote_source.dart';
import 'package:hamstapp/services/remote_client.dart';

void main() {
  test('authenticated PROPFIND stays on the configured origin', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final other = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    addTearDown(() => other.close(force: true));
    final otherUrl = 'http://127.0.0.1:${other.port}/';
    var otherRequests = 0;
    var useForeignRedirect = false;
    final paths = <String>[];
    other.listen((request) async {
      otherRequests++;
      await request.response.close();
    });
    server.listen((request) async {
      paths.add(request.uri.path);
      final response = request.response;
      if (request.uri.path == '/apks/') {
        response.statusCode = HttpStatus.movedPermanently;
        response.headers.set(
          HttpHeaders.locationHeader,
          useForeignRedirect ? otherUrl : '/files/',
        );
      } else {
        response.statusCode = 207;
        response.write('''
<multistatus xmlns="DAV:">
  <response><href>$otherUrl</href></response>
  <response><href>Example%20%231.apk</href></response>
</multistatus>
''');
      }
      expect(request.headers.value(HttpHeaders.authorizationHeader), 'Basic dTpw');
      await response.close();
    });
    final source = RemoteSource(
      protocol: 'webdav',
      host: '127.0.0.1',
      port: server.port,
      path: '/apks',
      anonymous: false,
      username: 'u',
      password: 'p',
    );

    final files = await RemoteClient.list(source);
    expect(paths, ['/apks/', '/files/']);
    expect(files.single['name'], 'Example #1.apk');
    expect(files.single['path'], '/files/Example%20%231.apk');

    useForeignRedirect = true;
    await expectLater(RemoteClient.list(source), throwsA(isA<HttpException>()));
    expect(otherRequests, 0);
  });
}
