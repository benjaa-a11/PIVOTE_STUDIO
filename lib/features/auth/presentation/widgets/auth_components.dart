import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/features/auth/data/models/user_model.dart';
import 'package:pivote/shared/widgets/common/pivote_context_menu.dart';
import 'package:pivote/shared/widgets/common/pivote_loader.dart';

// ─── Paleta de Auth adaptativa a ambos temas (3 colores estrictos) ───────────
class AuthPalette {
  final bool isDark;
  final Color scaffoldBg;
  final Color panelBg;
  final Color heroBg;
  final Color heroBubble1;
  final Color heroBubble2;
  final Color text;
  final Color textSecondary;
  final Color muted;
  final Color fieldBg;
  final Color fieldFocusBg;
  final Color fieldBorder;
  final Color line;
  final Color btnMainBg;
  final Color btnMainPressed;
  final Gradient? btnMainGradient;
  final Color btnMainText;
  final Color googleBtnBg;
  final Color googleBtnBorder;
  final Color googleBtnText;
  final Color backBtnBg;
  final Color backBtnIcon;
  final Color linkColor;

  const AuthPalette({
    required this.isDark,
    required this.scaffoldBg,
    required this.panelBg,
    required this.heroBg,
    required this.heroBubble1,
    required this.heroBubble2,
    required this.text,
    required this.textSecondary,
    required this.muted,
    required this.fieldBg,
    required this.fieldFocusBg,
    required this.fieldBorder,
    required this.line,
    required this.btnMainBg,
    required this.btnMainPressed,
    this.btnMainGradient,
    required this.btnMainText,
    required this.googleBtnBg,
    required this.googleBtnBorder,
    required this.googleBtnText,
    required this.backBtnBg,
    required this.backBtnIcon,
    required this.linkColor,
  });

  factory AuthPalette.of(BuildContext context) {
    final isDark = AppTheme.isDark(context);

    if (isDark) {
      return AuthPalette(
        isDark: true,
        scaffoldBg: AppColors.darkBg,
        panelBg: AppColors.darkBg1,
        heroBg: AppColors.darkBg,
        heroBubble1: AppColors.darkAccent.withValues(alpha: 0.22),
        heroBubble2: AppColors.darkAccent.withValues(alpha: 0.11),
        text: AppColors.darkText,
        textSecondary: AppColors.darkText2,
        muted: AppColors.darkText3,
        fieldBg: AppColors.darkBg2,
        fieldFocusBg: AppColors.darkBg3,
        fieldBorder: AppColors.darkBorder2,
        line: AppColors.darkBorder,
        btnMainBg: AppColors.darkAccent,
        btnMainPressed: AppColors.accentStrong,
        btnMainGradient: null,
        btnMainText: AppColors.onDarkAccent,
        googleBtnBg: AppColors.darkBg2,
        googleBtnBorder: AppColors.darkBorder2,
        googleBtnText: AppColors.darkText,
        backBtnBg: AppColors.darkBg2,
        backBtnIcon: AppColors.darkText,
        linkColor: AppColors.darkAccent,
      );
    } else {
      return AuthPalette(
        isDark: false,
        scaffoldBg: AppColors.lightBg,
        panelBg: AppColors.lightBg1,
        heroBg: AppColors.lightBg,
        heroBubble1: AppColors.lightAccent.withValues(alpha: 0.14),
        heroBubble2: AppColors.lightAccent.withValues(alpha: 0.08),
        text: AppColors.lightText,
        textSecondary: AppColors.lightText2,
        muted: AppColors.lightText3,
        fieldBg: AppColors.lightBg2,
        fieldFocusBg: AppColors.lightBg1,
        fieldBorder: AppColors.lightBorder,
        line: AppColors.lightBorder,
        btnMainBg: AppColors.lightAccent,
        btnMainPressed: AppColors.lightAccentTint,
        btnMainGradient: null,
        btnMainText: AppColors.onLightAccent,
        googleBtnBg: AppColors.lightBg1,
        googleBtnBorder: AppColors.lightBorder,
        googleBtnText: AppColors.lightText,
        backBtnBg: AppColors.lightBg1,
        backBtnIcon: AppColors.lightText,
        linkColor: AppColors.lightAccent,
      );
    }
  }
}

