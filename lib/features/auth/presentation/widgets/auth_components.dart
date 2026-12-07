import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/shared/widgets/common/pivote_context_menu.dart';
import 'package:pivote/shared/widgets/common/pivote_loader.dart';

// ─── Paleta de Auth adaptada fielmente al tema de Pivote (Oscuro / Claro) ────
class AuthPalette {
  final bool isDark;
  final Color outerBg;
  final Color cardBg;
  final Color heroBg;
  final Color heroCircle1;
  final Color heroCircle2;
  final Color fieldBg;
  final Color ink;
  final Color inkInverse;
  final Color ink2;
  final Color ink3;
  final Color separator;
  final Color linkUnderline;
  final Color invalidRing;
  final Color cardBorder;

  const AuthPalette({
    required this.isDark,
    required this.outerBg,
    required this.cardBg,
    required this.heroBg,
    required this.heroCircle1,
    required this.heroCircle2,
    required this.fieldBg,
    required this.ink,
    required this.inkInverse,
    required this.ink2,
    required this.ink3,
    required this.separator,
    required this.linkUnderline,
    required this.invalidRing,
    required this.cardBorder,
  });

  factory AuthPalette.of(BuildContext context) {
    final isDark = AppTheme.isDark(context);

    if (isDark) {
      return AuthPalette(
        isDark: true,
        outerBg: AppColors.darkBg, // #0A0C10
        cardBg: AppColors.darkBg1, // #11141C
        heroBg: AppColors.darkBg4, // #282F42
        heroCircle1: AppColors.darkBg3, // #1F2433
        heroCircle2: Colors.white.withValues(alpha: 0.08),
        fieldBg: AppColors.darkBg3, // #1F2433
        ink: Colors.white,
        inkInverse: AppColors.darkBg,
        ink2: Colors.white.withValues(alpha: 0.62),
        ink3: Colors.white.withValues(alpha: 0.46),
        separator: Colors.white.withValues(alpha: 0.08),
        linkUnderline: Colors.white.withValues(alpha: 0.40),
        invalidRing: Colors.white.withValues(alpha: 0.60),
        cardBorder: Colors.white.withValues(alpha: 0.08),
      );
    }

    return AuthPalette(
      isDark: false,
      outerBg: AppColors.lightBg,
      cardBg: AppColors.lightBg1,
      heroBg: AppColors.lightBg4,
      heroCircle1: AppColors.lightBg3,
      heroCircle2: Colors.white.withValues(alpha: 0.44),
      fieldBg: AppColors.lightBg2,
      ink: AppColors.lightText,
      inkInverse: Colors.white,
      ink2: AppColors.lightText.withValues(alpha: 0.64),
      ink3: AppColors.lightText.withValues(alpha: 0.46),
      separator: AppColors.lightText.withValues(alpha: 0.08),
      linkUnderline: AppColors.lightText.withValues(alpha: 0.35),
      invalidRing: AppColors.lightText.withValues(alpha: 0.56),
      cardBorder: AppColors.lightBorder,
    );
  }
}

enum AuthFieldShape { pill, left, right }

BorderRadius authFieldBorderRadius(AuthFieldShape shape) {
  switch (shape) {
    case AuthFieldShape.pill:
      return BorderRadius.circular(31);
    case AuthFieldShape.left:
      return const BorderRadius.only(
        topLeft: Radius.circular(31),
        bottomLeft: Radius.circular(31),
        topRight: Radius.circular(8),
        bottomRight: Radius.circular(8),
      );
    case AuthFieldShape.right:
      return const BorderRadius.only(
        topLeft: Radius.circular(8),
        bottomLeft: Radius.circular(8),
        topRight: Radius.circular(31),
        bottomRight: Radius.circular(31),
      );
  }
}

// ─── Textura de grano editorial ultraligera (rasterizada en RepaintBoundary) ──
class _AuthGrainOverlay extends StatelessWidget {
  final bool isDark;

  const _AuthGrainOverlay({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _AuthGrainPainter(isDark: isDark),
        ),
      ),
    );
  }
}

class _AuthGrainPainter extends CustomPainter {
  final bool isDark;

  _AuthGrainPainter({required this.isDark});

  static const double _tileSize = 140.0;
  static final List<_GrainDot> _dots = _generateDots();

