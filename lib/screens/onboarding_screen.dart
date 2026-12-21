import 'package:flutter/material.dart';
import '../models/user_profile.dart';
import '../services/interest_matcher.dart';
import '../services/profile_storage.dart';
import '../theme/app_theme.dart';
import '../widgets/interest_picker.dart';
import '../widgets/press_button.dart';
import 'streak_intro_screen.dart';

class OnboardingScreen extends StatefulWidget {
  final VoidCallback onComplete;
  const OnboardingScreen({super.key, required this.onComplete});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

enum _Step { name, confirm, interests, done }

class _OnboardingScreenState extends State<OnboardingScreen>
    with TickerProviderStateMixin {
  _Step _step = _Step.name;
  final _nameController = TextEditingController();
  final Set<String> _selectedInterests = {};
  final _storage = ProfileStorage();
  bool _isAdvancing = false;
  bool _isFinishing = false;

  late AnimationController _fadeCtrl;
  late Animation<double> _opacity;
  late Animation<Offset> _slide;
  late AnimationController _checkCtrl;

  @override
  void initState() {
    super.initState();

    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    );
    _opacity = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeInOut);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.025),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeInOut));

    _checkCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    _fadeCtrl.forward();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _fadeCtrl.dispose();
    _checkCtrl.dispose();
    super.dispose();
  }

  Future<void> _transitionTo(_Step next) async {
    await _fadeCtrl.reverse();
    if (!mounted) return;

    if (next != _Step.confirm) _checkCtrl.reset();

    setState(() => _step = next);

    if (next == _Step.confirm) {
      await _fadeCtrl.forward();
      if (!mounted) return;
      await Future.delayed(const Duration(milliseconds: 250));
      if (!mounted) return;
      await _checkCtrl.forward();
      if (!mounted) return;
      await Future.delayed(const Duration(milliseconds: 1500));
      if (mounted) _transitionTo(_Step.interests);
      return;
    }

    await _fadeCtrl.forward();
  }

  Future<void> _onNameNext() async {
    if (_nameController.text.trim().isEmpty || _isAdvancing || _step != _Step.name) return;
    _isAdvancing = true;
    try {
      await _transitionTo(_Step.confirm);
    } finally {
      _isAdvancing = false;
    }
  }

  void _toggleInterest(String label) {
    setState(() {
      _selectedInterests.contains(label)
          ? _selectedInterests.remove(label)
          : _selectedInterests.add(label);
    });
  }

  Future<void> _finish() async {
    if (_selectedInterests.isEmpty || _isFinishing) return;
    setState(() => _isFinishing = true);
    try {
      await _finishOnce();
    } finally {
      if (mounted) setState(() => _isFinishing = false);
    }
  }

  Future<void> _finishOnce() async {
    await _fadeCtrl.reverse();
    if (!mounted) return;

    final interests = _selectedInterests.toList();
    final matchedSubjects = InterestMatcher.subjectsForSelections(interests);

    try {
      await _storage.save(UserProfile(
        name: _nameController.text.trim(),
        interests: interests,
        matchedSubjects: matchedSubjects,
      ));
    } catch (_) {
      if (!mounted) return;
      _fadeCtrl.forward();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save your profile. Please try again.')),
      );
      return;
    }

    if (!mounted) return;

    await Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 550),
        reverseTransitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (context, animation, secondaryAnimation) => StreakIntroScreen(
          onContinue: () => Navigator.of(context).pop(),
        ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final isPopping = animation.status == AnimationStatus.reverse;
          final begin =
              isPopping ? const Offset(-1.0, 0.0) : const Offset(1.0, 0.0);
          final tween = Tween(begin: begin, end: Offset.zero)
              .chain(CurveTween(curve: Curves.easeInOut));

          return SlideTransition(
            position: animation.drive(tween),
            child: child,
          );
        },
      ),
    );

    if (!mounted) return;
    setState(() => _step = _Step.done);
    await _fadeCtrl.forward(from: 0);
    if (!mounted) return;
    await Future.delayed(const Duration(milliseconds: 1400));
    if (!mounted) return;
    widget.onComplete();
  }

  Widget _envelope({required Widget child}) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: child,
      ),
    );
  }

  // ─── Step: enter name ─────────────────────────────────────────────────────

  Widget _nameStep() => _envelope(
        child: Column(
          key: const ValueKey('name'),
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _Headline('What should\nwe call you?'),
            const SizedBox(height: 36),
            TextField(
              controller: _nameController,
              autofocus: true,
              style: TextStyle(
                fontSize: 22,
                color: AppPalette.of(context).textPrimary,
                letterSpacing: -0.3,
              ),
              decoration: InputDecoration(
                hintText: 'Your name',
                hintStyle: TextStyle(
                  fontSize: 22,
                  color: AppPalette.of(context).textTertiary,
                  letterSpacing: -0.3,
                ),
                border: UnderlineInputBorder(
                  borderSide:
                      BorderSide(color: AppPalette.of(context).border, width: 1),
                ),
                focusedBorder: UnderlineInputBorder(
                  borderSide: BorderSide(
                      color: AppPalette.of(context).textPrimary, width: 1),
                ),
                enabledBorder: UnderlineInputBorder(
                  borderSide:
                      BorderSide(color: AppPalette.of(context).border, width: 1),
                ),
              ),
              onSubmitted: (_) => _onNameNext(),
            ),
            const SizedBox(height: 40),
            _PrimaryButton(label: 'Continue', onPressed: _onNameNext),
          ],
        ),
      );

  // ─── Step: name confirmed ─────────────────────────────────────────────────

  Widget _confirmStep() {
    final textTheme = Theme.of(context).textTheme;
    final palette = AppPalette.of(context);

    return _envelope(
      child: Column(
        key: const ValueKey('confirm'),
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          AnimatedBuilder(
            animation: _checkCtrl,
            builder: (context, _) => CustomPaint(
              size: const Size(60, 60),
              painter: _CheckPainter(_checkCtrl.value, palette.textPrimary),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Nice to meet you,\n${_nameController.text.trim()}.',
            textAlign: TextAlign.center,
            style: (textTheme.headlineSmall ?? const TextStyle()).copyWith(
              fontSize: 24,
              fontWeight: FontWeight.w600,
              color: palette.textPrimary,
              height: 1.35,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
    );
  }

  // ─── Step: pick interests ─────────────────────────────────────────────────

  Widget _interestsStep() {
    final palette = AppPalette.of(context);
    final textTheme = Theme.of(context).textTheme;

    return _envelope(
      child: Column(
        key: const ValueKey('interests'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 28),
          const _Headline('What do you\nlike to read about?'),
          const SizedBox(height: 10),
          Text(
            'Pick as many as you like.',
            style: (textTheme.bodyMedium ?? const TextStyle()).copyWith(
              fontSize: 15,
              height: 1.45,
              color: palette.textSecondary,
            ),
          ),
          const SizedBox(height: 20),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: InterestPicker(
                selectedLabels: _selectedInterests,
                onToggle: _toggleInterest,
              ),
            ),
          ),
          const SizedBox(height: 20),
          _PrimaryButton(
            label: 'Get Started',
            onPressed: _selectedInterests.isEmpty || _isFinishing ? null : _finish,
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // ─── Step: done ───────────────────────────────────────────────────────────

  Widget _doneStep() => _envelope(
        child: const Column(
          key: ValueKey('done'),
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Headline('Your daily\nthesis awaits.'),
          ],
        ),
      );

  // ─── Root ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final Widget body = switch (_step) {
      _Step.name => _nameStep(),
      _Step.confirm => _confirmStep(),
      _Step.interests => _interestsStep(),
      _Step.done => _doneStep(),
    };

    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: body,
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Shared Small Components ────────────────────────────────────────────────

class _Headline extends StatelessWidget {
  final String text;
  const _Headline(this.text);

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Text(
      text,
      style: (textTheme.headlineMedium ?? const TextStyle()).copyWith(
        fontSize: 32,
        fontWeight: FontWeight.w600,
        color: AppPalette.of(context).textPrimary,
        height: 1.2,
        letterSpacing: -0.5,
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  const _PrimaryButton({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null;
    final palette = AppPalette.of(context);
    return PressButton(
      onPressed: onPressed,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
        width: double.infinity,
        height: 52,
        decoration: BoxDecoration(
          color: disabled
              ? palette.buttonPrimary.withValues(alpha: 0.15)
              : palette.buttonPrimary,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: palette.buttonPrimaryText
                  .withValues(alpha: disabled ? 0.35 : 1.0),
              letterSpacing: 0.2,
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Checkmark painter ────────────────────────────────────────────────────────

class _CheckPainter extends CustomPainter {
  final double progress;
  final Color color;
  _CheckPainter(this.progress, this.color);

  static const _circleFraction = 0.6;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 2;

    final circleP = (progress / _circleFraction).clamp(0.0, 1.0);
    if (circleP > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -1.5708,
        6.28319 * circleP,
        false,
        paint,
      );
    }

    final checkP =
        ((progress - _circleFraction) / (1 - _circleFraction)).clamp(0.0, 1.0);
    if (checkP > 0) {
      final path = Path()
        ..moveTo(size.width * 0.32, size.height * 0.50)
        ..lineTo(size.width * 0.45, size.height * 0.62)
        ..lineTo(size.width * 0.68, size.height * 0.38);

      final metric = path.computeMetrics().first;
      canvas.drawPath(
        metric.extractPath(0, metric.length * checkP),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_CheckPainter old) =>
      old.progress != progress || old.color != color;
}
