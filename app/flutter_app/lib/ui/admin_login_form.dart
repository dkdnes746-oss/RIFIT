import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/platform_admin.dart';
import 'workspace_controller.dart';

class AdminLoginForm extends StatefulWidget {
  const AdminLoginForm({super.key, required this.model, this.onGoogleSignIn});

  final WorkspaceController model;
  final VoidCallback? onGoogleSignIn;

  @override
  State<AdminLoginForm> createState() => _AdminLoginFormState();
}

class _AdminLoginFormState extends State<AdminLoginForm> {
  final _form = GlobalKey<FormState>();
  final _alias = TextEditingController();
  final _password = TextEditingController();
  bool _reset = false;
  bool _resetRequested = false;

  @override
  void dispose() {
    _alias.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final model = widget.model;
    if (model.busy || _form.currentState?.validate() != true) return;
    if (_reset) {
      final accepted = await model.resetAdminPassword(_alias.text);
      if (mounted && accepted) setState(() => _resetRequested = true);
      return;
    }
    final password = _password.text;
    _password.clear();
    await model.signInAsAdmin(_alias.text, password);
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    final available =
        (model.repository as AdminCredentialsRepository).adminPasswordAvailable;
    final enabled = available && !model.busy;
    final reset = _reset;
    return Form(
      key: _form,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!available) ...[
              const Text('아이디·비밀번호 로그인은 관리자 계정 연결 후 사용할 수 있습니다.'),
              const SizedBox(height: 14),
            ],
            TextFormField(
              controller: _alias,
              enabled: enabled,
              autofillHints: const [AutofillHints.username],
              keyboardType: TextInputType.number,
              textInputAction: reset
                  ? TextInputAction.done
                  : TextInputAction.next,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              maxLength: 4,
              decoration: const InputDecoration(
                labelText: '관리자 아이디',
                border: OutlineInputBorder(),
                counterText: '',
              ),
              validator: (value) =>
                  value?.length == 4 ? null : '관리자 아이디 네 자리를 입력하세요.',
              onFieldSubmitted: reset ? (_) => _submit() : null,
            ),
            if (!reset) ...[
              const SizedBox(height: 14),
              TextFormField(
                controller: _password,
                enabled: enabled,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                autofillHints: const [AutofillHints.password],
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: '비밀번호',
                  border: OutlineInputBorder(),
                ),
                validator: (value) =>
                    value?.isNotEmpty == true ? null : '비밀번호를 입력하세요.',
                onFieldSubmitted: (_) => _submit(),
              ),
            ],
            const SizedBox(height: 14),
            if (model.error != null && !_resetRequested) ...[
              Semantics(
                liveRegion: true,
                child: Text(
                  adminLoginError,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (_resetRequested) ...[
              Semantics(
                liveRegion: true,
                child: const Text('재설정할 수 있는 계정이라면 등록된 주소로 안내 메일이 전송됩니다.'),
              ),
              const SizedBox(height: 12),
            ],
            FilledButton(
              onPressed: enabled ? _submit : null,
              child: Text(
                model.busy
                    ? '확인 중'
                    : reset
                    ? '재설정 링크 요청'
                    : '로그인',
              ),
            ),
            TextButton(
              onPressed: enabled
                  ? () => setState(() {
                      _reset = !reset;
                      _resetRequested = false;
                      _password.clear();
                      _form.currentState?.clearError();
                    })
                  : null,
              child: Text(reset ? '관리자 로그인으로 돌아가기' : '비밀번호 재설정'),
            ),
            if (!available)
              FilledButton.icon(
                onPressed: model.busy ? null : widget.onGoogleSignIn,
                icon: const Icon(Icons.login, size: 19),
                label: Text(model.busy ? '계정 확인 중' : 'Google로 관리자 로그인'),
              )
            else if (!reset)
              TextButton(
                onPressed: enabled ? widget.onGoogleSignIn : null,
                child: const Text('기존 Google 계정으로 로그인'),
              ),
          ],
        ),
      ),
    );
  }
}
