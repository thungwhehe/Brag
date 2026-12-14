import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';

const _heroBackground = Color(0xFF053B2C);

/// Whether the hero's gradient keeps drifting. It never settles, so tests
/// turn it off (see test/flutter_test_config.dart).
@visibleForTesting
bool authHeroFlows = true;

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, this.register = false});
  final bool register;
  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen>
    with TickerProviderStateMixin {
  // One key per form: both are on screen while switching between them.
  final loginForm = GlobalKey<FormState>(),
      registerForm = GlobalKey<FormState>();
  final name = TextEditingController(),
      email = TextEditingController(),
      phone = TextEditingController(),
      password = TextEditingController(),
      confirmation = TextEditingController();
  bool obscure = true, started = false;

  /// The trip drawn behind the brand: plays once, then rests.
  late final trip = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4200),
  );

  /// Title, fields and buttons rise in one after another.
  late final entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  late final shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  /// The gradient behind the map drifts slowly, in a seamless loop.
  late final flow = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 20),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (started) return;
    started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      trip.value = 1;
      entrance.value = 1;
    } else {
      trip.forward();
      entrance.forward();
      if (authHeroFlows) flow.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant AuthScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.register != widget.register &&
        !MediaQuery.disableAnimationsOf(context)) {
      entrance.forward(from: .35);
    }
  }

  @override
  void dispose() {
    for (final c in [name, email, phone, password, confirmation]) {
      c.dispose();
    }
    trip.dispose();
    entrance.dispose();
    shake.dispose();
    flow.dispose();
    super.dispose();
  }

  void _rejected() {
    HapticFeedback.mediumImpact();
    if (!MediaQuery.disableAnimationsOf(context)) shake.forward(from: 0);
  }

  Future<void> _login() async {
    if (!loginForm.currentState!.validate()) return _rejected();
    try {
      await ref.read(sessionProvider.notifier).login(email.text, password.text);
    } catch (_) {
      if (mounted) _rejected();
      rethrow; // ActionButton shows the message.
    }
  }

  Future<void> _register() async {
    if (!registerForm.currentState!.validate()) return _rejected();
    try {
      await ref
          .read(repositoryProvider)
          .register(
            name: name.text,
            email: email.text,
            phone: phone.text,
            password: password.text,
          );
    } catch (_) {
      if (mounted) _rejected();
      rethrow;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Đăng ký thành công. Vui lòng đăng nhập.')),
    );
    context.go('/login');
  }

  /// Item [index] of the form fades and rises in after the ones before it.
  Widget _rise(int index, Widget child) {
    final start = math.min(.6, index * .07);
    final curve = CurvedAnimation(
      parent: entrance,
      curve: Interval(start, math.min(1, start + .45), curve: Curves.easeOut),
    );
    return FadeTransition(
      opacity: curve,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, .35),
          end: Offset.zero,
        ).animate(curve),
        child: child,
      ),
    );
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    required IconData icon,
    required String? Function(String?) validator,
    required String autofill,
    TextInputType? keyboard,
    bool secret = false,
    bool last = false,
    String? helper,
  }) => TextFormField(
    controller: controller,
    validator: validator,
    keyboardType: keyboard,
    textInputAction: last ? TextInputAction.done : TextInputAction.next,
    autofillHints: [autofill],
    obscureText: secret && obscure,
    autocorrect: false,
    enableSuggestions: !secret,
    decoration: InputDecoration(
      labelText: label,
      helperText: helper,
      errorMaxLines: 3,
      prefixIcon: Icon(icon, size: 20),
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
  );

  Widget _heading(String title, String subtitle) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _rise(
        0,
        Text(
          title,
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            letterSpacing: -.6,
            color: ink,
          ),
        ),
      ),
      const SizedBox(height: 4),
      _rise(1, Text(subtitle, style: const TextStyle(color: muted))),
    ],
  );

  Widget _switchLink(int index, String text, String route) => _rise(
    index,
    TextButton(
      onPressed: () => context.go(route),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );

  Widget _loginForm() => AutofillGroup(
    key: const ValueKey('login'),
    child: Form(
      key: loginForm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading('Chào mừng trở lại', 'Đăng nhập để tiếp tục hành trình.'),
          const SizedBox(height: 24),
          _rise(
            2,
            _field(
              'Email',
              email,
              icon: Icons.mail_outline_rounded,
              validator: emailValidator,
              keyboard: TextInputType.emailAddress,
              autofill: AutofillHints.email,
            ),
          ),
          const SizedBox(height: 14),
          _rise(
            3,
            _field(
              'Mật khẩu',
              password,
              icon: Icons.lock_outline_rounded,
              validator: requiredField,
              autofill: AutofillHints.password,
              secret: true,
              last: true,
            ),
          ),
          const SizedBox(height: 24),
          _rise(4, ActionButton(label: 'Đăng nhập', onPressed: _login)),
          const SizedBox(height: 4),
          _switchLink(5, 'Chưa có tài khoản? Đăng ký', '/register'),
          // Xe ghép (TV4) dùng tài khoản backend thật, tách khỏi phiên preview.
          _rise(
            6,
            TextButton.icon(
              onPressed: () => context.go('/carpool'),
              icon: const Icon(Icons.groups_outlined),
              label: const Text('Đi xe ghép'),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _registerForm() => AutofillGroup(
    key: const ValueKey('register'),
    child: Form(
      key: registerForm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading('Tạo tài khoản', 'Vài thông tin là bạn có thể đặt xe.'),
          const SizedBox(height: 24),
          _rise(
            2,
            _field(
              'Họ và tên',
              name,
              icon: Icons.person_outline_rounded,
              validator: requiredField,
              autofill: AutofillHints.name,
            ),
          ),
          const SizedBox(height: 14),
          _rise(
            3,
            _field(
              'Email',
              email,
              icon: Icons.mail_outline_rounded,
              validator: emailValidator,
              keyboard: TextInputType.emailAddress,
              autofill: AutofillHints.email,
            ),
          ),
          const SizedBox(height: 14),
          _rise(
            4,
            _field(
              'Số điện thoại',
              phone,
              icon: Icons.phone_outlined,
              validator: phoneValidator,
              keyboard: TextInputType.phone,
              autofill: AutofillHints.telephoneNumber,
            ),
          ),
          const SizedBox(height: 14),
          _rise(
            5,
            _field(
              'Mật khẩu',
              password,
              icon: Icons.lock_outline_rounded,
              validator: passwordValidator,
              autofill: AutofillHints.newPassword,
              secret: true,
              helper: 'Ít nhất 8 ký tự.',
            ),
          ),
          const SizedBox(height: 14),
          _rise(
            6,
            _field(
              'Xác nhận mật khẩu',
              confirmation,
              icon: Icons.lock_reset_rounded,
              validator: (value) =>
                  requiredField(value) ??
                  (value == password.text
                      ? null
                      : 'Mật khẩu xác nhận chưa khớp'),
              autofill: AutofillHints.newPassword,
              secret: true,
              last: true,
            ),
          ),
          const SizedBox(height: 24),
          _rise(7, ActionButton(label: 'Tạo tài khoản', onPressed: _register)),
          const SizedBox(height: 4),
          _switchLink(8, 'Đã có tài khoản? Đăng nhập', '/login'),
        ],
      ),
    ),
  );

  Widget _form() => AnimatedBuilder(
    animation: shake,
    builder: (context, child) {
      final t = shake.value;
      return Transform.translate(
        offset: Offset(math.sin(t * math.pi * 6) * 10 * (1 - t), 0),
        child: child,
      );
    },
    child: AnimatedSize(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          children: [...previous, ?current],
        ),
        child: widget.register ? _registerForm() : _loginForm(),
      ),
    ),
  );

  /// The login keeps its own look: soft grey fields without a border and
  /// taller buttons, under the animated hero.
  ThemeData _formTheme(ThemeData base) {
    OutlineInputBorder border([BorderSide side = BorderSide.none]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: side,
        );
    return base.copyWith(
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        fillColor: softFill,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: border(),
        enabledBorder: border(),
        disabledBorder: border(),
        focusedBorder: border(const BorderSide(color: brandGreen, width: 2)),
        errorBorder: border(const BorderSide(color: danger)),
        focusedErrorBorder: border(const BorderSide(color: danger, width: 2)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: base.filledButtonTheme.style?.copyWith(
          minimumSize: const WidgetStatePropertyAll(Size(48, 54)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Theme(
      data: _formTheme(Theme.of(context)),
      child: _page(context, keyboard),
    );
  }

  Widget _page(BuildContext context, bool keyboard) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Light status bar icons over the dark hero.
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _heroBackground,
        body: LayoutBuilder(
          builder: (context, c) {
            if (c.maxWidth >= 840) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _RouteHero(trip: trip, flow: flow, intro: entrance),
                  ),
                  SizedBox(
                    width: 480,
                    child: ColoredBox(
                      color: Colors.white,
                      child: SafeArea(
                        child: Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(40),
                            child: _form(),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }
            final heroHeight = keyboard
                ? MediaQuery.paddingOf(context).top + 76
                : c.maxHeight * (widget.register ? .3 : .48);
            const duration = Duration(milliseconds: 280);
            const curve = Curves.easeOutCubic;
            return Stack(
              children: [
                // The hero runs on under the sheet's rounded corners.
                AnimatedPositioned(
                  duration: duration,
                  curve: curve,
                  top: 0,
                  left: 0,
                  right: 0,
                  height: heroHeight + 28,
                  child: _RouteHero(
                    trip: trip,
                    flow: flow,
                    intro: entrance,
                    compact: keyboard,
                  ),
                ),
                Column(
                  children: [
                    AnimatedContainer(
                      duration: duration,
                      curve: curve,
                      height: heroHeight,
                    ),
                    Expanded(
                      child: Material(
                        color: Colors.white,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(28),
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: SingleChildScrollView(
                          padding: EdgeInsets.fromLTRB(
                            24,
                            28,
                            24,
                            24 + MediaQuery.paddingOf(context).bottom,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 440),
                              child: _form(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The brand over an abstract city map, where a ride is drawn from pickup
/// to drop-off: the route traces itself and a car drives it.
class _RouteHero extends StatelessWidget {
  const _RouteHero({
    required this.trip,
    required this.flow,
    required this.intro,
    this.compact = false,
  });
  final Animation<double> trip, flow, intro;
  final bool compact;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'brag. Đi đâu cũng có xe.',
    excludeSemantics: true,
    child: ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(child: CustomPaint(painter: _AuroraPainter(flow))),
          RepaintBoundary(child: CustomPaint(painter: _TripPainter(trip))),
          // Keep the brand legible over the streets.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, .36],
                colors: [Color(0x99053B2C), Color(0x00053B2C)],
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
              child: FadeTransition(
                opacity: CurvedAnimation(
                  parent: intro,
                  curve: const Interval(0, .5, curve: Curves.easeOut),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12.5),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x33000000),
                                blurRadius: 16,
                                offset: Offset(0, 6),
                              ),
                            ],
                          ),
                          child: const CustomPaint(
                            size: Size.square(44),
                            painter: BrandMarkPainter(tile: false),
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Text(
                          'brag',
                          style: TextStyle(
                            fontSize: 32,
                            height: 1.1,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -1.2,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    if (!compact) ...[
                      const SizedBox(height: 6),
                      const Text(
                        'Đi đâu cũng có xe.',
                        style: TextStyle(
                          fontSize: 16,
                          color: Color(0xCCFFFFFF),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _TripPainter extends CustomPainter {
  _TripPainter(this.trip) : super(repaint: trip);
  final Animation<double> trip;

  // Streets as fractions of the scene: (x1, y1, x2, y2, major road).
  static const _streets = [
    (0.0, .52, 1.0, .52, true),
    (0.0, .84, 1.0, .84, true),
    (.30, 0.0, .30, 1.0, true),
    (.74, 0.0, .74, 1.0, true),
    (0.0, 1.0, 1.0, .30, true),
    (.52, .30, 1.0, .30, false),
    (0.0, .68, .30, .68, false),
    (.52, .30, .52, 1.0, false),
    (.12, .40, .12, 1.0, false),
    (.88, .52, .88, 1.0, false),
    (.30, .40, .74, .40, false),
    (.74, .68, 1.0, .68, false),
  ];

  // The ride follows the streets above, pickup first.
  static const _route = [
    Offset(.12, .84),
    Offset(.30, .84),
    Offset(.30, .52),
    Offset(.52, .52),
    Offset(.52, .30),
    Offset(.86, .30),
  ];

  /// Progress of [t] through the window [a, b], eased.
  static double _phase(
    double t,
    double a,
    double b, [
    Curve curve = Curves.easeInOut,
  ]) => curve.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    final t = trip.value;
    Offset at(Offset p) => Offset(p.dx * size.width, p.dy * size.height);

    // A park and a river give the map some texture.
    final streets = _phase(t, 0, .18, Curves.easeOut);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          .76 * size.width,
          .54 * size.height,
          .86 * size.width,
          .66 * size.height,
        ),
        const Radius.circular(10),
      ),
      Paint()..color = Colors.white.withValues(alpha: .07 * streets),
    );
    final river = Path()
      ..moveTo(0, .22 * size.height)
      ..cubicTo(
        .25 * size.width,
        .12 * size.height,
        .45 * size.width,
        .30 * size.height,
        .62 * size.width,
        .16 * size.height,
      )
      ..cubicTo(
        .75 * size.width,
        .06 * size.height,
        .9 * size.width,
        .14 * size.height,
        size.width,
        .08 * size.height,
      );
    canvas.drawPath(
      river,
      Paint()
        ..color = const Color(0xFF7DE3F0).withValues(alpha: .16 * streets)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..strokeCap = StrokeCap.round,
    );
    for (final (x1, y1, x2, y2, major) in _streets) {
      canvas.drawLine(
        at(Offset(x1, y1)),
        at(Offset(x2, y2)),
        Paint()
          ..color = Colors.white.withValues(
            alpha: (major ? .13 : .07) * streets,
          )
          ..strokeWidth = major ? 9 : 4
          ..strokeCap = StrokeCap.round,
      );
    }

    final path = Path()..moveTo(at(_route.first).dx, at(_route.first).dy);
    for (final point in _route.skip(1)) {
      path.lineTo(at(point).dx, at(point).dy);
    }
    final metric = path.computeMetrics().first;
    final pickup = at(_route.first), dropoff = at(_route.last);

    // Pickup: appears, then pulses while the route is found.
    final pickupIn = _phase(t, .08, .22, Curves.easeOutBack);
    for (final shift in [0.0, .5]) {
      final pulse = ((_phase(t, .08, .5, Curves.linear) * 2 + shift) % 1);
      if (t > .08 && t < .5) {
        canvas.drawCircle(
          pickup,
          9 + 22 * pulse,
          Paint()..color = _mint.withValues(alpha: .45 * (1 - pulse)),
        );
      }
    }

    // The route traces itself from pickup to drop-off.
    final drawn = _phase(t, .22, .58);
    if (drawn > 0) {
      final part = metric.extractPath(0, metric.length * drawn);
      Paint line(Color color, double width) => Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      // A soft glow, then the road and its bright centre line.
      canvas.drawPath(
        part,
        line(_mint.withValues(alpha: .5), 16)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
      canvas.drawPath(part, line(const Color(0xFF10B981), 9));
      canvas.drawPath(part, line(const Color(0xFFD1FAE5), 4));
    }

    _dot(canvas, pickup, 8 * pickupIn, const Color(0xFF10B981));
    final dropoffIn = _phase(t, .5, .62, Curves.easeOutBack);
    if (dropoffIn > 0) {
      final pin = Rect.fromCenter(
        center: dropoff,
        width: 16 * dropoffIn,
        height: 16 * dropoffIn,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(pin.inflate(3), const Radius.circular(6)),
        Paint()..color = Colors.white,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(pin, const Radius.circular(4)),
        Paint()..color = _heroBackground,
      );
    }

    // The car drives the route and pulls up just short of the drop-off,
    // so the pin stays visible.
    final driven = _phase(t, .55, .95);
    if (t >= .52) {
      final stop = math.max(0.0, metric.length - 24);
      final tangent = metric.getTangentForOffset(stop * driven)!;
      _car(canvas, tangent.position, tangent.angle, _phase(t, .52, .58));
    }
    final arrived = _phase(t, .93, 1, Curves.linear);
    if (arrived > 0 && arrived < 1) {
      canvas.drawCircle(
        dropoff,
        12 + 22 * arrived,
        Paint()..color = Colors.white.withValues(alpha: .35 * (1 - arrived)),
      );
    }
  }

  void _dot(Canvas canvas, Offset center, double radius, Color color) {
    if (radius <= 0) return;
    canvas.drawCircle(center, radius + 3, Paint()..color = Colors.white);
    canvas.drawCircle(center, radius, Paint()..color = color);
  }

  void _car(Canvas canvas, Offset center, double angle, double opacity) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    // Tangent angles grow clockwise from the x axis; the car points up.
    canvas.rotate(-angle + math.pi / 2);
    final body = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: 14, height: 24),
      const Radius.circular(5),
    );
    canvas.drawRRect(
      body.shift(const Offset(0, 2)),
      Paint()
        ..color = Colors.black.withValues(alpha: .35 * opacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawRRect(
      body,
      Paint()..color = Colors.white.withValues(alpha: opacity),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-5, -8, 10, 5),
        const Radius.circular(2),
      ),
      Paint()..color = _heroBackground.withValues(alpha: opacity),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TripPainter old) => old.trip != trip;
}

const _mint = Color(0xFF34D399);

/// A deep green field lit by a few large, soft lights that drift on slow
/// looping paths, so the colours keep shifting without ever jumping.
class _AuroraPainter extends CustomPainter {
  _AuroraPainter(this.flow) : super(repaint: flow);
  final Animation<double> flow;

  // (x, y, radius, colour, horizontal and vertical turns per loop, phase).
  static const _lights = [
    (.12, .18, .58, Color(0xE610B981), 1, 1, 0.0),
    (.92, .12, .52, Color(0xCC06B6D4), 1, 2, 1.7),
    (.78, .92, .62, Color(0xB34ADE80), 2, 1, 3.1),
    (.04, .96, .48, Color(0x9914B8A6), 1, 1, 4.4),
    (.52, .52, .34, Color(0x6634D399), 2, 1, 2.3),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF02221A), _heroBackground],
        ).createShader(rect),
    );
    final angle = flow.value * 2 * math.pi;
    final side = math.max(size.width, size.height);
    for (final (x, y, r, color, kx, ky, phase) in _lights) {
      final center = Offset(
        (x + .22 * math.sin(angle * kx + phase)) * size.width,
        (y + .18 * math.cos(angle * ky + phase)) * size.height,
      );
      final radius = r * side * (1 + .08 * math.sin(angle + phase));
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }
  }

  @override
  bool shouldRepaint(_AuroraPainter old) => old.flow != flow;
}
