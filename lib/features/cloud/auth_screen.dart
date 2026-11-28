import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/flow_motion_ext.dart';
import 'cloud_controller.dart';

/// Shows the sign-in page until the user is signed in, then the app.
///
/// Flow stays offline-first: a saved sign-in is restored from the device, so
/// an already signed-in user is never blocked when there is no connection.
class AuthGate extends ConsumerStatefulWidget {
  final Widget child;
  const AuthGate({super.key, required this.child});

  @override
  ConsumerState<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends ConsumerState<AuthGate> {
  bool _skipped = false;

  @override
  Widget build(BuildContext context) {
    // Signing in clears an earlier "continue without an account", so signing
    // out later brings the login page back.
    ref.listen<bool>(cloudProvider.select((s) => s.signedIn), (prev, next) {
      if (next) _skipped = false;
    });

    final ready = ref.watch(cloudProvider.select((s) => s.ready));
    final signedIn = ref.watch(cloudProvider.select((s) => s.signedIn));
    final configured = ref.watch(cloudProvider.select((s) => s.configured));
    final Widget page;
    if (!ready) {
      page = const _Splash(key: ValueKey('splash'));
    } else if (signedIn || _skipped || !configured) {
      page = KeyedSubtree(key: const ValueKey('app'), child: widget.child);
    } else {
      page = AuthScreen(
        key: const ValueKey('auth'),
        onSkip: () => setState(() => _skipped = true),
      );
    }
    return AnimatedSwitcher(
      duration: FlowMotion.slow,
      switchInCurve: FlowMotion.curve,
      child: page,
    );
  }
}

// ---------------------------------------------------------------------------
// Palette for the always-dark "IDE" brand surface
// ---------------------------------------------------------------------------

class _Ink {
  static const bg = Color(0xFF090B11);
  static const text = Color(0xFFE7EAF3);
  static const muted = Color(0xFF8A92A6);
  static const faint = Color(0xFF5B6276);
  static const blue = Color(0xFF60A5FA);

  /// Brighter brand gradient that reads well on the dark surface.
  static const glowGradient = LinearGradient(colors: [blue, Color(0xFF2563EB)]);
}

const String _mono = 'JetBrainsMono';

TextStyle _monoStyle(double size, {Color color = _Ink.text, FontWeight weight = FontWeight.w400, double? height}) =>
    TextStyle(fontFamily: _mono, fontSize: size, color: color, fontWeight: weight, height: height, letterSpacing: 0);

// ---------------------------------------------------------------------------
// Splash
// ---------------------------------------------------------------------------

class _Splash extends StatelessWidget {
  const _Splash({super.key});

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations;
    const logo = _LogoTile(size: 72);
    return Scaffold(
      backgroundColor: context.isDarkMode ? FlowColors.darkCanvas : FlowColors.lightCanvas,
      body: Center(
        child: reduce
            ? logo
            : logo.animate(onPlay: (c) => c.repeat(reverse: true)).scale(
                  begin: const Offset(0.94, 0.94),
                  end: const Offset(1.04, 1.04),
                  duration: 900.ms,
                  curve: Curves.easeInOut,
                ),
      ),
    );
  }
}