// ─── Controlador de sacudida sutil ante error de validación o credenciales ───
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
      duration: const Duration(milliseconds: 420),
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
        final dx = math.sin(t * math.pi * 6) * (1.0 - t) * 8.0;
        return Transform.translate(
          offset: Offset(dx, 0),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

// ─── Entrada escalonada fluida para elementos del formulario ─────────────────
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
    final curved = CurvedAnimation(
      parent: parent,
      curve: Interval(
        start.clamp(0.0, 1.0),
        end.clamp(0.0, 1.0),
        curve: AppAnimations.appleSpringEase,
      ),
    );
    final slide = Tween<Offset>(
      begin: const Offset(0, 0.08),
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

// ─── Stage Layout (Pantalla completa nativa, adaptativa) ─────────────────────
class AuthStageLayout extends StatelessWidget {
  final Widget card;
  final VoidCallback? onBack;

  const AuthStageLayout({
    super.key,
    required this.card,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final topPadding = MediaQuery.paddingOf(context).top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness:
            palette.isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness:
            palette.isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: palette.panelBg,
        systemNavigationBarIconBrightness:
            palette.isDark ? Brightness.light : Brightness.dark,
      ),
      child: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        behavior: HitTestBehavior.translucent,
        child: Scaffold(
          backgroundColor: palette.scaffoldBg,
          resizeToAvoidBottomInset: true,
          body: Stack(
            children: [
              Positioned.fill(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: 480,
                            minHeight: constraints.maxHeight,
                          ),
                          child: IntrinsicHeight(
                            child: card,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),

              // Botón volver atrás con respuesta táctil y borde sutil
              if (onBack != null)
                Positioned(
                  top: topPadding + 10,
                  left: 16,
                  child: _AuthBackButton(
                    palette: palette,
                    onTap: onBack!,
                  ),
                ),
            ],
          ),
        ),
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
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: () {
        HapticFeedback.lightImpact();
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _pressed ? 0.91 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOutCubic,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: widget.palette.backBtnBg.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(
              color: widget.palette.fieldBorder,
              width: 1,
            ),
            boxShadow: AppShadows.card(context),
          ),
          alignment: Alignment.center,
          child: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: widget.palette.backBtnIcon,
            size: 17,
          ),
        ),
      ),
    );
  }
}

// ─── Tarjeta / Contenedor principal adaptado a la pantalla ────────────────────
class AuthCard extends StatelessWidget {
  final Widget hero;
  final Widget panel;

  const AuthCard({
    super.key,
    required this.hero,
    required this.panel,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    return ColoredBox(
      color: palette.heroBg,
      child: Column(
        mainAxisSize: MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          hero,
          Expanded(
            child: panel,
          ),
        ],
      ),
    );
  }
}

// ─── Hero con isotipo Pivote, luz ambiental viva y jerarquía ejecutiva ────────
class AuthHero extends StatefulWidget {
  final String title;
  final String? subtitle;
  final bool single;

  const AuthHero({
    super.key,
    required this.title,
    this.subtitle,
    this.single = false,
  });

  @override
  State<AuthHero> createState() => _AuthHeroState();
}

