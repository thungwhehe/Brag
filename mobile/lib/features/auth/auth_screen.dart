import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, this.register = false});
  final bool register;
  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(),
      email = TextEditingController(),
      phone = TextEditingController(),
      password = TextEditingController();
  bool obscure = true;
  @override
  void dispose() {
    for (final c in [name, email, phone, password]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BragPage(
    title: '',
    logout: false,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: AutofillGroup(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const SizedBox(height: 24),
              Text(
                widget.register ? 'Tạo tài khoản' : 'Chào mừng trở lại',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text(
                widget.register
                    ? 'Bắt đầu hành trình cùng brag'
                    : 'Đăng nhập để tiếp tục hành trình',
                style: const TextStyle(color: muted, fontSize: 16),
              ),
              const SizedBox(height: 32),
              Surface(
                padding: 20,
                child: Form(
                  key: form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (widget.register) ...[
                        TextFormField(
                          controller: name,
                          decoration: const InputDecoration(
                            labelText: 'Họ và tên',
                          ),
                          validator: requiredField,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.name],
                        ),
                        const SizedBox(height: 20),
                      ],
                      TextFormField(
                        controller: email,
                        decoration: const InputDecoration(
                          labelText: 'Email',
                          hintText: 'email@brag.demo',
                        ),
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        autofillHints: const [AutofillHints.email],
                        validator: emailValidator,
                      ),
                      const SizedBox(height: 20),
                      if (widget.register) ...[
                        TextFormField(
                          controller: phone,
                          decoration: const InputDecoration(
                            labelText: 'Số điện thoại',
                          ),
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.telephoneNumber],
                          validator: phoneValidator,
                        ),
                        const SizedBox(height: 20),
                      ],
                      TextFormField(
                        controller: password,
                        obscureText: obscure,
                        autocorrect: false,
                        enableSuggestions: false,
                        autofillHints: [
                          widget.register
                              ? AutofillHints.newPassword
                              : AutofillHints.password,
                        ],
                        decoration: InputDecoration(
                          labelText: 'Mật khẩu',
                          suffixIcon: IconButton(
                            tooltip: obscure ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                            icon: Icon(
                              obscure
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () => setState(() => obscure = !obscure),
                          ),
                        ),
                        validator: widget.register
                            ? passwordValidator
                            : requiredField,
                      ),
                      const SizedBox(height: 24),
                      ActionButton(
                        label: widget.register ? 'Đăng ký' : 'Đăng nhập',
                        onPressed: () async {
                          if (!form.currentState!.validate()) return;
                          if (widget.register) {
                            await ref
                                .read(repositoryProvider)
                                .register(
                                  name: name.text,
                                  email: email.text,
                                  phone: phone.text,
                                  password: password.text,
                                );
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Đăng ký thành công. Vui lòng đăng nhập.',
                                ),
                              ),
                            );
                            context.go('/login');
                          } else {
                            await ref
                                .read(sessionProvider.notifier)
                                .login(email.text, password.text);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              TextButton(
                onPressed: () =>
                    context.go(widget.register ? '/login' : '/register'),
                child: Text(
                  widget.register
                      ? 'Đã có tài khoản? Đăng nhập'
                      : 'Chưa có tài khoản? Đăng ký',
                ),
              ),
              const SizedBox(height: 40),
              const Text(
                'Một ứng dụng cho hành khách, tài xế và quản trị viên',
                textAlign: TextAlign.center,
                style: TextStyle(color: muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