  static List<_GrainDot> _generateDots() {
    final rng = math.Random(202607);
    final list = <_GrainDot>[];
    for (var i = 0; i < 220; i++) {
      list.add(
        _GrainDot(
          Offset(rng.nextDouble() * _tileSize, rng.nextDouble() * _tileSize),
          0.35 + rng.nextDouble() * 0.65,
        ),
      );
    }
    return list;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final baseColor = isDark ? Colors.white : Colors.black;
    final baseAlpha = isDark ? 0.045 : 0.03;

    final lightPaint = Paint()
      ..color = baseColor.withValues(alpha: baseAlpha)
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.square;

    final strongPaint = Paint()
      ..color = baseColor.withValues(alpha: baseAlpha * 1.65)
      ..strokeWidth = 1.15
      ..strokeCap = StrokeCap.square;

    final cols = (size.width / _tileSize).ceil();
    final rows = (size.height / _tileSize).ceil();

    final softBatch = <Offset>[];
    final strongBatch = <Offset>[];

    for (var r = 0; r < rows; r++) {
      final dy = r * _tileSize;
      for (var c = 0; c < cols; c++) {
        final dx = c * _tileSize;
        for (final dot in _dots) {
          final p = Offset(dx + dot.offset.dx, dy + dot.offset.dy);
          if (p.dx <= size.width && p.dy <= size.height) {
            if (dot.weight > 0.72) {
              strongBatch.add(p);
            } else {
              softBatch.add(p);
            }
          }
        }
      }
    }

    if (softBatch.isNotEmpty) {
      canvas.drawPoints(ui.PointMode.points, softBatch, lightPaint);
    }
    if (strongBatch.isNotEmpty) {
      canvas.drawPoints(ui.PointMode.points, strongBatch, strongPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _AuthGrainPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

class _GrainDot {
  final Offset offset;
  final double weight;
  const _GrainDot(this.offset, this.weight);
}

// ─── Controlador de sacudida sutil ante error ────────────────────────────────
class AuthShakeController {
  VoidCallback? _trigger;

  void shake() => _trigger?.call();
}

class AuthShakeWrapper extends StatefulWidget {
  final AuthShakeController controller;
  final Widget child;

  const AuthShakeWrapper({
    super.key,
    required this.controller,
    required this.child,
  });

  @override
  State<AuthShakeWrapper> createState() => _AuthShakeWrapperState();
}

class _AuthShakeWrapperState extends State<AuthShakeWrapper>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    widget.controller._trigger = _runShake;
  }

  @override
  void didUpdateWidget(covariant AuthShakeWrapper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller._trigger = null;
      widget.controller._trigger = _runShake;
    }
  }

  void _runShake() {
    if (!mounted) return;
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduceMotion) return;
    _anim.forward(from: 0.0);
  }

  @override
  void dispose() {
    if (widget.controller._trigger == _runShake) {
      widget.controller._trigger = null;
    }
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, child) {
        final t = _anim.value;
        final dx = math.sin(t * math.pi * 6) * (1.0 - t) * 7.5;
        return Transform.translate(
          offset: Offset(dx, 0),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

// ─── Entrada escalonada fluida ───────────────────────────────────────────────
class AuthStaggeredEntrance extends StatelessWidget {
  final Animation<double> parent;
  final double start;
  final double end;
  final Widget child;

  const AuthStaggeredEntrance({
    super.key,
    required this.parent,
    required this.start,
    required this.end,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduceMotion) return child;

    final curved = CurvedAnimation(
      parent: parent,
      curve: Interval(
        start.clamp(0.0, 1.0),
        end.clamp(0.0, 1.0),
        curve: AppAnimations.appleSpringEase,
      ),
    );
    final slide = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(curved);

    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: slide,
        child: child,
      ),
    );
  }
}

// ─── Stage Layout responsivo (full-bleed en móvil, tarjeta 54px en tablet) ───
class AuthStageLayout extends StatelessWidget {
  final String title;
  final List<Widget> sheetChildren;
  final VoidCallback? onBack;

