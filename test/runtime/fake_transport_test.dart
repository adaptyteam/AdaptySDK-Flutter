/// The contract of the in-memory native side the runtime tests build on.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../support/fake_transport.dart';

void main() {
  test('a reply holds for every following call of its method until it is replaced', () async {
    final fake = FakeTransport()..reply('is_activated', true);

    expect(jsonDecode((await fake.invoke('is_activated', '{}'))!), {'success': true});
    expect(jsonDecode((await fake.invoke('is_activated', '{}'))!), {'success': true});

    fake.replyError('is_activated', code: 2002);

    final error = {
      'error': {'adapty_code': 2002, 'message': 'x'},
    };
    expect(jsonDecode((await fake.invoke('is_activated', '{}'))!), error);
    expect(jsonDecode((await fake.invoke('is_activated', '{}'))!), error);
  });

  test('replyJson answers with the success value written as given', () async {
    final fake = FakeTransport()..replyJson('get_balance', '18446744073709551615');

    expect(await fake.invoke('get_balance', '{}'), '{"success":18446744073709551615}');
  });

  test('replyError writes the detail only when it is given', () async {
    final fake = FakeTransport()..replyError('get_profile', code: 2002, message: 'm');
    expect(jsonDecode((await fake.invoke('get_profile', '{}'))!), {
      'error': {'adapty_code': 2002, 'message': 'm'},
    });

    fake.replyError('get_profile', code: 2002, message: 'm', detail: 'd');
    expect(jsonDecode((await fake.invoke('get_profile', '{}'))!), {
      'error': {'adapty_code': 2002, 'message': 'm', 'detail': 'd'},
    });
  });

  test('throwOn throws its error from every following call of its method in place of a reply', () async {
    final error = StateError('no plugin');
    final fake = FakeTransport()..throwOn('get_profile', error);

    await expectLater(fake.invoke('get_profile', '{}'), throwsA(same(error)));
    await expectLater(fake.invoke('get_profile', '{}'), throwsA(same(error)));
    expect(fake.calls.map((call) => call.$1), ['get_profile', 'get_profile']);
  });

  test('a later reply replaces an earlier throwOn, and a later throwOn replaces an earlier reply', () async {
    final error = StateError('no plugin');
    final fake = FakeTransport();
    final setters = <String, (void Function(), String)>{
      'reply': (() => fake.reply('get_profile', 1), '{"success":1}'),
      'replyJson': (() => fake.replyJson('get_profile', '2'), '{"success":2}'),
      'replyError': (() => fake.replyError('get_profile', code: 2002), '{"error":{"adapty_code":2002,"message":"x"}}'),
    };

    for (final MapEntry(key: name, value: (setReply, answer)) in setters.entries) {
      fake.throwOn('get_profile', error);
      setReply();
      expect(await fake.invoke('get_profile', '{}'), answer, reason: '$name after throwOn');

      fake.throwOn('get_profile', error);
      await expectLater(fake.invoke('get_profile', '{}'), throwsA(same(error)), reason: 'throwOn after $name');
    }
  });

  test('a method without a reply is answered as the native side answers a call without a result', () async {
    expect(await FakeTransport().invoke('get_profile', '{}'), '{"success":true}');
  });

  test('a held method is answered only once its completer completes', () async {
    final fake = FakeTransport()..reply('is_activated', true);
    final hold = fake.hold('is_activated');

    String? reply;
    final call = fake.invoke('is_activated', '{}').then((value) => reply = value);
    await pumpEventQueue();
    expect(reply, isNull);

    hold.complete();
    await call;
    expect(jsonDecode(reply!), {'success': true});
  });

  test('deliver without an event handler names the calls that install one', () {
    expect(
      () => FakeTransport().deliver('did_load_latest_profile', {}),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          'no event handler: call Adapty().activate() or setupAfterHotRestart() first',
        ),
      ),
    );
  });
}