class _LogoTile extends StatelessWidget {
  final double size;
  const _LogoTile({required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: [
          BoxShadow(
            color: FlowColors.brand.withValues(alpha: 0.45),
            blurRadius: size * 0.5,
            offset: Offset(0, size * 0.16),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.28),
        child: Image.asset('assets/logo.png', fit: BoxFit.cover),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Auth screen
// ---------------------------------------------------------------------------

class AuthScreen extends HookConsumerWidget {
  final VoidCallback? onSkip;
  const AuthScreen({super.key, this.onSkip});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final canvas = context.isDarkMode ? FlowColors.darkCanvas : FlowColors.lightCanvas;
    final dots = context.isDarkMode ? const Color(0x0DFFFFFF) : const Color(0x12000000);

    return Scaffold(
      // Own canvas, so the page looks right even before the app backdrop loads.
      backgroundColor: canvas,
      resizeToAvoidBottomInset: true,
      body: wide
          ? Row(
              children: [
                const Expanded(flex: 11, child: _BrandPanel()),
                Expanded(
                  flex: 10,
                  child: CustomPaint(
                    painter: _DotGridPainter(color: dots),
                    child: SafeArea(
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 32),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 452),
                            child: _FormCard(child: _AuthForm(onSkip: onSkip)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            )
          : SingleChildScrollView(
              child: Column(
                children: [
                  const _MobileHeader(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 26, 22, 32),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: _AuthForm(onSkip: onSkip),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Elevated surface around the form on wide screens.
class _FormCard extends StatelessWidget {
  final Widget child;
  const _FormCard({required this.child});

  @override
  Widget build(BuildContext context) {
    final dark = context.isDarkMode;
    return Container(
      padding: const EdgeInsets.fromLTRB(34, 30, 34, 26),
      decoration: BoxDecoration(
        color: context.flowSurface,
        borderRadius: BorderRadius.circular(FlowRadius.xl),
        border: Border.all(color: context.flowOutline),
        boxShadow: [
          BoxShadow(
            color: (dark ? Colors.black : const Color(0xFF1E2A4A)).withValues(alpha: dark ? 0.45 : 0.08),
            blurRadius: 48,
            offset: const Offset(0, 24),
          ),
        ],
      ),
      child: child,
    );
  }
}

// ---------------------------------------------------------------------------
// Background painting
// ---------------------------------------------------------------------------

class _DotGridPainter extends CustomPainter {
  final Color color;
  static const double gap = 22;
  const _DotGridPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    for (var y = gap / 2; y < size.height; y += gap) {
      for (var x = gap / 2; x < size.width; x += gap) {
        canvas.drawCircle(Offset(x, y), 0.9, p);
      }
    }
  }

  @override
  bool shouldRepaint(_DotGridPainter old) => old.color != color;
}

class _Glow extends StatelessWidget {
  final double size;
  final Color color;
  final double opacity;
  const _Glow(this.size, this.color, this.opacity);

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [color.withValues(alpha: opacity), color.withValues(alpha: 0)],
            ),
          ),
        ),
      );
}

/// Dark IDE-like surface shared by the desktop panel and the phone header.
class _InkSurface extends StatelessWidget {
  final Widget child;
  final BorderRadius? radius;
  const _InkSurface({required this.child, this.radius});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: radius ?? BorderRadius.zero,
      child: Container(
        width: double.infinity,
        color: _Ink.bg,
        child: Stack(
          children: [
            const Positioned.fill(child: CustomPaint(painter: _DotGridPainter(color: Color(0x10FFFFFF)))),
            const Positioned(top: -220, right: -160, child: _Glow(560, FlowColors.violet, 0.30)),
            const Positioned(bottom: -260, left: -200, child: _Glow(620, FlowColors.brand, 0.32)),
            child,
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Brand pieces
// ---------------------------------------------------------------------------

class _Wordmark extends StatelessWidget {
  final double logo;
  const _Wordmark({this.logo = 40});

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      _LogoTile(size: logo),
      const SizedBox(width: 12),
      Text(
        'FLOW',
        style: TextStyle(
          fontFamily: 'Inter',
          color: _Ink.text,
          fontSize: logo * 0.55,
          fontWeight: FontWeight.w800,
          letterSpacing: logo * 0.09,
        ),
      ),
    ]);
  }
}

class _Headline extends StatelessWidget {
  final double size;
  const _Headline({required this.size});

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(
      fontFamily: 'Inter',
      fontSize: size,
      height: 1.04,
      fontWeight: FontWeight.w800,
      letterSpacing: -size * 0.035,
      color: _Ink.text,
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('The to-do app', style: base),
      ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => _Ink.glowGradient.createShader(r),
        child: Text('for engineers.', style: base.copyWith(color: Colors.white)),
      ),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Contribution-style activity graph
// ---------------------------------------------------------------------------

class _ActivityGraph extends StatelessWidget {
  static const int weeks = 30;
  const _ActivityGraph();

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text('activity', style: _monoStyle(11, color: _Ink.muted, weight: FontWeight.w500)),
        Text('  ·  tasks + commits + problems, last $weeks weeks', style: _monoStyle(11, color: _Ink.faint)),
        const Spacer(),
        Text('less ', style: _monoStyle(10, color: _Ink.faint)),
        for (final c in _HeatPainter.levels) ...[
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(width: 3),
        ],
        Text(' more', style: _monoStyle(10, color: _Ink.faint)),
      ]),
      const SizedBox(height: 10),
      LayoutBuilder(builder: (context, c) {
        const rows = 7;
        const gap = 3.0;
        final cell = ((c.maxWidth - (weeks - 1) * gap) / weeks).clamp(4.0, 13.0);
        return SizedBox(
          width: c.maxWidth,
          height: rows * cell + (rows - 1) * gap,
          child: CustomPaint(painter: _HeatPainter(weeks: weeks, cell: cell, gap: gap)),
        );
      }),
    ]);
  }
}

class _HeatPainter extends CustomPainter {
  final int weeks;
  final double cell;
  final double gap;
  const _HeatPainter({required this.weeks, required this.cell, required this.gap});

  static const levels = [
    Color(0x12FFFFFF),
    Color(0xFF1E3A8A),
    Color(0xFF2563EB),
    Color(0xFF6366F1),
    Color(0xFFA78BFA),
  ];

  /// Deterministic, believable pattern: busier towards the present, quieter
  /// on weekends, with a few streaks.
  int _level(int week, int day) {
    final h = (week * 7919 + day * 104729 + week * day * 31) % 101;
    final recency = week / weeks;
    final weekend = day == 0 || day == 6;
    var score = h / 101 + recency * 0.45 - (weekend ? 0.35 : 0);
    if (week % 9 == 4) score -= 0.4; // a quiet week
    if (score < 0.62) return 0;
    if (score < 0.8) return 1;
    if (score < 0.95) return 2;
    if (score < 1.1) return 3;
    return 4;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint();
    final r = Radius.circular(cell * 0.24);
    for (var w = 0; w < weeks; w++) {
      for (var d = 0; d < 7; d++) {
        p.color = levels[_level(w, d)];
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * (cell + gap), d * (cell + gap), cell, cell), r),
          p,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_HeatPainter old) => old.cell != cell || old.weeks != weeks;
}

// ---------------------------------------------------------------------------
// Desktop brand panel / phone header
// ---------------------------------------------------------------------------

class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    return _InkSurface(
      child: SafeArea(
        child: LayoutBuilder(builder: (context, c) {
          final showGraph = c.maxHeight >= 560;
          return Padding(
            padding: const EdgeInsets.fromLTRB(56, 40, 56, 48),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _Wordmark().flowEntrance(0),
                const Spacer(),
                const _Headline(size: 56).flowEntrance(1),
                if (showGraph) ...[
                  const SizedBox(height: 44),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: const _ActivityGraph(),
                  ).flowEntrance(2),
                ],
                const Spacer(),
              ],
            ),
          );
        }),
      ),
    );
  }
}

