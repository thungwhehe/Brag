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
      password = TextEditingController(),
      confirmation = TextEditingController();
  bool obscure = true;
  @override
  void dispose() {
    for (final c in [name, email, phone, password, confirmation]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.register ? _registration(context) : _login(context);

  Widget _signupField(
    String label,
    TextEditingController controller, {
    required String? Function(String?) validator,
    required String autofill,
    TextInputType? keyboard,
    bool secret = false,
    bool last = false,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        label,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 8),
      Semantics(
        label: label,
        child: TextFormField(
          controller: controller,
          validator: validator,
          keyboardType: keyboard,
          textInputAction: last ? TextInputAction.done : TextInputAction.next,
          autofillHints: [autofill],
          obscureText: secret && obscure,
          autocorrect: false,
          enableSuggestions: !secret,
          decoration: InputDecoration(
            errorMaxLines: 3,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
            suffixIcon: secret
                ? IconButton(
                    tooltip: obscure ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                    icon: Icon(
                      obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 20,
                    ),
                    onPressed: () => setState(() => obscure = !obscure),
                  )
                : null,
          ),
        ),
      ),
    ],
  );

  // Layout adapted from shadcn/ui signup-03, using BRAG's existing auth flow.
  Widget _registration(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF4F4F5),
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (constraints.maxHeight - 48).clamp(0, double.infinity),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 384),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: ink,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Icon(
                            Icons.route_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'brag',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 18,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: line),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x08000000),
                            blurRadius: 3,
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                      child: AutofillGroup(
                        child: Form(
                          key: form,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'Tạo tài khoản',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -.5,
                                ),
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Nhập thông tin để bắt đầu cùng BRAG',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: muted, fontSize: 14),
                              ),
                              const SizedBox(height: 24),
                              _signupField(
                                'Họ và tên',
                                name,
                                validator: requiredField,
                                autofill: AutofillHints.name,
                              ),
                              const SizedBox(height: 20),
                              _signupField(
                                'Email',
                                email,
                                validator: emailValidator,
                                keyboard: TextInputType.emailAddress,
                                autofill: AutofillHints.email,
                              ),
                              const SizedBox(height: 20),
                              _signupField(
                                'Số điện thoại',
                                phone,
                                validator: phoneValidator,
                                keyboard: TextInputType.phone,
                                autofill: AutofillHints.telephoneNumber,
                              ),
                              const SizedBox(height: 20),
                              _signupField(
                                'Mật khẩu',
                                password,
                                validator: passwordValidator,
                                autofill: AutofillHints.newPassword,
                                secret: true,
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Mật khẩu cần ít nhất 8 ký tự.',
                                style: TextStyle(color: muted, fontSize: 12),
                              ),
                              const SizedBox(height: 20),
                              _signupField(
                                'Xác nhận mật khẩu',
                                confirmation,
                                validator: (value) =>
                                    requiredField(value) ??
                                    (value == password.text
                                        ? null
                                        : 'Mật khẩu xác nhận chưa khớp'),
                                autofill: AutofillHints.newPassword,
                                secret: true,
                                last: true,
                              ),
                              const SizedBox(height: 24),
                              Theme(
                                data: Theme.of(context).copyWith(
                                  filledButtonTheme: FilledButtonThemeData(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: ink,
                                      foregroundColor: Colors.white,
                                      minimumSize: const Size(48, 48),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                  ),
                                ),
                                child: ActionButton(
                                  label: 'Tạo tài khoản',
                                  onPressed: () async {
                                    if (!form.currentState!.validate()) return;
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
                                  },
                                ),
                              ),
                              const SizedBox(height: 12),
                              TextButton(
                                onPressed: () => context.go('/login'),
                                child: const Text(
                                  'Đã có tài khoản? Đăng nhập',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 13),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  // Layout adapted from shadcn/ui login-03, using BRAG's existing auth flow.
  Widget _login(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF4F4F5),
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (constraints.maxHeight - 48).clamp(0, double.infinity),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 384),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: ink,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Icon(
                            Icons.route_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'brag',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 18,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: line),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x08000000),
                            blurRadius: 3,
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                      child: AutofillGroup(
                        child: Form(
                          key: form,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'Chào mừng trở lại',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -.5,
                                ),
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Đăng nhập bằng tài khoản BRAG của bạn',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: muted, fontSize: 14),
                              ),
                              const SizedBox(height: 24),
                              const Text(
                                'Email',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextFormField(
                                controller: email,
                                decoration: const InputDecoration(
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 12,
                                  ),
                                ),
                                keyboardType: TextInputType.emailAddress,
                                textInputAction: TextInputAction.next,
                                autocorrect: false,
                                autofillHints: const [AutofillHints.email],
                                validator: emailValidator,
                              ),
                              const SizedBox(height: 20),
                              const Text(
                                'Mật khẩu',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextFormField(
                                controller: password,
                                obscureText: obscure,
                                autocorrect: false,
                                enableSuggestions: false,
                                autofillHints: const [AutofillHints.password],
                                validator: requiredField,
                                decoration: InputDecoration(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 12,
                                  ),
                                  suffixIcon: IconButton(
                                    tooltip: obscure
                                        ? 'Hiện mật khẩu'
                                        : 'Ẩn mật khẩu',
                                    icon: Icon(
                                      obscure
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                      size: 20,
                                    ),
                                    onPressed: () =>
                                        setState(() => obscure = !obscure),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 24),
                              Theme(
                                data: Theme.of(context).copyWith(
                                  filledButtonTheme: FilledButtonThemeData(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: ink,
                                      foregroundColor: Colors.white,
                                      minimumSize: const Size(48, 48),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                  ),
                                ),
                                child: ActionButton(
                                  label: 'Đăng nhập',
                                  onPressed: () async {
                                    if (!form.currentState!.validate()) return;
                                    await ref
                                        .read(sessionProvider.notifier)
                                        .login(email.text, password.text);
                                  },
                                ),
                              ),
                              const SizedBox(height: 12),
                              TextButton(
                                onPressed: () => context.go('/register'),
                                child: const Text(
                                  'Chưa có tài khoản? Đăng ký',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 13),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () => context.go('/carpool'),
                                icon: const Icon(Icons.groups_outlined),
                                label: const Text('Đi xe ghép'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
