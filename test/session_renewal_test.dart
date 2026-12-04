import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:alghaith_app/core/network/api_client.dart';
import 'package:alghaith_app/core/network/api_exception.dart';

String token(String name, {int ageDays = 0, bool sid = true}) {
  final iat = DateTime.now().millisecondsSinceEpoch ~/ 1000 - ageDays * 86400;
  final payload = {'n': name, 'iat': iat, if (sid) 'sid': 's'};
  return '${base64Url.encode(utf8.encode(jsonEncode(payload)))}.sig';
}

void main() {
  final client = ApiClient.instance;
  final oldToken = token('old');
  final newToken = token('new');
  late List<String> renewed;
  late int expired;

  setUp(() {
    renewed = [];
    expired = 0;
    client.setSessionToken(null);
    client.setSessionToken(oldToken);
    ApiClient.onSessionRefreshed = renewed.add;
    ApiClient.onSessionExpired = () {
      expired++;
      return true;
    };
  });
  tearDown(() {
    ApiClient.onSessionRefreshed = null;
    ApiClient.onSessionExpired = null;
    client.setSessionToken(null);
  });

  Future<T> withServer<T>(
    Future<T> Function() body,
    Future<http.Response> Function(http.Request) handler,
  ) =>
      http.runWithClient(body, () => MockClient(handler));

  String bearer(http.Request r) =>
      (r.headers['Authorization'] ?? '').replaceFirst('Bearer ', '');
  http.Response rejected() => http.Response('{"message":"x"}', 401);
  bool isUpgrade(http.Request r) => r.url.path.endsWith('/auth/upgrade-session');

  test('401 renews silently and retries', () async {
    final result = await withServer(() => client.get('/db/x'), (r) async {
      if (isUpgrade(r)) return http.Response('{"token":"$newToken"}', 200);
      return bearer(r) == newToken ? http.Response('{"ok":1}', 200) : rejected();
    });
    expect(result, {'ok': 1});
    expect(renewed, [newToken]);
    expect(expired, 0);
  });

  test('temporary renewal failure keeps the user signed in', () async {
    for (final failure in [
      () async => http.Response('{}', 503),
      () async => http.Response('{}', 429),
      () async => throw const SocketException('offline'),
    ]) {
      await expectLater(
        withServer(() => client.get('/db/x'),
            (r) async => isUpgrade(r) ? await failure() : rejected()),
        throwsA(isA<ApiException>()
            .having((e) => e.code, 'code', ApiClient.renewalUnavailableCode)),
      );
    }
    expect(expired, 0);
    expect(client.sessionToken, oldToken);
  });

  test('expiry ignored while busy is reported again later', () async {
    var busy = true;
    ApiClient.onSessionExpired = () {
      if (busy) return false;
      expired++;
      return true;
    };
    Future<void> call() => expectLater(
          withServer(() => client.get('/db/x'), (_) async => rejected()),
          throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 401)),
        );
    await call();
    expect(expired, 0);
    busy = false;
    await call();
    await call();
    expect(expired, 1);
  });

  test('account switch: no logout and no replay with the other token', () async {
    final other = token('other');
    final sent = <String>[];
    await expectLater(
      withServer(() => client.post('/db/x'), (r) async {
        sent.add(bearer(r));
        client.setSessionToken(other);
        return rejected();
      }),
      throwsA(isA<ApiException>()),
    );
    expect(sent, [oldToken]);
    expect(expired, 0);
    expect(client.sessionToken, other);
  });

  test('logout during renewal does not restore the session', () async {
    await expectLater(
      withServer(() => client.get('/db/x'), (r) async {
        if (!isUpgrade(r)) return rejected();
        client.setSessionToken(null);
        return http.Response('{"token":"$newToken"}', 200);
      }),
      throwsA(isA<ApiException>()),
    );
    expect(client.sessionToken, isNull);
    expect(renewed, isEmpty);
  });

  test('proactive renewal: weekly, or legacy token', () async {
    final now = DateTime.now();
    expect(ApiClient.shouldRenewSession(token('a'), now), isFalse);
    expect(ApiClient.shouldRenewSession(token('a', ageDays: 8), now), isTrue);
    expect(ApiClient.shouldRenewSession(token('a', sid: false), now), isTrue);
    expect(ApiClient.shouldRenewSession('garbage', now), isFalse);

    client.setSessionToken(token('aged', ageDays: 8));
    var upgrades = 0;
    await withServer(() async {
      await client.get('/db/x');
      await client.get('/db/x');
      await Future<void>.delayed(Duration.zero);
    }, (r) async {
      if (!isUpgrade(r)) return http.Response('{}', 200);
      upgrades++;
      return http.Response('{"token":"$newToken"}', 200);
    });
    expect(upgrades, 1);
    expect(client.sessionToken, newToken);
  });
}