  const AuthStageLayout({
    super.key,
    required this.title,
    required this.sheetChildren,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final media = MediaQuery.of(context);
    final topPadding = media.padding.top;
    final bottomPadding = media.padding.bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness:
            palette.isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness:
            palette.isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: palette.cardBg,
        systemNavigationBarIconBrightness:
            palette.isDark ? Brightness.light : Brightness.dark,
      ),
      child: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        behavior: HitTestBehavior.translucent,
        child: Scaffold(
          backgroundColor: palette.outerBg,
          resizeToAvoidBottomInset: true,
          body: LayoutBuilder(
            builder: (context, constraints) {
              final isCardMode = constraints.maxWidth > 480;
              final cardRadius = isCardMode ? 54.0 : 0.0;
              final sheetTopRadius = isCardMode ? 54.0 : 46.0;
              final effectiveTopPad = isCardMode ? 0.0 : topPadding;
              final isCompactHeight = constraints.maxHeight < 660;
              final heroBaseHeight = isCompactHeight ? 204.0 : 236.0;
              const overlap = 66.0;
              final heroTotalHeight = effectiveTopPad + heroBaseHeight;
              final sheetStartTop = heroTotalHeight - overlap;

              Widget cardBody = DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.cardBg,
                  borderRadius: BorderRadius.circular(cardRadius),
                  border: isCardMode
                      ? Border.all(color: palette.cardBorder, width: 1)
                      : null,
                  boxShadow: isCardMode
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: palette.isDark ? 0.55 : 0.12,
                            ),
                            blurRadius: 44,
                            spreadRadius: -10,
                            offset: const Offset(0, 18),
                          ),
                        ]
                      : null,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(cardRadius),
                  child: Stack(
                    children: [
                      // Hero con círculos geométricos detrás de la hoja
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: heroTotalHeight,
                        child: _AuthHeroHeader(
                          title: title,
                          topOffset: effectiveTopPad,
                          compact: isCompactHeight,
                          palette: palette,
                        ),
                      ),

                      // Hoja principal superpuesta (-66px)
                      Padding(
                        padding: EdgeInsets.only(top: sheetStartTop),
                        child: Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: palette.cardBg,
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(sheetTopRadius),
                            ),
                          ),
                          padding: EdgeInsets.fromLTRB(
                            28,
                            isCompactHeight ? 34 : 42,
                            28,
                            36 + (isCardMode ? 0.0 : bottomPadding),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.max,
                            children: sheetChildren,
                          ),
                        ),
                      ),

                      // Botón atrás flotante discreto cuando hay ruta previa
                      if (onBack != null)
                        Positioned(
                          top: effectiveTopPad + 12,
                          left: 16,
                          child: _AuthBackButton(
                            palette: palette,
                            onTap: onBack!,
                          ),
                        ),

                      // Textura de grano sutil sobre toda la tarjeta
                      Positioned.fill(
                        child: _AuthGrainOverlay(isDark: palette.isDark),
                      ),
                    ],
                  ),
                ),
              );

              if (isCardMode) {
                return SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: math.max(0.0, constraints.maxHeight - 48),
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 430),
                        child: IntrinsicHeight(child: cardBody),
                      ),
                    ),
                  ),
                );
              }

              return SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight,
                  ),
                  child: IntrinsicHeight(child: cardBody),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _AuthHeroHeader extends StatefulWidget {
  final String title;
  final double topOffset;
  final bool compact;
  final AuthPalette palette;

  const _AuthHeroHeader({
    required this.title,
    required this.topOffset,
    required this.compact,
    required this.palette,
  });

  @override
  State<_AuthHeroHeader> createState() => _AuthHeroHeaderState();
}