class _MobileHeader extends StatelessWidget {
  const _MobileHeader();

  @override
  Widget build(BuildContext context) {
    return const _InkSurface(
      radius: BorderRadius.vertical(bottom: Radius.circular(32)),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(22, 22, 22, 34),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Wordmark(logo: 34),
              SizedBox(height: 34),
              _Headline(size: 36),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Form
// ---------------------------------------------------------------------------

class _AuthForm extends HookConsumerWidget {
  final VoidCallback? onSkip;
  const _AuthForm({this.onSkip});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cloud = ref.watch(cloudProvider);
    final ctl = ref.read(cloudProvider.notifier);

    final signUp = useState(false);
    final email = useTextEditingController();
    final password = useTextEditingController();
    final confirm = useTextEditingController();
    final hidden = useState(true);
    final localError = useState<String?>(null);
    useListenable(password); // live strength meter

    final busy = cloud.busy;
    final error = localError.value ?? (cloud.messageIsError ? cloud.message : null);
    final info = !cloud.messageIsError && localError.value == null ? cloud.message : null;

    Future<void> submit() async {
      if (busy) return;
      localError.value = null;
      if (signUp.value && password.text != confirm.text) {
        ctl.clearMessage();
        localError.value = 'The two passwords do not match.';
        return;
      }
      if (signUp.value) {
        await ctl.signUp(email.text, password.text);
      } else {
        await ctl.signIn(email.text, password.text);
      }
      if (ref.read(cloudProvider).signedIn) TextInput.finishAutofillContext();
    }

    void setMode(bool up) {
      if (signUp.value == up) return;
      signUp.value = up;
      localError.value = null;
      ctl.clearMessage();
    }

    final dark = context.isDarkMode;
    final fill = dark ? FlowColors.darkSurfaceAlt : FlowColors.lightSurfaceAlt;
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(FlowRadius.sm + 2),
          borderSide: BorderSide(color: c, width: w),
        );

    Widget field({
      required TextEditingController controller,
      required String label,
      required IconData icon,
      bool obscure = false,
      Widget? suffix,
      TextInputType? type,
      Iterable<String>? hints,
      TextInputAction action = TextInputAction.next,
      VoidCallback? onSubmit,
    }) {
      return TextField(
        controller: controller,
        obscureText: obscure,
        keyboardType: type,
        autocorrect: false,
        enableSuggestions: false,
        autofillHints: hints,
        textInputAction: action,
        onSubmitted: onSubmit == null ? null : (_) => onSubmit(),
        style: TextStyle(fontFamily: 'Inter', fontSize: 15, color: context.flowText),
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: fill,
          prefixIcon: Icon(icon, size: 19),
          suffixIcon: suffix,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          border: border(Colors.transparent),
          enabledBorder: border(context.flowOutline),
          focusedBorder: border(FlowColors.brandSoft, 1.6),
        ),
      );
    }

    final eye = IconButton(
      tooltip: hidden.value ? 'Show password' : 'Hide password',
      icon: Icon(hidden.value ? Icons.visibility_rounded : Icons.visibility_off_rounded, size: 19),
      onPressed: () => hidden.value = !hidden.value,
    );

    final titleStyle = TextStyle(
      fontFamily: 'Inter',
      fontSize: 28,
      height: 1.15,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.7,
      color: context.flowText,
    );

    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ModeTabs(signUp: signUp.value, onChanged: setMode),
          const SizedBox(height: 26),
          AnimatedSwitcher(
            duration: FlowMotion.base,
            // Left-align during the cross-fade (the default centres the child).
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topLeft,
              children: [...previous, if (current != null) current],
            ),
            child: Column(
              key: ValueKey(signUp.value),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(signUp.value ? 'Create your account' : 'Sign in to Flow', style: titleStyle),
                const SizedBox(height: 6),
                Text(
                  signUp.value
                      ? 'One account. Every device. Zero lost tasks.'
                      : 'Pick up right where you left off.',
                  style: TextStyle(fontFamily: 'Inter', fontSize: 14.5, height: 1.4, color: context.flowMuted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          field(
            controller: email,
            label: 'Email',
            icon: Icons.alternate_email_rounded,
            type: TextInputType.emailAddress,
            hints: const [AutofillHints.email],
          ),
          const SizedBox(height: 12),
          field(
            controller: password,
            label: 'Password',
            icon: Icons.key_rounded,
            obscure: hidden.value,
            suffix: eye,
            hints: [signUp.value ? AutofillHints.newPassword : AutofillHints.password],
            action: signUp.value ? TextInputAction.next : TextInputAction.done,
            onSubmit: signUp.value ? null : submit,
          ),
          AnimatedSize(
            duration: FlowMotion.base,
            curve: FlowMotion.curve,
            alignment: Alignment.topCenter,
            child: signUp.value
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const SizedBox(height: 10),
                    _StrengthMeter(password: password.text),
                    const SizedBox(height: 12),
                    field(
                      controller: confirm,
                      label: 'Confirm password',
                      icon: Icons.verified_user_outlined,
                      obscure: hidden.value,
                      hints: const [AutofillHints.newPassword],
                      action: TextInputAction.done,
                      onSubmit: submit,
                    ),
                  ])
                : const SizedBox(width: double.infinity),
          ),
          AnimatedSize(
            duration: FlowMotion.base,
            curve: FlowMotion.curve,
            alignment: Alignment.topCenter,
            child: (error != null || info != null)
                ? Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: _Notice(text: (error ?? info)!, isError: error != null),
                  )
                : const SizedBox(width: double.infinity),
          ),
          const SizedBox(height: 20),
          _GradientButton(
            label: signUp.value ? 'Create account' : 'Sign in',
            loading: busy,
            onPressed: busy ? null : submit,
          ),
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(
              signUp.value ? 'Already have an account?' : 'New to Flow?',
              style: TextStyle(fontFamily: 'Inter', fontSize: 13.5, color: context.flowMuted),
            ),
            TextButton(
              onPressed: () => setMode(!signUp.value),
              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
              child: Text(signUp.value ? 'Sign in' : 'Create an account',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ]),
          Divider(height: 22, color: context.flowOutline),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.lock_rounded, size: 12.5, color: context.flowMuted),
            const SizedBox(width: 6),
            Flexible(
              child: Text('Private to your account. Works offline.',
                  style: TextStyle(fontFamily: 'Inter', fontSize: 12, color: context.flowMuted)),
            ),
          ]),
          if (onSkip != null)
            Center(
              child: TextButton(
                onPressed: onSkip,
                child: Text('Continue without an account',
                    style: TextStyle(fontSize: 12.5, color: context.flowMuted, fontWeight: FontWeight.w500)),
              ),
            ),
        ],
      ).flowEntrance(2),
    );
  }
}

