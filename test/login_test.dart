// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:agenda/screens/login.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final user = {
  'id': 'u1',
  'aud': 'authenticated',
  'email': 'a@b.pt',
  'app_metadata': <String, dynamic>{},
  'user_metadata': <String, dynamic>{},
  'created_at': '2026-12-01T00:00:00Z',
};

final jwt =
    'e30.${base64Url.encode(utf8.encode('{"exp":4102444800}')).replaceAll('=', '')}.e30';

void main() {
  for (final (typed, sent) in <(String, Map<String, String>?)>[
    ('123 456', {'email': 'a@b.pt', 'token': '123456'}),
    (
      'https://x.supabase.co/auth/v1/verify?token=pkce_ab12&type=recovery',
      {'token_hash': 'pkce_ab12'},
    ),
    (
      'https://safelinks.example/?url=https%3A%2F%2Fx%2Fverify%3Ftoken%3Dab12%26type%3Drecovery',
      {'token_hash': 'ab12'},
    ),
    // Já abriu o link: o endereço de localhost traz a sessão.
    (
      'http://localhost:3000/#access_token=$jwt&expires_in=3600&refresh_token=r&token_type=bearer&type=recovery',
      null,
    ),
  ]) {
    testWidgets(
      'recuperar a palavra-passe com "${typed.split('?').first.split('#').first}"',
      (t) async {
        final calls = <(String, Map<String, dynamic>)>[];
        var refuse = true;
        final client = SupabaseClient(
          'http://localhost',
          'k',
          authOptions: const AuthClientOptions(
            autoRefreshToken: false,
            authFlowType: AuthFlowType.implicit,
          ),
          httpClient: MockClient((r) async {
            final path = r.url.pathSegments.last;
            if (r.method != 'GET') {
              calls.add((path, jsonDecode(r.body) as Map<String, dynamic>));
            }
            http.Response json(Object o, [int code = 200]) => http.Response(
              jsonEncode(o),
              code,
              request: r,
              headers: {'content-type': 'application/json'},
            );
            if (r.method == 'PUT' && refuse) {
              refuse = false;
              return json({
                'code': 'same_password',
                'error_code': 'same_password',
                'msg': 'x',
              }, 422);
            }
            return switch (path) {
              'verify' => json({
                'access_token': jwt,
                'token_type': 'bearer',
                'expires_in': 3600,
                'refresh_token': 'r',
                'user': user,
              }),
              'user' => json(user),
              _ => json(<String, dynamic>{}),
            };
          }),
        );
        await t.pumpWidget(MaterialApp(home: LoginScreen(client: client)));
        await t.enterText(find.byType(TextField).first, 'a@b.pt');
        await t.tap(find.text('Esqueci-me da palavra-passe'));
        await t.pumpAndSettle();
        await t.tap(find.text('Enviar email'));
        await t.pumpAndSettle();
        expect(calls.single.$1, 'recover');
        expect(calls.single.$2['email'], 'a@b.pt');

        Finder field(String label) => find.widgetWithText(TextField, label);
        await t.enterText(field('Código ou link do email'), typed);
        await t.enterText(field('Palavra-passe nova'), 'segredo1');
        await t.pump();
        await t.tap(find.text('Mudar'));
        await t.pumpAndSettle();
        expect(find.textContaining('diferente da antiga'), findsOneWidget);

        // Palavra-passe recusada: tenta outra sem gastar o código outra vez.
        await t.enterText(field('Palavra-passe nova'), 'segredo2');
        await t.pump();
        await t.tap(find.text('Mudar'));
        await t.pumpAndSettle();
        expect(
          [for (final c in calls) c.$1],
          ['recover', if (sent != null) 'verify', 'user', 'user'],
        );
        if (sent != null) {
          expect(calls[1].$2, containsPair('type', 'recovery'));
          for (final e in sent.entries) {
            expect(calls[1].$2, containsPair(e.key, e.value));
          }
        }
        expect(calls.last.$2['password'], 'segredo2');
        expect(find.text('Recuperar a palavra-passe'), findsNothing);
      },
    );
  }
}