class _AuthHeroHeaderState extends State<_AuthHeroHeader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _floatCtrl;

  @override
  void initState() {
    super.initState();
    _floatCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 5200),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduce) {
      _floatCtrl.stop();
    } else if (!_floatCtrl.isAnimating) {
      _floatCtrl.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _floatCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topOffset = widget.topOffset;
    final titleTop = topOffset + (widget.compact ? 32.0 : 44.0);

    return ColoredBox(
      color: widget.palette.heroBg,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          AnimatedBuilder(
            animation: _floatCtrl,
            builder: (context, _) {
              final drift = (_floatCtrl.value - 0.5) * 8.0;
              return Stack(
                children: [
                  Positioned(
                    left: -84 + drift * 0.6,
                    top: topOffset + (widget.compact ? 74 : 96) - drift,
                    child: Container(
                      width: 210,
                      height: 210,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: widget.palette.heroCircle1,
                      ),
                    ),
                  ),
                  Positioned(
                    right: -70 - drift * 0.6,
                    top: topOffset + (widget.compact ? 124 : 150) + drift,
                    child: Container(
                      width: 190,
                      height: 190,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: widget.palette.heroCircle2,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          Positioned(
            top: titleTop,
            left: 24,
            right: 24,
            child: Text(
              widget.title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppFont.primary(
                fontSize: widget.compact ? 31 : 35,
                height: 1.18,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.35,
                color: widget.palette.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AuthBackButton extends StatefulWidget {
  final AuthPalette palette;
  final VoidCallback onTap;

  const _AuthBackButton({
    required this.palette,
    required this.onTap,
  });

  @override
  State<_AuthBackButton> createState() => _AuthBackButtonState();
}

class _AuthBackButtonState extends State<_AuthBackButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Volver',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: () {
          unawaited(HapticFeedback.lightImpact());
          widget.onTap();
        },
        child: AnimatedScale(
          scale: _pressed ? 0.91 : 1.0,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.palette.heroCircle1.withValues(alpha: 0.72),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: widget.palette.ink,
              size: 16,
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Mensaje de error / pista compacto y animado ─────────────────────────────
class AuthFieldHint extends StatelessWidget {
  final String? message;

  const AuthFieldHint({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final show = message != null && message!.trim().isNotEmpty;

    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topLeft,
      child: !show
          ? const SizedBox(width: double.infinity, height: 0)
          : Padding(
              padding: const EdgeInsets.only(left: 6, top: 6, right: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.error_outline_rounded,
                      size: 15,
                      color: palette.ink,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      message!,
                      style: AppFont.primary(
                        fontSize: 13.5,
                        height: 1.4,
                        fontWeight: FontWeight.w500,
                        color: palette.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

// ─── Input Pill base (62px, border-radius 31 / split-pill 8px) ──────────────
class AuthPillInput extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final String placeholder;
  final AuthFieldShape shape;
  final TextInputType keyboardType;
  final TextInputAction textInputAction;
  final TextCapitalization textCapitalization;
  final bool autocorrect;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onSubmitted;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String?>? onErrorChanged;
  final bool showInlineError;

  const AuthPillInput({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.placeholder,
    this.shape = AuthFieldShape.pill,
    this.keyboardType = TextInputType.text,
    this.textInputAction = TextInputAction.next,
    this.textCapitalization = TextCapitalization.none,
    this.autocorrect = true,
    this.autofillHints,
    this.inputFormatters,
    this.onSubmitted,
    this.validator,
    this.onErrorChanged,
    this.showInlineError = true,
  });

  @override
  State<AuthPillInput> createState() => _AuthPillInputState();
}

class _AuthPillInputState extends State<AuthPillInput> {
  bool _isFocused = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_handleFocusChange);
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_handleFocusChange);
    super.dispose();
  }

  void _handleFocusChange() {
    if (mounted) {
      setState(() => _isFocused = widget.focusNode.hasFocus);
    }
  }

  void _setError(String? err) {
    if (_errorText != err) {
      setState(() => _errorText = err);
      widget.onErrorChanged?.call(err);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final hasError = _errorText != null;
    final radius = authFieldBorderRadius(widget.shape);

    final Color? ringColor = _isFocused
        ? palette.ink
        : (hasError ? palette.invalidRing : null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.focusNode.requestFocus(),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            height: 62,
            width: double.infinity,
            decoration: BoxDecoration(
              color: palette.fieldBg,
              borderRadius: radius,
              boxShadow: ringColor != null
                  ? [
                      BoxShadow(
                        color: ringColor,
                        spreadRadius: 2.0,
                        blurRadius: 0,
                      ),
                    ]
                  : null,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 24),
            alignment: Alignment.center,
            child: TextFormField(
              controller: widget.controller,
              focusNode: widget.focusNode,
              keyboardType: widget.keyboardType,
              textInputAction: widget.textInputAction,
              textCapitalization: widget.textCapitalization,
              autocorrect: widget.autocorrect,
              enableSuggestions: widget.autocorrect,
              autofillHints: widget.autofillHints,
              inputFormatters: widget.inputFormatters,
              contextMenuBuilder: PivoteContextMenu.editableTextBuilder,
              onFieldSubmitted: widget.onSubmitted,
              onChanged: (_) {
                if (_errorText != null) _setError(null);
              },
              cursorColor: palette.ink,
              cursorWidth: 1.7,
              style: AppFont.primary(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: palette.ink,
              ),
              decoration: InputDecoration(
                isCollapsed: true,
                filled: false,
                border: InputBorder.none,
                focusedBorder: InputBorder.none,
                enabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                errorStyle: const TextStyle(
                  height: 0.01,
                  fontSize: 0,
                  color: Colors.transparent,
                ),
                errorMaxLines: 1,
                hintText: widget.placeholder,
                hintStyle: AppFont.primary(
                  fontSize: 16,
                  fontWeight: FontWeight.w400,
                  color: palette.ink3,
                ),
              ),
              validator: (value) {
                final err = widget.validator?.call(value);
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _setError(err);
                });
                return err != null ? '' : null;
              },
            ),
          ),
        ),
        if (widget.showInlineError) AuthFieldHint(message: _errorText),
      ],
    );
  }
}

// ─── Fila Dividida Nombre / Apellido (.row con .field.l y .field.r) ──────────
class AuthSplitNameRow extends StatefulWidget {
  final TextEditingController firstController;
  final TextEditingController lastController;
  final FocusNode firstFocus;
  final FocusNode lastFocus;
  final String firstPlaceholder;
  final String lastPlaceholder;
  final ValueChanged<String>? onFirstSubmitted;
  final ValueChanged<String>? onLastSubmitted;
  final FormFieldValidator<String>? firstValidator;
  final FormFieldValidator<String>? lastValidator;

  const AuthSplitNameRow({
    super.key,
    required this.firstController,
    required this.lastController,
    required this.firstFocus,
    required this.lastFocus,
    this.firstPlaceholder = 'Nombre',
    this.lastPlaceholder = 'Apellido',
    this.onFirstSubmitted,
    this.onLastSubmitted,
    this.firstValidator,
    this.lastValidator,
  });

  @override
  State<AuthSplitNameRow> createState() => _AuthSplitNameRowState();
}

class _AuthSplitNameRowState extends State<AuthSplitNameRow> {
  String? _firstError;
  String? _lastError;

  @override
  Widget build(BuildContext context) {
    final combinedError = (_firstError != null && _lastError != null)
        ? 'Ingresa tu nombre y apellido.'
        : (_firstError ?? _lastError);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: AuthPillInput(
                controller: widget.firstController,
                focusNode: widget.firstFocus,
                placeholder: widget.firstPlaceholder,
                shape: AuthFieldShape.left,
                keyboardType: TextInputType.name,
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.givenName],
                textInputAction: TextInputAction.next,
                onSubmitted: widget.onFirstSubmitted,
                validator: widget.firstValidator,
                showInlineError: false,
                onErrorChanged: (err) {
                  if (mounted && _firstError != err) {
                    setState(() => _firstError = err);
                  }
                },
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: AuthPillInput(
                controller: widget.lastController,
                focusNode: widget.lastFocus,
                placeholder: widget.lastPlaceholder,
                shape: AuthFieldShape.right,
                keyboardType: TextInputType.name,
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.familyName],
                textInputAction: TextInputAction.next,
                onSubmitted: widget.onLastSubmitted,
                validator: widget.lastValidator,
                showInlineError: false,
                onErrorChanged: (err) {
                  if (mounted && _lastError != err) {
                    setState(() => _lastError = err);
                  }
                },
              ),
            ),
          ],
        ),
        AuthFieldHint(message: combinedError),
      ],
    );
  }
}

// ─── Fila Contraseña + Botón Ojo (.row con .field.l y .eye) ─────────────────
class AuthPasswordInput extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final String placeholder;
  final TextInputAction textInputAction;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onSubmitted;
  final FormFieldValidator<String>? validator;

  const AuthPasswordInput({
    super.key,
    required this.controller,
    required this.focusNode,
    this.placeholder = 'Contraseña',
    this.textInputAction = TextInputAction.done,
    this.autofillHints,
    this.onSubmitted,
    this.validator,
  });

  @override
  State<AuthPasswordInput> createState() => _AuthPasswordInputState();
}

class _AuthPasswordInputState extends State<AuthPasswordInput> {
  bool _isFocused = false;
  bool _isObscured = true;
  bool _eyePressed = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocusChange);
    super.dispose();
  }

  void _onFocusChange() {
    if (mounted) setState(() => _isFocused = widget.focusNode.hasFocus);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final hasError = _errorText != null;
    final Color? ringColor = _isFocused
        ? palette.ink
        : (hasError ? palette.invalidRing : null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.focusNode.requestFocus(),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOutCubic,
                  height: 62,
                  decoration: BoxDecoration(
                    color: palette.fieldBg,
                    borderRadius: authFieldBorderRadius(AuthFieldShape.left),
                    boxShadow: ringColor != null
                        ? [
                            BoxShadow(
                              color: ringColor,
                              spreadRadius: 2.0,
                              blurRadius: 0,
                            ),
                          ]
                        : null,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  alignment: Alignment.center,
                  child: TextFormField(
                    controller: widget.controller,
                    focusNode: widget.focusNode,
                    obscureText: _isObscured,
                    enableSuggestions: false,
                    autocorrect: false,
                    autofillHints: widget.autofillHints ??
                        const [AutofillHints.password],
                    textInputAction: widget.textInputAction,
                    contextMenuBuilder: PivoteContextMenu.editableTextBuilder,
                    onFieldSubmitted: widget.onSubmitted,
                    onChanged: (_) {
                      if (_errorText != null) {
                        setState(() => _errorText = null);
                      }
                    },
                    cursorColor: palette.ink,
                    cursorWidth: 1.7,
                    style: AppFont.primary(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: palette.ink,
                    ),
                    decoration: InputDecoration(
                      isCollapsed: true,
                      filled: false,
                      border: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      errorStyle: const TextStyle(
                        height: 0.01,
                        fontSize: 0,
                        color: Colors.transparent,
                      ),
                      errorMaxLines: 1,
                      hintText: widget.placeholder,
                      hintStyle: AppFont.primary(
                        fontSize: 16,
                        fontWeight: FontWeight.w400,
                        color: palette.ink3,
                      ),
                    ),
                    validator: (value) {
                      final err = widget.validator?.call(value);
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted && _errorText != err) {
                          setState(() => _errorText = err);
                        }
                      });
                      return err != null ? '' : null;
                    },
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Tooltip(
              message:
                  _isObscured ? 'Mostrar contraseña' : 'Ocultar contraseña',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (_) => setState(() => _eyePressed = true),
                onTapUp: (_) => setState(() => _eyePressed = false),
                onTapCancel: () => setState(() => _eyePressed = false),
                onTap: () {
                  unawaited(HapticFeedback.selectionClick());
                  setState(() => _isObscured = !_isObscured);
                },
                child: AnimatedScale(
                  scale: _eyePressed ? 0.94 : 1.0,
                  duration: const Duration(milliseconds: 110),
                  curve: Curves.easeOutCubic,
                  child: Container(
                    width: 66,
                    height: 62,
                    decoration: BoxDecoration(
                      color: palette.fieldBg,
                      borderRadius: authFieldBorderRadius(AuthFieldShape.right),
                    ),
                    alignment: Alignment.center,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 160),
                      transitionBuilder: (child, anim) => ScaleTransition(
                        scale: Tween<double>(begin: 0.8, end: 1.0).animate(anim),
                        child: FadeTransition(opacity: anim, child: child),
                      ),
                      child: Icon(
                        _isObscured
                            ? Icons.visibility_rounded
                            : Icons.visibility_off_outlined,
                        key: ValueKey<bool>(_isObscured),
                        color: palette.ink2,
                        size: 22,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        AuthFieldHint(message: _errorText),
      ],
    );
  }
}