// ---------------------------------------------------------------------------
// Small pieces
// ---------------------------------------------------------------------------

class _ModeTabs extends StatelessWidget {
  final bool signUp;
  final ValueChanged<bool> onChanged;
  const _ModeTabs({required this.signUp, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget tab(String label, bool up) {
      final selected = signUp == up;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onChanged(up),
          child: Center(
            child: AnimatedDefaultTextStyle(
              duration: FlowMotion.base,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: selected ? context.flowText : context.flowMuted,
              ),
              child: Text(label),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.flowSurfaceAlt,
        borderRadius: BorderRadius.circular(FlowRadius.md),
        border: Border.all(color: context.flowOutline),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: FlowMotion.slow,
            curve: FlowMotion.curve,
            alignment: signUp ? Alignment.centerRight : Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1,
              child: Container(
                decoration: BoxDecoration(
                  color: context.flowSurface,
                  borderRadius: BorderRadius.circular(FlowRadius.sm),
                  boxShadow: context.isDarkMode ? null : context.flowShadow,
                  border: context.isDarkMode ? Border.all(color: context.flowOutline) : null,
                ),
              ),
            ),
          ),
          Row(children: [tab('Sign in', false), tab('Create account', true)]),
        ],
      ),
    );
  }
}

class _StrengthMeter extends StatelessWidget {
  final String password;
  const _StrengthMeter({required this.password});