class _AuthHeroState extends State<AuthHero>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ambientCtrl;

  @override
  void initState() {
    super.initState();
    _ambientCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4200),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduce) {
      _ambientCtrl.stop();
    } else if (!_ambientCtrl.isAnimating) {
      _ambientCtrl.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _ambientCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final media = MediaQuery.of(context);
    final topPadding = media.padding.top;
    final screenHeight = media.size.height;
    final accent = AppTheme.accent(context);

    final visibleHeight = widget.single
        ? (screenHeight * 0.255).clamp(192.0, 236.0)
        : (screenHeight * 0.225).clamp(174.0, 212.0);
    const bottomCurveOverlap = 28.0;
    final totalHeight = topPadding + visibleHeight + bottomCurveOverlap;

    return SizedBox(
      height: totalHeight,
      width: double.infinity,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned.fill(
            child: ColoredBox(color: palette.heroBg),
          ),

          // Halos ambientales vivos pero sutiles
          AnimatedBuilder(
            animation: _ambientCtrl,
            builder: (context, _) {
              final shift = (_ambientCtrl.value - 0.5) * 0.14;
              return Stack(
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(-0.78 + shift, 0.15 - shift),
                          radius: 1.08,
                          colors: [
                            palette.heroBubble1,
                            palette.heroBubble1.withValues(alpha: 0.0),
                          ],
                          stops: const [0.0, 0.74],
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(0.82 - shift, -0.35 + shift),
                          radius: 0.98,
                          colors: [
                            palette.heroBubble2,
                            palette.heroBubble2.withValues(alpha: 0.0),
                          ],
                          stops: const [0.0, 0.76],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),

          // Contenido centrado (Isotipo compartido + Título + Subtítulo limpio)
          Positioned(
            top: topPadding + 10,
            left: 26,
            right: 26,
            bottom: bottomCurveOverlap + 4,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Hero(
                    tag: 'pivote_auth_brand_emblem',
                    child: Container(
                      width: widget.single ? 54 : 46,
                      height: widget.single ? 54 : 46,
                      padding: EdgeInsets.all(widget.single ? 12 : 10),
                      decoration: BoxDecoration(
                        color: palette.panelBg,
                        borderRadius: BorderRadius.circular(
                          widget.single ? 16 : 14,
                        ),
                        border: Border.all(
                          color: accent.withValues(
                            alpha: palette.isDark ? 0.34 : 0.24,
                          ),
                          width: 1.1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: accent.withValues(
                              alpha: palette.isDark ? 0.18 : 0.10,
                            ),
                            blurRadius: 20,
                            spreadRadius: -4,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: SvgPicture.asset(
                        'assets/logo.svg',
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                  SizedBox(height: widget.single ? 14 : 11),
                  Text(
                    widget.title,
                    textAlign: TextAlign.center,
                    style: AppFont.primary(
                      fontSize: widget.single ? 30 : 27,
                      height: 1.12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.7,
                      color: palette.text,
                    ),
                  ),
                  if (widget.subtitle != null &&
                      widget.subtitle!.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 320),
                      child: Text(
                        widget.subtitle!,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppFont.primary(
                          fontSize: 13.5,
                          height: 1.38,
                          fontWeight: FontWeight.w500,
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // Curva superior del panel con borde hairline especular superior
          Positioned(
            left: 0,
            right: 0,
            bottom: -1,
            height: bottomCurveOverlap + 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: palette.panelBg,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(30),
                ),
                border: Border(
                  top: BorderSide(
                    color: palette.line,
                    width: 1.0,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Panel principal de formulario ───────────────────────────────────────────
class AuthPanel extends StatelessWidget {
  final List<Widget> children;
  final Widget? footer;

  const AuthPanel({
    super.key,
    required this.children,
    this.footer,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Container(
      width: double.infinity,
      color: palette.panelBg,
      padding: EdgeInsets.fromLTRB(24, 6, 24, 24 + bottomInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        mainAxisSize: MainAxisSize.max,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: children,
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: footer!,
            ),
        ],
      ),
    );
  }
}

// ─── Mensaje de error animado y compacto ─────────────────────────────────────
class _AnimatedFieldError extends StatelessWidget {
  final String? errorText;

  const _AnimatedFieldError({required this.errorText});

  @override
  Widget build(BuildContext context) {
    final danger = AppTheme.danger(context);
    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topLeft,
      child: errorText == null
          ? const SizedBox(width: double.infinity, height: 0)
          : Padding(
              padding: const EdgeInsets.only(left: 16, top: 6, right: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    size: 13.5,
                    color: danger,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      errorText!,
                      style: AppFont.primary(
                        fontSize: 12,
                        height: 1.25,
                        color: danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

// ─── Input Pill adaptativo con ícono contextual, autofill y menú en español ──
class AuthPillInput extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final String placeholder;
  final IconData? prefixIcon;
  final TextInputType keyboardType;
  final TextInputAction textInputAction;
  final TextCapitalization textCapitalization;
  final bool autocorrect;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final bool enablePasteCodeHelper;
  final ValueChanged<String>? onSubmitted;
  final FormFieldValidator<String>? validator;

  const AuthPillInput({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.placeholder,
    this.prefixIcon,
    this.keyboardType = TextInputType.text,
    this.textInputAction = TextInputAction.next,
    this.textCapitalization = TextCapitalization.none,
    this.autocorrect = true,
    this.autofillHints,
    this.inputFormatters,
    this.enablePasteCodeHelper = false,
    this.onSubmitted,
    this.validator,
  });

  @override
  State<AuthPillInput> createState() => _AuthPillInputState();
}

class _AuthPillInputState extends State<AuthPillInput> {
  bool _isFocused = false;
  String? _errorText;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.isNotEmpty;
    widget.focusNode.addListener(_handleFocusChange);
    widget.controller.addListener(_handleTextChange);
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_handleFocusChange);
    widget.controller.removeListener(_handleTextChange);
    super.dispose();
  }

  void _handleFocusChange() {
    if (mounted) {
      setState(() => _isFocused = widget.focusNode.hasFocus);
    }
  }

  void _handleTextChange() {
    final nextHasText = widget.controller.text.isNotEmpty;
    if (mounted && nextHasText != _hasText) {
      setState(() => _hasText = nextHasText);
    }
  }

  Future<void> _pasteFromClipboard() async {
    unawaited(HapticFeedback.selectionClick());
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final raw = data?.text ?? '';
    final cleaned = UserModel.sanitizeInvitationCode(raw).toUpperCase();
    if (cleaned.isEmpty || !mounted) return;
    widget.controller.value = TextEditingValue(
      text: cleaned,
      selection: TextSelection.collapsed(offset: cleaned.length),
    );
    if (_errorText != null) {
      setState(() => _errorText = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final danger = AppTheme.danger(context);
    final bgColor = _isFocused ? palette.fieldFocusBg : palette.fieldBg;
    final hasError = _errorText != null;

    final borderColor = hasError
        ? danger.withValues(alpha: 0.85)
        : (_isFocused ? palette.linkColor : palette.fieldBorder);

    final iconColor = hasError
        ? danger
        : (_isFocused ? palette.linkColor : palette.muted);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.focusNode.requestFocus(),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            height: 54,
            width: double.infinity,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(AppRadius.md + 2),
              border: Border.all(
                color: borderColor,
                width: _isFocused || hasError ? 1.35 : 1.0,
              ),
              boxShadow: _isFocused && !hasError
                  ? [
                      BoxShadow(
                        color: palette.linkColor.withValues(
                          alpha: palette.isDark ? 0.14 : 0.10,
                        ),
                        blurRadius: 14,
                        spreadRadius: -2,
                      ),
                    ]
                  : null,
            ),
            padding: EdgeInsets.only(
              left: widget.prefixIcon != null ? 16 : 20,
              right: widget.enablePasteCodeHelper || _hasText ? 10 : 18,
            ),
            alignment: Alignment.center,
            child: Row(
              children: [
                if (widget.prefixIcon != null) ...[
                  Icon(widget.prefixIcon, size: 19, color: iconColor),
                  const SizedBox(width: 12),
                ],
                Expanded(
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
                      if (_errorText != null) {
                        setState(() => _errorText = null);
                      }
                    },
                    cursorColor: palette.linkColor,
                    cursorWidth: 1.6,
                    style: AppFont.primary(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing:
                          widget.enablePasteCodeHelper ? 0.4 : -0.1,
                      color: palette.text,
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
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0,
                        color: palette.muted,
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
                if (widget.enablePasteCodeHelper && !_hasText)
                  GestureDetector(
                    onTap: _pasteFromClipboard,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.accentDim(context),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(
                          color: palette.linkColor.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.content_paste_rounded,
                            size: 13.5,
                            color: palette.linkColor,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Pegar',
                            style: AppFont.primary(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: palette.linkColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (_hasText && _isFocused)
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.controller.clear();
                      if (_errorText != null) {
                        setState(() => _errorText = null);
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Icon(
                        Icons.cancel_rounded,
                        size: 18,
                        color: palette.muted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        _AnimatedFieldError(errorText: _errorText),
      ],
    );
  }
}

// ─── Fila Dividida Nombre / Apellido con autofill y menú en español ──────────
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
  bool _firstFocused = false;
  bool _lastFocused = false;
  String? _firstError;
  String? _lastError;

  @override
  void initState() {
    super.initState();
    widget.firstFocus.addListener(_onFirstFocus);
    widget.lastFocus.addListener(_onLastFocus);
  }

  @override
  void dispose() {
    widget.firstFocus.removeListener(_onFirstFocus);
    widget.lastFocus.removeListener(_onLastFocus);
    super.dispose();
  }

  void _onFirstFocus() {
    if (mounted) setState(() => _firstFocused = widget.firstFocus.hasFocus);
  }

  void _onLastFocus() {
    if (mounted) setState(() => _lastFocused = widget.lastFocus.hasFocus);
  }

  Widget _buildHalfField({
    required BuildContext context,
    required AuthPalette palette,
    required TextEditingController controller,
    required FocusNode focusNode,
    required String placeholder,
    required bool isFocused,
    required String? errorText,
    required Iterable<String> autofillHints,
    required ValueChanged<String>? onSubmitted,
    required FormFieldValidator<String>? validator,
    required ValueChanged<String?> onErrorChanged,
    IconData? leadingIcon,
  }) {
    final danger = AppTheme.danger(context);
    final bg = isFocused ? palette.fieldFocusBg : palette.fieldBg;
    final hasErr = errorText != null;
    final borderColor = hasErr
        ? danger.withValues(alpha: 0.85)
        : (isFocused ? palette.linkColor : palette.fieldBorder);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => focusNode.requestFocus(),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        height: 54,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadius.md + 2),
          border: Border.all(
            color: borderColor,
            width: isFocused || hasErr ? 1.35 : 1.0,
          ),
          boxShadow: isFocused && !hasErr
              ? [
                  BoxShadow(
                    color: palette.linkColor.withValues(
                      alpha: palette.isDark ? 0.14 : 0.10,
                    ),
                    blurRadius: 14,
                    spreadRadius: -2,
                  ),
                ]
              : null,
        ),
        padding: EdgeInsets.only(
          left: leadingIcon != null ? 14 : 16,
          right: 14,
        ),
        alignment: Alignment.center,
        child: Row(
          children: [
            if (leadingIcon != null) ...[
              Icon(
                leadingIcon,
                size: 18,
                color: hasErr
                    ? danger
                    : (isFocused ? palette.linkColor : palette.muted),
              ),
              const SizedBox(width: 9),
            ],
            Expanded(
              child: TextFormField(
                controller: controller,
                focusNode: focusNode,
                keyboardType: TextInputType.name,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                autofillHints: autofillHints,
                contextMenuBuilder: PivoteContextMenu.editableTextBuilder,
                onFieldSubmitted: onSubmitted,
                onChanged: (_) {
                  if (errorText != null) onErrorChanged(null);
                },
                cursorColor: palette.linkColor,
                cursorWidth: 1.6,
                style: AppFont.primary(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.1,
                  color: palette.text,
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
                  hintText: placeholder,
                  hintStyle: AppFont.primary(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: palette.muted,
                  ),
                ),
                validator: (value) {
                  final err = validator?.call(value);
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && errorText != err) {
                      onErrorChanged(err);
                    }
                  });
                  return err != null ? '' : null;
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final combinedError = (_firstError != null && _lastError != null)
        ? 'Ingresá tu nombre y apellido'
        : (_firstError ?? _lastError);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: _buildHalfField(
                context: context,
                palette: palette,
                controller: widget.firstController,
                focusNode: widget.firstFocus,
                placeholder: widget.firstPlaceholder,
                isFocused: _firstFocused,
                errorText: _firstError,
                autofillHints: const [AutofillHints.givenName],
                onSubmitted: widget.onFirstSubmitted,
                validator: widget.firstValidator,
                leadingIcon: Icons.person_outline_rounded,
                onErrorChanged: (val) => setState(() => _firstError = val),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildHalfField(
                context: context,
                palette: palette,
                controller: widget.lastController,
                focusNode: widget.lastFocus,
                placeholder: widget.lastPlaceholder,
                isFocused: _lastFocused,
                errorText: _lastError,
                autofillHints: const [AutofillHints.familyName],
                onSubmitted: widget.onLastSubmitted,
                validator: widget.lastValidator,
                onErrorChanged: (val) => setState(() => _lastError = val),
              ),
            ),
          ],
        ),
        _AnimatedFieldError(errorText: combinedError),
      ],
    );
  }
}

// ─── Input Contraseña unificado con ojo animado y menú en español ────────────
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
    final danger = AppTheme.danger(context);
    final bgColor = _isFocused ? palette.fieldFocusBg : palette.fieldBg;
    final hasError = _errorText != null;

    final borderColor = hasError
        ? danger.withValues(alpha: 0.85)
        : (_isFocused ? palette.linkColor : palette.fieldBorder);

    final iconColor = hasError
        ? danger
        : (_isFocused ? palette.linkColor : palette.muted);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.focusNode.requestFocus(),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            height: 54,
            width: double.infinity,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(AppRadius.md + 2),
              border: Border.all(
                color: borderColor,
                width: _isFocused || hasError ? 1.35 : 1.0,
              ),
              boxShadow: _isFocused && !hasError
                  ? [
                      BoxShadow(
                        color: palette.linkColor.withValues(
                          alpha: palette.isDark ? 0.14 : 0.10,
                        ),
                        blurRadius: 14,
                        spreadRadius: -2,
                      ),
                    ]
                  : null,
            ),
            padding: const EdgeInsets.only(left: 16, right: 6),
            alignment: Alignment.center,
            child: Row(
              children: [
                Icon(Icons.lock_outline_rounded, size: 19, color: iconColor),
                const SizedBox(width: 12),
                Expanded(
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
                    cursorColor: palette.linkColor,
                    cursorWidth: 1.6,
                    style: AppFont.primary(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: palette.text,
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
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: palette.muted,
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
                Tooltip(
                  message: _isObscured
                      ? 'Mostrar contraseña'
                      : 'Ocultar contraseña',
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _isObscured = !_isObscured);
                      },
                      child: SizedBox(
                        width: 42,
                        height: 42,
                        child: Center(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 180),
                            transitionBuilder: (child, anim) =>
                                ScaleTransition(scale: anim, child: child),
                            child: Icon(
                              _isObscured
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              key: ValueKey<bool>(_isObscured),
                              color: _isFocused
                                  ? palette.linkColor
                                  : palette.muted,
                              size: 20,
                            ),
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
        _AnimatedFieldError(errorText: _errorText),
      ],
    );
  }
}

// ─── Indicador vivo de fortaleza de contraseña para Crear cuenta ─────────────
class AuthPasswordStrengthBar extends StatefulWidget {
  final TextEditingController controller;

  const AuthPasswordStrengthBar({
    super.key,
    required this.controller,
  });

  @override
  State<AuthPasswordStrengthBar> createState() =>
      _AuthPasswordStrengthBarState();
}

class _AuthPasswordStrengthBarState extends State<AuthPasswordStrengthBar> {
  String _value = '';

  @override
  void initState() {
    super.initState();
    _value = widget.controller.text;
    widget.controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted && widget.controller.text != _value) {
      setState(() => _value = widget.controller.text);
    }
  }

  int _computeScore(String pass) {
    if (pass.isEmpty) return 0;
    if (pass.length < 6) return 1;
    var score = 2;
    final hasLetters = RegExp(r'[A-Za-z]').hasMatch(pass);
    final hasDigits = RegExp(r'\d').hasMatch(pass);
    final hasUpperAndLower =
        RegExp(r'[a-z]').hasMatch(pass) && RegExp(r'[A-Z]').hasMatch(pass);
    final hasSymbol = RegExp(r'[^A-Za-z0-9]').hasMatch(pass);

    if (pass.length >= 8 && hasLetters && hasDigits) score = 3;
    if (pass.length >= 10 &&
        hasLetters &&
        hasDigits &&
        (hasUpperAndLower || hasSymbol)) {
      score = 4;
    }
    return score;
  }

  @override
  Widget build(BuildContext context) {
    final score = _computeScore(_value);
    final accent = AppTheme.accent(context);
    final danger = AppTheme.danger(context);
    final inactive = AppTheme.surface4(context);

    final Color activeColor;
    final String label;
    switch (score) {
      case 0:
        activeColor = inactive;
        label = '';
      case 1:
        activeColor = danger;
        label = 'Mínimo 6 caracteres';
      case 2:
        activeColor = AppTheme.warning(context);
        label = 'Seguridad aceptable';
      case 3:
        activeColor = accent;
        label = 'Buena contraseña';
      default:
        activeColor = accent;
        label = 'Contraseña fuerte';
    }

    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: score == 0
          ? const SizedBox(width: double.infinity, height: 0)
          : Padding(
              padding: const EdgeInsets.only(top: 10, left: 4, right: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: List.generate(4, (index) {
                      final lit = index < score;
                      return Expanded(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          height: 3.5,
                          margin: EdgeInsets.only(right: index < 3 ? 6 : 0),
                          decoration: BoxDecoration(
                            color: lit ? activeColor : inactive,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    label,
                    style: AppFont.primary(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: score == 1
                          ? danger
                          : AppTheme.textTertiary(context),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

// ─── Botón Principal adaptativo con física táctil y estado de carga ──────────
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
      padding: const EdgeInsets.only(top: 22),
      child: GestureDetector(
        onTapDown: (_) {
          if (!widget.isLoading) setState(() => _isPressed = true);
        },
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        onTap: () {
          if (!widget.isLoading) {
            HapticFeedback.mediumImpact();
            widget.onTap();
          }
        },
        child: AnimatedScale(
          scale: _isPressed ? 0.978 : 1.0,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: double.infinity,
            height: 54,
            decoration: BoxDecoration(
              color: _isPressed ? palette.btnMainPressed : palette.btnMainBg,
              gradient: palette.btnMainGradient,
              boxShadow: [
                BoxShadow(
                  color: palette.btnMainBg.withValues(
                    alpha: palette.isDark ? 0.30 : 0.22,
                  ),
                  blurRadius: 20,
                  spreadRadius: -4,
                  offset: const Offset(0, 8),
                ),
              ],
              borderRadius: BorderRadius.circular(AppRadius.md + 2),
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
                          size: 18,
                          strokeWidth: 2.3,
                          color: palette.btnMainText,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          widget.loadingLabel,
                          style: AppFont.primary(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                            color: palette.btnMainText,
                          ),
                        ),
                      ],
                    )
                  : Row(
                      key: ValueKey<String>('btn_${widget.label}'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.label,
                          style: AppFont.primary(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                            color: palette.btnMainText,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 18,
                          color: palette.btnMainText,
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

// ─── Aviso Legal (.legal) ────────────────────────────────────────────────────
class AuthLegalNotice extends StatelessWidget {
  final VoidCallback? onPrivacyTap;
  final VoidCallback? onTermsTap;

  const AuthLegalNotice({
    super.key,
    this.onPrivacyTap,
    this.onTermsTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Text.rich(
        TextSpan(
          text: 'Al crear tu cuenta aceptás la ',
          style: AppFont.primary(
            fontSize: 12.5,
            height: 1.45,
            color: palette.muted,
            fontWeight: FontWeight.w500,
          ),
          children: [
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: GestureDetector(
                onTap: onPrivacyTap,
                child: Text(
                  'Política de Privacidad',
                  style: AppFont.primary(
                    fontSize: 12.5,
                    height: 1.45,
                    color: palette.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const TextSpan(text: ' y los '),
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: GestureDetector(
                onTap: onTermsTap,
                child: Text(
                  'Términos de Servicio',
                  style: AppFont.primary(
                    fontSize: 12.5,
                    height: 1.45,
                    color: palette.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const TextSpan(text: '.'),
          ],
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}

// ─── Enlace pequeño ("¿Olvidaste tu contraseña?") ────────────────────────────
class AuthSmallLink extends StatelessWidget {
  final String text;
  final String linkText;
  final VoidCallback onTap;

  const AuthSmallLink({
    super.key,
    this.text = '¿Olvidaste tu contraseña?',
    this.linkText = 'Recuperala',
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 5,
          runSpacing: 4,
          children: [
            Text(
              text.trim(),
              textAlign: TextAlign.center,
              style: AppFont.primary(
                fontSize: 13.8,
                height: 1.35,
                color: palette.muted,
                fontWeight: FontWeight.w500,
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                onTap();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                child: Text(
                  linkText,
                  textAlign: TextAlign.center,
                  style: AppFont.primary(
                    fontSize: 13.8,
                    height: 1.35,
                    color: palette.linkColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Enlace al pie con separador sutil ───────────────────────────────────────
class AuthFootLink extends StatelessWidget {
  final String prefix;
  final String linkText;
  final VoidCallback onTap;

  const AuthFootLink({
    super.key,
    required this.prefix,
    required this.linkText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Divider(
          height: 1,
          thickness: 1,
          color: palette.line,
        ),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          runSpacing: 4,
          children: [
            Text(
              prefix.trim(),
              textAlign: TextAlign.center,
              style: AppFont.primary(
                fontSize: 14.5,
                height: 1.35,
                color: palette.muted,
                fontWeight: FontWeight.w500,
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                onTap();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 2),
                child: Text(
                  linkText,
                  textAlign: TextAlign.center,
                  style: AppFont.primary(
                    fontSize: 14.5,
                    height: 1.35,
                    color: palette.linkColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