// ─── Campo Código de acceso PVT-XXXX-XXXX-XXXX con auto-formato y check ──────
class AuthAccessCodeInput extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String>? onSubmitted;
  final FormFieldValidator<String>? validator;

  static final RegExp validPattern =
      RegExp(r'^PVT-[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}$');

  const AuthAccessCodeInput({
    super.key,
    required this.controller,
    required this.focusNode,
    this.onSubmitted,
    this.validator,
  });

  @override
  State<AuthAccessCodeInput> createState() => _AuthAccessCodeInputState();
}

class _AuthAccessCodeInputState extends State<AuthAccessCodeInput> {
  bool _isFocused = false;
  bool _isValid = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _isValid = AuthAccessCodeInput.validPattern.hasMatch(widget.controller.text);
    widget.focusNode.addListener(_onFocusChange);
    widget.controller.addListener(_onTextChange);
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocusChange);
    widget.controller.removeListener(_onTextChange);
    super.dispose();
  }

  void _onFocusChange() {
    if (!mounted) return;
    final focused = widget.focusNode.hasFocus;
    setState(() => _isFocused = focused);

    if (focused) {
      if (widget.controller.text.isEmpty) {
        widget.controller.value = const TextEditingValue(
          text: 'PVT-',
          selection: TextSelection.collapsed(offset: 4),
        );
      } else {
        final len = widget.controller.text.length;
        widget.controller.selection = TextSelection.collapsed(offset: len);
      }
    } else {
      final text = widget.controller.text;
      if (text == 'PVT-') {
        widget.controller.clear();
        setState(() => _errorText = null);
      } else if (text.isNotEmpty &&
          !AuthAccessCodeInput.validPattern.hasMatch(text)) {
        setState(
          () => _errorText =
              'Revisa el código: debe tener el formato PVT-XXXX-XXXX-XXXX.',
        );
      }
    }
  }

  void _onTextChange() {
    if (!mounted) return;
    final text = widget.controller.text;
    final valid = AuthAccessCodeInput.validPattern.hasMatch(text);
    if (valid != _isValid || (_errorText != null && valid)) {
      setState(() {
        _isValid = valid;
        if (valid) _errorText = null;
      });
    } else if (_errorText != null && text.isEmpty) {
      setState(() => _errorText = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final hasError = _errorText != null && !_isValid;
    final Color? ringColor = _isFocused
        ? palette.ink
        : (hasError ? palette.invalidRing : null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 6),
          child: Text(
            'Código de acceso',
            style: AppFont.primary(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: palette.ink2,
            ),
          ),
        ),
        const SizedBox(height: 8),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.focusNode.requestFocus(),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            height: 62,
            width: double.infinity,
            decoration: BoxDecoration(
              color: palette.fieldBg,
              borderRadius: BorderRadius.circular(31),
              boxShadow: ringColor != null
                  ? [
                      BoxShadow(
                        color: ringColor,
                        spreadRadius: 2.0,
                        blurRadius: 0,
                      ),
                    ]
                  : null,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned(
                  left: 22,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 150),
                    child: Icon(
                      Icons.vpn_key_outlined,
                      key: ValueKey<bool>(_isFocused),
                      size: 20,
                      color: _isFocused ? palette.ink : palette.ink3,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 56, right: 58),
                  child: TextFormField(
                    controller: widget.controller,
                    focusNode: widget.focusNode,
                    keyboardType: TextInputType.text,
                    textInputAction: TextInputAction.next,
                    textCapitalization: TextCapitalization.characters,
                    autocorrect: false,
                    enableSuggestions: false,
                    inputFormatters: [_PvtAccessCodeFormatter()],
                    contextMenuBuilder: PivoteContextMenu.editableTextBuilder,
                    onFieldSubmitted: widget.onSubmitted,
                    onChanged: (_) {
                      if (_errorText != null && !_isValid) {
                        setState(() => _errorText = null);
                      }
                    },
                    cursorColor: palette.ink,
                    cursorWidth: 1.7,
                    style: AppFont.mono(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.9,
                      color: palette.ink,
                    ),
                    decoration: InputDecoration(
                      isCollapsed: true,
                      filled: false,
                      border: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      errorStyle: const TextStyle(
                        height: 0.01,
                        fontSize: 0,
                        color: Colors.transparent,
                      ),
                      errorMaxLines: 1,
                      hintText: 'PVT-XXXX-XXXX-XXXX',
                      hintStyle: AppFont.mono(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w400,
                        letterSpacing: 0.85,
                        color: palette.ink3,
                      ),
                    ),
                    validator: (value) {
                      final err = widget.validator?.call(value);
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted && _errorText != err) {
                          setState(() => _errorText = err);
                        }
                      });
                      return err != null ? '' : null;
                    },
                  ),
                ),
                Positioned(
                  right: 20,
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      opacity: _isValid ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      child: AnimatedScale(
                        scale: _isValid ? 1.0 : 0.6,
                        duration: const Duration(milliseconds: 180),
                        curve: AppAnimations.appleSpringBouncy,
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: palette.ink,
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.check_rounded,
                            size: 15,
                            color: palette.inkInverse,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        AuthFieldHint(message: _errorText),
      ],
    );
  }
}