  @override
  Widget build(BuildContext context) {
    var score = 0;
    if (password.length >= 8) score++;
    if (RegExp(r'[a-z]').hasMatch(password) && RegExp(r'[A-Z]').hasMatch(password)) score++;
    if (RegExp(r'\d').hasMatch(password)) score++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(password)) score++;
    if (password.isEmpty) score = 0;

    const labels = ['min 6 chars', 'weak', 'okay', 'good', 'strong'];
    final colors = [context.flowOutline, FlowColors.danger, FlowColors.warning, FlowColors.brandSoft, FlowColors.success];
    final color = colors[score];

    return Row(children: [
      for (var i = 0; i < 4; i++) ...[
        Expanded(
          child: AnimatedContainer(
            duration: FlowMotion.base,
            height: 4,
            decoration: BoxDecoration(
              color: i < score ? color : context.flowOutline,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
        if (i < 3) const SizedBox(width: 5),
      ],
      const SizedBox(width: 12),
      Text(labels[score],
          style: _monoStyle(11, weight: FontWeight.w500, color: score == 0 ? context.flowMuted : color)),
    ]);
  }
}

class _Notice extends StatelessWidget {
  final String text;
  final bool isError;
  const _Notice({required this.text, required this.isError});

  @override
  Widget build(BuildContext context) {
    final color = isError ? FlowColors.danger : FlowColors.success;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: context.isDarkMode ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(FlowRadius.sm),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(isError ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded, size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text,
              style: TextStyle(
                  fontFamily: 'Inter', fontSize: 13, height: 1.4, fontWeight: FontWeight.w500, color: color)),
        ),
      ]),
    ).animate(key: ValueKey(text)).fadeIn(duration: FlowMotion.base).slideY(begin: -0.1, end: 0);
  }
}

class _GradientButton extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback? onPressed;
  const _GradientButton({required this.label, required this.loading, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(FlowRadius.sm + 2);
    return AnimatedOpacity(
      duration: FlowMotion.base,
      opacity: onPressed == null && !loading ? 0.55 : 1,
      child: Container(
        // The glow lives outside the Material so it is never clipped.
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: FlowColors.brand.withValues(alpha: 0.30),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: Ink(
            decoration: BoxDecoration(gradient: FlowColors.brandGradient, borderRadius: radius),
            child: InkWell(
              borderRadius: radius,
              onTap: onPressed,
              child: SizedBox(
                height: 52,
                child: Center(
                  child: AnimatedSwitcher(
                    duration: FlowMotion.fast,
                    child: loading
                        ? const SizedBox(
                            key: ValueKey('spin'),
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                          )
                        : Row(
                            key: const ValueKey('label'),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(label,
                                  style: const TextStyle(
                                      fontFamily: 'Inter',
                                      color: Colors.white,
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.1)),
                              const SizedBox(width: 8),
                              const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 18),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
