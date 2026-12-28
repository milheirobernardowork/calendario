// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'common.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.client});

  final SupabaseClient client;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    final password = _password.text;
    if (email.isEmpty || password.length < 6) {
      setState(() {
        _message =
            'Indica o email e uma palavra-passe com 6 ou mais caracteres.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await widget.client.auth.signInWithPassword(
        email: email,
        password: password,
      );
    } catch (e) {
      if (mounted) setState(() => _message = _errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Image.asset('assets/logo.png', height: 96),
                  const SizedBox(height: 12),
                  Text(
                    'WolfCal',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 32),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _password,
                    obscureText: true,
                    autofillHints: const [AutofillHints.password],
                    onSubmitted: (_) => _submit(),
                    decoration: const InputDecoration(
                      labelText: 'Palavra-passe',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (_message != null) ...[
                    const SizedBox(height: 12),
                    Text(_message!, style: TextStyle(color: scheme.error)),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Entrar'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => showDialog<void>(
                            context: context,
                            barrierDismissible: false,
                            builder: (_) => _RecoverDialog(
                              client: widget.client,
                              email: _email.text.trim(),
                            ),
                          ),
                    child: const Text('Esqueci-me da palavra-passe'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _errorText(Object e) => switch (e) {
  AuthRetryableFetchException() => 'Sem ligação ao servidor. Tenta novamente.',
  AuthException(code: 'invalid_credentials') =>
    'Email ou palavra-passe errados.',
  AuthException(code: 'otp_expired' || 'access_denied') =>
    'Código ou link errado, já usado ou fora de prazo. Pede outro email.',
  AuthException(code: 'over_email_send_rate_limit') =>
    'Já foram pedidos vários emails. Tenta daqui a uma hora.',
  AuthException(code: 'email_address_not_authorized') =>
    'O Supabase não envia emails para este endereço.',
  AuthException(code: 'same_password') =>
    'A palavra-passe nova tem de ser diferente da antiga.',
  AuthException() => e.message,
  _ => 'Sem ligação ao servidor. Tenta novamente.',
};

/// Token de um link de recuperação (mesmo que o programa de email o tenha
/// embrulhado noutro link), ou `null` se o texto não for um link.
final _linkToken = RegExp(r'token(?:_hash)?(?:=|%3D)([\w-]+)');

/// Endereço onde o navegador fica depois de se abrir o link: a app não tem
/// página web, por isso aparece um erro (localhost), mas a sessão vem nele.
final _openedLink = RegExp(r'[#?&](access_token|code|error)=');

/// Recuperar a palavra-passe: pede o email e troca-a com o código ou o link
/// recebido.
class _RecoverDialog extends StatefulWidget {
  const _RecoverDialog({required this.client, required this.email});

  final SupabaseClient client;
  final String email;

  @override
  State<_RecoverDialog> createState() => _RecoverDialogState();
}

class _RecoverDialogState extends State<_RecoverDialog> {
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _hidden = true;
  bool _busy = false;
  bool _sent = false;
  String? _error;

  /// O código só serve uma vez: se depois a palavra-passe for recusada,
  /// tenta-se outra sem o voltar a usar.
  bool _verified = false;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _error = _errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() => _run(() async {
    await widget.client.auth.resetPasswordForEmail(_email.text.trim());
    _sent = true;
  });

  Future<void> _change() => _run(() async {
    final auth = widget.client.auth;
    if (!_verified) {
      final code = _code.text.replaceAll(RegExp(r'\s'), '');
      final link = _linkToken.firstMatch(code)?[1];
      if (_openedLink.hasMatch(code)) {
        await auth.getSessionFromUrl(Uri.parse(code));
      } else if (link != null) {
        await auth.verifyOTP(type: OtpType.recovery, tokenHash: link);
      } else {
        await auth.verifyOTP(
          type: OtpType.recovery,
          email: _email.text.trim(),
          token: code,
        );
      }
      _verified = true;
    }
    await auth.updateUser(UserAttributes(password: _password.text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Palavra-passe mudada.')));
    Navigator.pop(context);
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasEmail = _email.text.trim().isNotEmpty;
    void changed(String _) => setState(() {});
    return AlertDialog(
      title: const Text('Recuperar a palavra-passe'),
      content: SizedBox(
        width: dialogWidth(context, 400),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 6),
              TextField(
                controller: _email,
                enabled: !_verified,
                keyboardType: TextInputType.emailAddress,
                onChanged: changed,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.tonal(
                onPressed: _busy || _verified || !hasEmail ? null : _send,
                child: Text(_sent ? 'Enviar outra vez' : 'Enviar email'),
              ),
              const SizedBox(height: 16),
              Text(
                '${_sent ? 'Se a conta existir, o email chega dentro de minutos '
                          '(vê também o spam). ' : ''}'
                'Cola aqui o código ou o link do email. Se já abriste o link e '
                'a página deu erro, cola o endereço dessa página.',
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _code,
                enabled: !_verified,
                onChanged: changed,
                decoration: const InputDecoration(
                  labelText: 'Código ou link do email',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                obscureText: _hidden,
                autofillHints: const [AutofillHints.newPassword],
                onChanged: changed,
                decoration: InputDecoration(
                  labelText: 'Palavra-passe nova',
                  helperText: '6 ou mais caracteres',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: _hidden ? 'Mostrar' : 'Esconder',
                    icon: Icon(
                      _hidden ? Icons.visibility : Icons.visibility_off,
                    ),
                    onPressed: () => setState(() => _hidden = !_hidden),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: scheme.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed:
              _busy ||
                  !hasEmail ||
                  _code.text.trim().isEmpty ||
                  _password.text.length < 6
              ? null
              : _change,
          child: const Text('Mudar'),
        ),
      ],
    );
  }
}