class _PvtAccessCodeFormatter extends TextInputFormatter {
  static String _clean(String s) =>
      s.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  static String _extractBody(String raw) {
    var cleaned = _clean(raw);
    if (cleaned.startsWith('PVTPVT')) {
      cleaned = cleaned.substring(6);
    } else if (cleaned.startsWith('PVT')) {
      cleaned = cleaned.substring(3);
    }
    if (cleaned.length > 12) {
      cleaned = cleaned.substring(0, 12);
    }
    return cleaned;
  }

  static String _formatBody(String body) {
    if (body.isEmpty) return 'PVT-';
    final chunks = <String>[];
    for (var i = 0; i < body.length; i += 4) {
      final end = math.min(i + 4, body.length);
      chunks.add(body.substring(i, end));
    }
    return 'PVT-${chunks.join('-')}';
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    // Detecta pegado de un código completo sobre el prefijo `PVT-`
    final cleanedNew = _clean(text);
    final String body;
    if (oldValue.text == 'PVT-' &&
        cleanedNew.length > 3 &&
        cleanedNew.contains('PVT', 3)) {
      final idx = cleanedNew.indexOf('PVT', 3);
      body = _extractBody(cleanedNew.substring(idx));
    } else {
      body = _extractBody(text);
    }

    final formatted = _formatBody(body);

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

// ─── Botón Principal tipo píldora (68px, border-radius 34, --ink / --bg) ─────
class AuthMainBtn extends StatefulWidget {
  final String label;
  final String loadingLabel;
  final bool isLoading;
  final VoidCallback onTap;

  const AuthMainBtn({
    super.key,
    required this.label,
    this.loadingLabel = 'Verificando...',
    this.isLoading = false,
    required this.onTap,
  });

  @override
  State<AuthMainBtn> createState() => _AuthMainBtnState();
}

class _AuthMainBtnState extends State<AuthMainBtn> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) {
          if (!widget.isLoading) setState(() => _isPressed = true);
        },
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        onTap: () {
          if (!widget.isLoading) {
            unawaited(HapticFeedback.mediumImpact());
            widget.onTap();
          }
        },
        child: AnimatedScale(
          scale: _isPressed ? 0.978 : 1.0,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: _isPressed ? 0.90 : 1.0,
            duration: const Duration(milliseconds: 120),
            child: Container(
              width: double.infinity,
              height: 68,
              decoration: BoxDecoration(
                color: palette.ink,
                borderRadius: BorderRadius.circular(34),
              ),
              alignment: Alignment.center,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: widget.isLoading
                    ? Row(
                        key: const ValueKey<String>('btn_loading'),
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          PivoteLoader(
                            size: 19,
                            strokeWidth: 2.3,
                            color: palette.inkInverse,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            widget.loadingLabel,
                            style: AppFont.primary(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: palette.inkInverse,
                            ),
                          ),
                        ],
                      )
                    : Text(
                        widget.label,
                        key: ValueKey<String>('btn_${widget.label}'),
                        style: AppFont.primary(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: palette.inkInverse,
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

// ─── Notas y enlaces editoriales (.note, .note.main, a) ───────────────────────
class AuthNoteSegment {
  final String text;
  final VoidCallback? onTap;

  const AuthNoteSegment(this.text, {this.onTap});
}

class AuthInlineNote extends StatelessWidget {
  final List<AuthNoteSegment> segments;
  final bool isMain;
  final EdgeInsetsGeometry padding;

  const AuthInlineNote({
    super.key,
    required this.segments,
    this.isMain = false,
    this.padding = const EdgeInsets.only(top: 22),
  });

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final baseColor = isMain ? palette.ink : palette.ink2;

    return Padding(
      padding: padding,
      child: Text.rich(
        TextSpan(
          style: AppFont.primary(
            fontSize: 16,
            height: 1.5,
            fontWeight: FontWeight.w400,
            color: baseColor,
          ),
          children: [
            for (final seg in segments)
              if (seg.onTap == null)
                TextSpan(text: seg.text)
              else
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: _UnderlinedAuthLink(
                    text: seg.text,
                    palette: palette,
                    onTap: seg.onTap!,
                  ),
                ),
          ],
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}

class _UnderlinedAuthLink extends StatefulWidget {
  final String text;
  final AuthPalette palette;
  final VoidCallback onTap;

  const _UnderlinedAuthLink({
    required this.text,
    required this.palette,
    required this.onTap,
  });

  @override
  State<_UnderlinedAuthLink> createState() => _UnderlinedAuthLinkState();
}

class _UnderlinedAuthLinkState extends State<_UnderlinedAuthLink> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: () {
        unawaited(HapticFeedback.selectionClick());
        widget.onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: _pressed ? widget.palette.ink : widget.palette.linkUnderline,
              width: 1.0,
            ),
          ),
        ),
        child: Text(
          widget.text,
          style: AppFont.primary(
            fontSize: 16,
            height: 1.35,
            fontWeight: FontWeight.w500,
            color: widget.palette.ink,
          ),
        ),
      ),
    );
  }
}

/// Helper rápido para links ricos con [TapGestureRecognizer] si se necesita multilínea.
TextSpan buildAuthLinkSpan({
  required String text,
  required AuthPalette palette,
  required VoidCallback onTap,
}) {
  return TextSpan(
    text: text,
    style: AppFont.primary(
      fontSize: 16,
      height: 1.5,
      fontWeight: FontWeight.w500,
      color: palette.ink,
      decoration: TextDecoration.underline,
      decorationColor: palette.linkUnderline,
    ),
    recognizer: TapGestureRecognizer()
      ..onTap = () {
        unawaited(HapticFeedback.selectionClick());
        onTap();
      },
  );
}
