import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/auth/data/models/user_model.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';
import 'package:pivote/shared/widgets/common/pivote_context_menu.dart';

// ─── Formateador inteligente 3-4-4-4 para el Código de Acceso ────────────────

/// Autoformatea el código en bloques `XXX-XXXX-XXXX-XXXX` (15 caracteres
/// alfanuméricos en mayúsculas = 18 caracteres con guiones), preservando la
/// posición natural del cursor al escribir, pegar o borrar.
class V5AccessCodeFormatter extends TextInputFormatter {
  const V5AccessCodeFormatter();

  static final RegExp validPattern = RegExp(
    r'^[A-Z0-9]{3}-[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}$',
  );

  static bool isValidFormat(String value) => validPattern.hasMatch(value.trim());

  static String formatRaw(String rawValue) {
    final clean = rawValue
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final capped = clean.length > 15 ? clean.substring(0, 15) : clean;

    final parts = <String>[];
    if (capped.isNotEmpty) {
      parts.add(capped.substring(0, math.min(3, capped.length)));
    }
    if (capped.length > 3) {
      parts.add(capped.substring(3, math.min(7, capped.length)));
    }
    if (capped.length > 7) {
      parts.add(capped.substring(7, math.min(11, capped.length)));
    }
    if (capped.length > 11) {
      parts.add(capped.substring(11, math.min(15, capped.length)));
    }
    return parts.join('-');
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var workingText = newValue.text;
    var selectionEnd = newValue.selection.end;

    // Si el usuario presionó Backspace justo detrás de un guion, borramos también
    // el carácter alfanumérico anterior para que nunca quede trabado en el guion.
    if (oldValue.text.length == newValue.text.length + 1 &&
        oldValue.selection.isCollapsed &&
        newValue.selection.isCollapsed &&
        selectionEnd >= 0 &&
        selectionEnd < oldValue.text.length &&
        oldValue.text[selectionEnd] == '-' &&
        selectionEnd > 0) {
      workingText = workingText.substring(0, selectionEnd - 1) +
          workingText.substring(selectionEnd);
      selectionEnd -= 1;
    }

    final safeCursor = selectionEnd.clamp(0, workingText.length);
    final beforeCursor = workingText.substring(0, safeCursor);
    final alnumBeforeCursor = beforeCursor
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z0-9]'), '')
        .length
        .clamp(0, 15);

    final formatted = formatRaw(workingText);

    var nextCursor = 0;
    var seenAlnum = 0;
    while (nextCursor < formatted.length && seenAlnum < alnumBeforeCursor) {
      if (formatted[nextCursor] != '-') {
        seenAlnum++;
      }
      nextCursor++;
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: nextCursor),
    );
  }
}

// ─── Animación sutil de vibración horizontal al fallar validación ─────────────

class V5ShakeController {
  VoidCallback? _trigger;

  void shake() => _trigger?.call();
}

class V5Shakeable extends StatefulWidget {
  final V5ShakeController controller;
  final Widget child;

  const V5Shakeable({
    super.key,
    required this.controller,
    required this.child,
  });

  @override
  State<V5Shakeable> createState() => _V5ShakeableState();
}

class _V5ShakeableState extends State<V5Shakeable>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(vsync: this, duration: V5Motion.shake);
    widget.controller._trigger = _run;
  }

  @override
  void didUpdateWidget(covariant V5Shakeable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller._trigger = null;
      widget.controller._trigger = _run;
    }
  }

  void _run() {
    if (!mounted) return;
    final disable = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (disable) return;
    _anim.forward(from: 0.0);
  }

  @override
  void dispose() {
    if (widget.controller._trigger == _run) {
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
        double dx = 0.0;
        if (t > 0.0 && t < 1.0) {
          dx = -math.sin(t * math.pi * 4) * 3.5 * (1.0 - (t * 0.25));
        }
        return Transform.translate(
          offset: Offset(dx, 0),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

// ─── Error inline animado por campo ──────────────────────────────────────────

class V5InlineErrorText extends StatelessWidget {
  final String? errorText;
  final EdgeInsetsGeometry padding;

  const V5InlineErrorText({
    super.key,
    required this.errorText,
    this.padding = const EdgeInsets.only(top: 6),
  });

  @override
  Widget build(BuildContext context) {
    final hasError = errorText != null && errorText!.trim().isNotEmpty;
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: V5Motion.springOut,
      alignment: Alignment.topLeft,
      child: !hasError
          ? const SizedBox(width: double.infinity, height: 0)
          : Padding(
              padding: padding,
              child: Text(
                errorText!,
                style: V5Typography.sans(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  height: 1.35,
                  color: V5Colors.error400,
                ),
              ),
            ),
    );
  }
}

// ─── Separador degradado ("Datos personales") ────────────────────────────────

class V5GradientDivider extends StatelessWidget {
  final String label;

  const V5GradientDivider({
    super.key,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 1,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0x00FFFFFF),
                  V5Colors.gradientLine,
                  V5Colors.gradientLine,
                ],
                stops: [0.0, 0.5, 1.0],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            label,
            style: V5Typography.sans(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.3,
              color: V5Colors.textMuted,
            ),
          ),
        ),
        Expanded(
          child: Container(
            height: 1,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  V5Colors.gradientLine,
                  V5Colors.gradientLine,
                  Color(0x00FFFFFF),
                ],
                stops: [0.0, 0.5, 1.0],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Campo de Código de Acceso (formato 3-4-4-4 + check esmeralda + Pegar) ───

class V5AccessCodeField extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final String? errorText;
  final V5ShakeController shakeController;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onPasteCompleted;

  const V5AccessCodeField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.shakeController,
    this.errorText,
    this.onChanged,
    this.onSubmitted,
    this.onPasteCompleted,
  });

  @override
  State<V5AccessCodeField> createState() => _V5AccessCodeFieldState();
}

class _V5AccessCodeFieldState extends State<V5AccessCodeField> {
  bool _hovered = false;
  bool _focused = false;
  bool _isValid = false;

  @override
  void initState() {
    super.initState();
    _focused = widget.focusNode.hasFocus;
    _isValid = V5AccessCodeFormatter.isValidFormat(widget.controller.text);
    widget.focusNode.addListener(_onFocusChanged);
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocusChanged);
    widget.controller.removeListener(_onTextChanged);
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted) setState(() => _focused = widget.focusNode.hasFocus);
  }

  void _onTextChanged() {
    final valid = V5AccessCodeFormatter.isValidFormat(widget.controller.text);
    if (mounted && valid != _isValid) {
      if (valid) unawaited(HapticFeedback.selectionClick());
      setState(() => _isValid = valid);
    }
  }

  Future<void> _handlePastePressed() async {
    unawaited(HapticFeedback.selectionClick());
    try {
      final clip = await Clipboard.getData(Clipboard.kTextPlain);
      final raw = (clip?.text ?? '').trim();
      final cleanAlnum = raw.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');

      if (!mounted) return;

      if (cleanAlnum.isNotEmpty) {
        final formatted = V5AccessCodeFormatter.formatRaw(raw);
        widget.controller.value = TextEditingValue(
          text: formatted,
          selection: TextSelection.collapsed(offset: formatted.length),
        );
        widget.onChanged?.call(formatted);
        widget.onPasteCompleted?.call();
        widget.focusNode.requestFocus();
        V5Toast.show(
          context,
          'Código pegado desde el portapapeles.',
          type: V5ToastType.info,
        );
      } else {
        widget.focusNode.requestFocus();
        V5Toast.show(
          context,
          'El portapapeles está vacío. Copia tu código de acceso primero.',
          type: V5ToastType.info,
        );
      }
    } catch (_) {
      if (!mounted) return;
      widget.focusNode.requestFocus();
      V5Toast.show(
        context,
        'No se pudo leer el portapapeles. Pega el código manualmente.',
        type: V5ToastType.info,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasError =
        widget.errorText != null && widget.errorText!.trim().isNotEmpty;
    final compact = MediaQuery.sizeOf(context).width < 380;

    final Color bgColor;
    final Color borderColor;
    final List<BoxShadow>? boxShadow;
    final Color iconColor;

    if (hasError) {
      bgColor = _focused ? V5Colors.fieldFocus : V5Colors.fieldBg;
      borderColor = V5Colors.errorBorder;
      boxShadow = const [
        BoxShadow(color: V5Colors.errorRing, spreadRadius: 3, blurRadius: 0),
      ];
      iconColor = V5Colors.error400;
    } else if (_focused) {
      bgColor = V5Colors.fieldFocus;
      borderColor = _isValid ? V5Colors.validBorder : V5Colors.focusBorder;
      boxShadow = [
        BoxShadow(
          color: _isValid ? V5Colors.validRing : V5Colors.focusRing,
          spreadRadius: 3,
          blurRadius: 0,
        ),
      ];
      iconColor = _isValid ? V5Colors.emerald400 : V5Colors.violet400;
    } else if (_isValid) {
      bgColor = _hovered ? V5Colors.fieldHover : V5Colors.fieldBg;
      borderColor = V5Colors.validBorder;
      boxShadow = const [
        BoxShadow(color: V5Colors.validRing, spreadRadius: 3, blurRadius: 0),
      ];
      iconColor = V5Colors.emerald400;
    } else if (_hovered) {
      bgColor = V5Colors.fieldHover;
      borderColor = V5Colors.fieldBorderHover;
      boxShadow = null;
      iconColor = V5Colors.textMuted;
    } else {
      bgColor = V5Colors.fieldBg;
      borderColor = V5Colors.fieldBorder;
      boxShadow = null;
      iconColor = V5Colors.placeholder;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Código de acceso',
          style: V5Typography.sans(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: V5Colors.textLabel,
          ),
        ),
        const SizedBox(height: 8),
        V5Shakeable(
          controller: widget.shakeController,
          child: MouseRegion(
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => widget.focusNode.requestFocus(),
              child: AnimatedContainer(
                duration: V5Motion.hover,
                curve: Curves.easeOut,
                height: 52,
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor, width: 1),
                  boxShadow: boxShadow,
                ),
                padding: EdgeInsets.only(left: compact ? 12 : 14, right: 8),
                child: Row(
                  children: [
                    if (!compact) ...[
                      V5VectorIcon(
                        kind: V5IconKind.key,
                        size: 16.5,
                        strokeWidth: 1.75,
                        color: iconColor,
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: TextField(
                        controller: widget.controller,
                        focusNode: widget.focusNode,
                        scrollPadding: const EdgeInsets.only(bottom: 120),
                        keyboardType: TextInputType.visiblePassword,
                        textCapitalization: TextCapitalization.characters,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        enableSuggestions: false,
                        inputFormatters: const [V5AccessCodeFormatter()],
                        contextMenuBuilder:
                            PivoteContextMenu.editableTextBuilder,
                        onChanged: widget.onChanged,
                        onSubmitted: widget.onSubmitted,
                        cursorColor: V5Colors.violet400,
                        cursorWidth: 1.6,
                        style: V5Typography.mono(
                          fontSize: compact ? 12.8 : 13.8,
                          fontWeight: FontWeight.w500,
                          letterSpacing: compact ? 0.8 : 1.25,
                          color: V5Colors.white,
                        ),
                        decoration: InputDecoration(
                          isCollapsed: true,
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          errorBorder: InputBorder.none,
                          focusedErrorBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                          hintText: 'PVT-KJAR-6944-KAB6',
                          hintStyle: V5Typography.mono(
                            fontSize: compact ? 12.8 : 13.8,
                            fontWeight: FontWeight.w500,
                            letterSpacing: compact ? 0.8 : 1.25,
                            color: V5Colors.placeholderMono,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      switchInCurve: V5Motion.springOut,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, anim) => ScaleTransition(
                        scale: anim,
                        child: FadeTransition(opacity: anim, child: child),
                      ),
                      child: _isValid
                          ? Padding(
                              key: const ValueKey<String>('valid_code_badge'),
                              padding: const EdgeInsets.only(right: 6),
                              child: Semantics(
                                label: 'Código válido',
                                child: Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: V5Colors.validBadgeBg,
                                    border: Border.all(
                                      color: V5Colors.validBadgeBorder,
                                      width: 1,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: const V5VectorIcon(
                                    kind: V5IconKind.check,
                                    size: 13,
                                    strokeWidth: 2.8,
                                    color: V5Colors.emerald400,
                                  ),
                                ),
                              ),
                            )
                          : const SizedBox.shrink(
                              key: ValueKey<String>('empty_code_badge'),
                            ),
                    ),
                    _V5PasteButton(onTap: _handlePastePressed),
                  ],
                ),
              ),
            ),
          ),
        ),
        V5InlineErrorText(errorText: widget.errorText),
      ],
    );
  }
}

class _V5PasteButton extends StatefulWidget {
  final VoidCallback onTap;

  const _V5PasteButton({required this.onTap});

  @override
  State<_V5PasteButton> createState() => _V5PasteButtonState();
}

class _V5PasteButtonState extends State<_V5PasteButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.96 : 1.0,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: V5Colors.white.withValues(alpha: _hovered ? 0.13 : 0.07),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: V5Colors.white.withValues(alpha: 0.11),
                width: 1,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              'Pegar',
              style: V5Typography.sans(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: V5Colors.white.withValues(alpha: 0.92),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Campo de Texto Estándar Oscuro con Ícono Vectorial Opcional ──────────────

class V5TextField extends StatefulWidget {
  final String label;
  final String placeholder;
  final TextEditingController controller;
  final FocusNode focusNode;
  final V5IconKind? leadingIcon;
  final V5ShakeController? shakeController;
  final String? errorText;
  final TextInputType keyboardType;
  final TextInputAction textInputAction;
  final TextCapitalization textCapitalization;
  final bool autocorrect;
  final bool autofocus;
  final Iterable<String>? autofillHints;
  final double height;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  const V5TextField({
    super.key,
    required this.label,
    required this.placeholder,
    required this.controller,
    required this.focusNode,
    this.leadingIcon,
    this.shakeController,
    this.errorText,
    this.keyboardType = TextInputType.text,
    this.textInputAction = TextInputAction.next,
    this.textCapitalization = TextCapitalization.none,
    this.autocorrect = false,
    this.autofocus = false,
    this.autofillHints,
    this.height = 49,
    this.onChanged,
    this.onSubmitted,
  });

  @override
  State<V5TextField> createState() => _V5TextFieldState();
}

class _V5TextFieldState extends State<V5TextField> {
  bool _hovered = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focused = widget.focusNode.hasFocus;
    widget.focusNode.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocusChanged);
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted) setState(() => _focused = widget.focusNode.hasFocus);
  }

  @override
  Widget build(BuildContext context) {
    final hasError =
        widget.errorText != null && widget.errorText!.trim().isNotEmpty;

    final Color bgColor;
    final Color borderColor;
    final List<BoxShadow>? boxShadow;
    final Color iconColor;

    if (hasError) {
      bgColor = _focused ? V5Colors.fieldFocus : V5Colors.fieldBg;
      borderColor = V5Colors.errorBorder;
      boxShadow = const [
        BoxShadow(color: V5Colors.errorRing, spreadRadius: 3, blurRadius: 0),
      ];
      iconColor = V5Colors.error400;
    } else if (_focused) {
      bgColor = V5Colors.fieldFocus;
      borderColor = V5Colors.focusBorder;
      boxShadow = const [
        BoxShadow(color: V5Colors.focusRing, spreadRadius: 3, blurRadius: 0),
      ];
      iconColor = V5Colors.violet400;
    } else if (_hovered) {
      bgColor = V5Colors.fieldHover;
      borderColor = V5Colors.fieldBorderHover;
      boxShadow = null;
      iconColor = V5Colors.textMuted;
    } else {
      bgColor = V5Colors.fieldBg;
      borderColor = V5Colors.fieldBorder;
      boxShadow = null;
      iconColor = V5Colors.placeholder;
    }

    Widget inputBox = MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.focusNode.requestFocus(),
        child: AnimatedContainer(
          duration: V5Motion.hover,
          curve: Curves.easeOut,
          height: widget.height,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(12.5),
            border: Border.all(color: borderColor, width: 1),
            boxShadow: boxShadow,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.centerLeft,
          child: Row(
            children: [
              if (widget.leadingIcon != null) ...[
                V5VectorIcon(
                  kind: widget.leadingIcon!,
                  size: 16.5,
                  strokeWidth: 1.75,
                  color: iconColor,
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: widget.focusNode,
                  autofocus: widget.autofocus,
                  scrollPadding: const EdgeInsets.only(bottom: 120),
                  keyboardType: widget.keyboardType,
                  textInputAction: widget.textInputAction,
                  textCapitalization: widget.textCapitalization,
                  autocorrect: widget.autocorrect,
                  enableSuggestions: widget.autocorrect,
                  autofillHints: widget.autofillHints,
                  contextMenuBuilder: PivoteContextMenu.editableTextBuilder,
                  onChanged: widget.onChanged,
                  onSubmitted: widget.onSubmitted,
                  cursorColor: V5Colors.violet400,
                  cursorWidth: 1.6,
                  style: V5Typography.sans(
                    fontSize: 14.2,
                    fontWeight: FontWeight.w400,
                    color: V5Colors.white,
                  ),
                  decoration: InputDecoration(
                    isCollapsed: true,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    focusedErrorBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    hintText: widget.placeholder,
                    hintStyle: V5Typography.sans(
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      color: V5Colors.placeholder,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (widget.shakeController != null) {
      inputBox = V5Shakeable(
        controller: widget.shakeController!,
        child: inputBox,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.label,
          style: V5Typography.sans(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: V5Colors.textLabel,
          ),
        ),
        const SizedBox(height: 6.5),
        inputBox,
        V5InlineErrorText(errorText: widget.errorText),
      ],
    );
  }
}

// ─── Campo de Contraseña con Ícono Candado + Ojo Vectorial + Fortaleza ────────

class V5PasswordField extends StatefulWidget {
  final String label;
  final String placeholder;
  final TextEditingController controller;
  final FocusNode focusNode;
  final V5ShakeController? shakeController;
  final String? errorText;
  final Iterable<String>? autofillHints;
  final TextInputAction textInputAction;
  final bool showStrengthMeter;
  final VoidCallback? onForgotTap;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  const V5PasswordField({
    super.key,
    this.label = 'Contraseña',
    required this.placeholder,
    required this.controller,
    required this.focusNode,
    this.shakeController,
    this.errorText,
    this.autofillHints,
    this.textInputAction = TextInputAction.done,
    this.showStrengthMeter = false,
    this.onForgotTap,
    this.onChanged,
    this.onSubmitted,
  });

  @override
  State<V5PasswordField> createState() => _V5PasswordFieldState();
}

class _V5PasswordFieldState extends State<V5PasswordField> {
  bool _hovered = false;
  bool _focused = false;
  bool _obscured = true;
  bool _eyeHovered = false;
  bool _forgotHovered = false;

  @override
  void initState() {
    super.initState();
    _focused = widget.focusNode.hasFocus;
    widget.focusNode.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocusChanged);
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted) setState(() => _focused = widget.focusNode.hasFocus);
  }

  @override
  Widget build(BuildContext context) {
    final hasError =
        widget.errorText != null && widget.errorText!.trim().isNotEmpty;

    final Color bgColor;
    final Color borderColor;
    final List<BoxShadow>? boxShadow;
    final Color iconColor;

    if (hasError) {
      bgColor = _focused ? V5Colors.fieldFocus : V5Colors.fieldBg;
      borderColor = V5Colors.errorBorder;
      boxShadow = const [
        BoxShadow(color: V5Colors.errorRing, spreadRadius: 3, blurRadius: 0),
      ];
      iconColor = V5Colors.error400;
    } else if (_focused) {
      bgColor = V5Colors.fieldFocus;
      borderColor = V5Colors.focusBorder;
      boxShadow = const [
        BoxShadow(color: V5Colors.focusRing, spreadRadius: 3, blurRadius: 0),
      ];
      iconColor = V5Colors.violet400;
    } else if (_hovered) {
      bgColor = V5Colors.fieldHover;
      borderColor = V5Colors.fieldBorderHover;
      boxShadow = null;
      iconColor = V5Colors.textMuted;
    } else {
      bgColor = V5Colors.fieldBg;
      borderColor = V5Colors.fieldBorder;
      boxShadow = null;
      iconColor = V5Colors.placeholder;
    }

    Widget inputBox = MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.focusNode.requestFocus(),
        child: AnimatedContainer(
          duration: V5Motion.hover,
          curve: Curves.easeOut,
          height: 49,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(12.5),
            border: Border.all(color: borderColor, width: 1),
            boxShadow: boxShadow,
          ),
          padding: const EdgeInsets.only(left: 14, right: 6),
          child: Row(
            children: [
              V5VectorIcon(
                kind: V5IconKind.lock,
                size: 16.5,
                strokeWidth: 1.75,
                color: iconColor,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: widget.focusNode,
                  obscureText: _obscured,
                  scrollPadding: const EdgeInsets.only(bottom: 130),
                  enableSuggestions: false,
                  autocorrect: false,
                  autofillHints: widget.autofillHints,
                  textInputAction: widget.textInputAction,
                  contextMenuBuilder: PivoteContextMenu.editableTextBuilder,
                  onChanged: widget.onChanged,
                  onSubmitted: widget.onSubmitted,
                  cursorColor: V5Colors.violet400,
                  cursorWidth: 1.6,
                  style: V5Typography.sans(
                    fontSize: 14.2,
                    fontWeight: FontWeight.w400,
                    color: V5Colors.white,
                  ),
                  decoration: InputDecoration(
                    isCollapsed: true,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    focusedErrorBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    hintText: widget.placeholder,
                    hintStyle: V5Typography.sans(
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      color: V5Colors.placeholder,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Semantics(
                button: true,
                label: _obscured ? 'Mostrar contraseña' : 'Ocultar contraseña',
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  onEnter: (_) => setState(() => _eyeHovered = true),
                  onExit: (_) => setState(() => _eyeHovered = false),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _obscured = !_obscured);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: _eyeHovered
                            ? V5Colors.white.withValues(alpha: 0.07)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      alignment: Alignment.center,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 160),
                        transitionBuilder: (child, anim) => FadeTransition(
                          opacity: anim,
                          child: ScaleTransition(
                            scale: Tween<double>(begin: 0.86, end: 1.0)
                                .animate(anim),
                            child: child,
                          ),
                        ),
                        child: V5VectorIcon(
                          key: ValueKey<bool>(_obscured),
                          kind: _obscured ? V5IconKind.eyeOff : V5IconKind.eye,
                          size: 18,
                          strokeWidth: 1.8,
                          color: _eyeHovered
                              ? V5Colors.white
                              : V5Colors.textMuted,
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
    );

    if (widget.shakeController != null) {
      inputBox = V5Shakeable(
        controller: widget.shakeController!,
        child: inputBox,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.onForgotTap != null)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  widget.label,
                  style: V5Typography.sans(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: V5Colors.textLabel,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => setState(() => _forgotHovered = true),
                onExit: (_) => setState(() => _forgotHovered = false),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    widget.onForgotTap!();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      '¿Olvidaste tu contraseña?',
                      style: V5Typography.sans(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: _forgotHovered
                            ? V5Colors.violet200
                            : V5Colors.violet300,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          )
        else
          Text(
            widget.label,
            style: V5Typography.sans(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: V5Colors.textLabel,
            ),
          ),
        const SizedBox(height: 6.5),
        inputBox,
        if (widget.showStrengthMeter) ...[
          const SizedBox(height: 10),
          V5PasswordStrengthMeter(controller: widget.controller),
        ],
        V5InlineErrorText(
          errorText: widget.errorText,
          padding: EdgeInsets.only(top: widget.showStrengthMeter ? 4 : 6),
        ),
      ],
    );
  }
}

/// Medidor en tiempo real de fortaleza de contraseña (3 segmentos + punto de
/// estado + etiqueta dinámica en español + badge lateral).
class V5PasswordStrengthMeter extends StatefulWidget {
  final TextEditingController controller;

  const V5PasswordStrengthMeter({
    super.key,
    required this.controller,
  });

  @override
  State<V5PasswordStrengthMeter> createState() =>
      _V5PasswordStrengthMeterState();
}

class _V5PasswordStrengthMeterState extends State<V5PasswordStrengthMeter> {
  String _val = '';

  @override
  void initState() {
    super.initState();
    _val = widget.controller.text;
    widget.controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted && widget.controller.text != _val) {
      setState(() => _val = widget.controller.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final len = _val.length;
    final inactiveBar = V5Colors.white.withValues(alpha: 0.10);

    Color bar1 = inactiveBar;
    Color bar2 = inactiveBar;
    Color bar3 = inactiveBar;
    Color dotColor = V5Colors.dotInactive;
    Color reqTextColor = V5Colors.textMuted;
    String reqLabel = 'Debe tener al menos 8 caracteres.';
    String badgeLabel = '';
    Color badgeColor = Colors.transparent;

    if (len > 0 && len < 8) {
      final remaining = 8 - len;
      bar1 = V5Colors.amber400.withValues(alpha: 0.85);
      dotColor = V5Colors.amber400;
      reqTextColor = V5Colors.textCheckbox;
      reqLabel = remaining == 1
          ? 'Falta 1 carácter para el mínimo.'
          : 'Faltan $remaining caracteres para el mínimo.';
      badgeLabel = 'Corta';
      badgeColor = V5Colors.amber400;
    } else if (len >= 8) {
      var score = 1;
      final hasMixedCase =
          RegExp(r'[a-z]').hasMatch(_val) && RegExp(r'[A-Z]').hasMatch(_val);
      final hasNumber = RegExp(r'\d').hasMatch(_val);
      final hasSymbol = RegExp(r'[^A-Za-z0-9]').hasMatch(_val);

      if ((hasMixedCase && hasNumber) || len >= 10) score = 2;
      if (len >= 10 && hasMixedCase && (hasNumber || hasSymbol)) score = 3;

      dotColor = V5Colors.emerald400;
      reqTextColor = V5Colors.emerald400;
      reqLabel = 'Requisito de 8 caracteres cumplido.';

      if (score == 1) {
        bar1 = V5Colors.emerald400.withValues(alpha: 0.85);
        badgeLabel = 'Válida';
        badgeColor = V5Colors.emerald400;
      } else if (score == 2) {
        bar1 = V5Colors.emerald400;
        bar2 = V5Colors.emerald400;
        badgeLabel = 'Buena';
        badgeColor = V5Colors.emerald400;
      } else {
        bar1 = V5Colors.emerald400;
        bar2 = V5Colors.emerald400;
        bar3 = V5Colors.emerald400;
        badgeLabel = 'Fuerte';
        badgeColor = V5Colors.emerald300;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(child: _StrengthSegment(color: bar1)),
            const SizedBox(width: 6),
            Expanded(child: _StrengthSegment(color: bar2)),
            const SizedBox(width: 6),
            Expanded(child: _StrengthSegment(color: bar3)),
          ],
        ),
        const SizedBox(height: 6.5),
        Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: dotColor,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 200),
                style: V5Typography.sans(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  color: reqTextColor,
                ),
                child: Text(reqLabel),
              ),
            ),
            if (badgeLabel.isNotEmpty) ...[
              const SizedBox(width: 8),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 200),
                style: V5Typography.sans(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: badgeColor,
                ),
                child: Text(badgeLabel),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _StrengthSegment extends StatelessWidget {
  final Color color;

  const _StrengthSegment({required this.color});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      height: 3.2,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
      ),
    );
  }
}

// ─── Checkbox personalizado accesible de Pivote v5.0 ─────────────────────────

class V5Checkbox extends StatefulWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool hasError;

  const V5Checkbox({
    super.key,
    required this.value,
    required this.onChanged,
    this.hasError = false,
  });

  @override
  State<V5Checkbox> createState() => _V5CheckboxState();
}

class _V5CheckboxState extends State<V5Checkbox> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final checked = widget.value;

    final Color bg;
    final Color border;
    final List<BoxShadow>? shadow;

    if (checked) {
      bg = V5Colors.violet600;
      border = V5Colors.violet500;
      shadow = const [
        BoxShadow(
          color: Color(0x999333EA),
          blurRadius: 10,
          spreadRadius: -2,
          offset: Offset(0, 2),
        ),
      ];
    } else if (widget.hasError) {
      bg = V5Colors.fieldBg;
      border = const Color(0xD9F87171);
      shadow = const [
        BoxShadow(
          color: Color(0x2EEF4444),
          spreadRadius: 3,
          blurRadius: 0,
        ),
      ];
    } else if (_hovered) {
      bg = V5Colors.checkboxHoverBg;
      border = V5Colors.violet400.withValues(alpha: 0.65);
      shadow = null;
    } else {
      bg = V5Colors.fieldBg;
      border = V5Colors.checkboxBorder;
      shadow = null;
    }

    return Semantics(
      checked: checked,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.selectionClick();
            widget.onChanged(!checked);
          },
          child: AnimatedContainer(
            duration: V5Motion.hover,
            curve: V5Motion.springOut,
            width: 19,
            height: 19,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: border, width: 1),
              boxShadow: shadow,
            ),
            alignment: Alignment.center,
            child: AnimatedScale(
              scale: checked ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 160),
              curve: V5Motion.springOut,
              child: const V5VectorIcon(
                kind: V5IconKind.check,
                size: 11.5,
                strokeWidth: 3.0,
                color: V5Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fila de aceptación de Términos de servicio y Política de privacidad con
/// enlaces subrayados independientes que abren el Sheet legal moderno.
class V5TermsAgreementField extends StatefulWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final String? errorText;
  final V5ShakeController shakeController;
  final ValueChanged<V5LegalTab> onOpenLegal;

  const V5TermsAgreementField({
    super.key,
    required this.value,
    required this.onChanged,
    required this.shakeController,
    required this.onOpenLegal,
    this.errorText,
  });

  @override
  State<V5TermsAgreementField> createState() => _V5TermsAgreementFieldState();
}

class _V5TermsAgreementFieldState extends State<V5TermsAgreementField> {
  late final TapGestureRecognizer _termsTap;
  late final TapGestureRecognizer _privacyTap;
  late final TapGestureRecognizer _labelTap1;
  late final TapGestureRecognizer _labelTap2;

  @override
  void initState() {
    super.initState();
    _termsTap = TapGestureRecognizer()
      ..onTap = () {
        HapticFeedback.selectionClick();
        widget.onOpenLegal(V5LegalTab.terms);
      };
    _privacyTap = TapGestureRecognizer()
      ..onTap = () {
        HapticFeedback.selectionClick();
        widget.onOpenLegal(V5LegalTab.privacy);
      };
    _labelTap1 = TapGestureRecognizer()
      ..onTap = () {
        HapticFeedback.selectionClick();
        widget.onChanged(!widget.value);
      };
    _labelTap2 = TapGestureRecognizer()
      ..onTap = () {
        HapticFeedback.selectionClick();
        widget.onChanged(!widget.value);
      };
  }

  @override
  void dispose() {
    _termsTap.dispose();
    _privacyTap.dispose();
    _labelTap1.dispose();
    _labelTap2.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasError =
        widget.errorText != null && widget.errorText!.trim().isNotEmpty;

    final baseStyle = V5Typography.sans(
      fontSize: 13,
      fontWeight: FontWeight.w400,
      height: 1.55,
      color: V5Colors.textCheckbox,
    );

    final linkStyle = V5Typography.sans(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      height: 1.55,
      color: V5Colors.white,
      decoration: TextDecoration.underline,
      decorationColor: V5Colors.violet300.withValues(alpha: 0.55),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: V5Shakeable(
                controller: widget.shakeController,
                child: V5Checkbox(
                  value: widget.value,
                  onChanged: widget.onChanged,
                  hasError: hasError,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: baseStyle,
                  children: [
                    TextSpan(
                      text: 'Acepto los ',
                      recognizer: _labelTap1,
                    ),
                    TextSpan(
                      text: 'Términos de servicio',
                      style: linkStyle,
                      recognizer: _termsTap,
                    ),
                    TextSpan(
                      text: ' y la ',
                      recognizer: _labelTap2,
                    ),
                    TextSpan(
                      text: 'Política de privacidad',
                      style: linkStyle,
                      recognizer: _privacyTap,
                    ),
                    const TextSpan(text: '.'),
                  ],
                ),
              ),
            ),
          ],
        ),
        V5InlineErrorText(
          errorText: widget.errorText,
          padding: const EdgeInsets.only(top: 6, left: 31),
        ),
      ],
    );
  }
}

/// Fila interactiva para "Mantener sesión iniciada" en Login.
class V5RememberSessionRow extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const V5RememberSessionRow({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onChanged(!value);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IgnorePointer(
                child: V5Checkbox(
                  value: value,
                  onChanged: onChanged,
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  'Mantener sesión iniciada',
                  style: V5Typography.sans(
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                    color: V5Colors.textCheckbox,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Botón Principal CTA de Alto Contraste (Blanco sobre Obsidiana) ──────────

class V5PrimaryButton extends StatefulWidget {
  final String label;
  final String loadingLabel;
  final bool isLoading;
  final VoidCallback onTap;
  final double height;
  final double borderRadius;
  final double fontSize;
  final Widget? trailingIcon;

  const V5PrimaryButton({
    super.key,
    required this.label,
    this.loadingLabel = 'Procesando...',
    this.isLoading = false,
    required this.onTap,
    this.height = 51,
    this.borderRadius = 13.5,
    this.fontSize = 15,
    this.trailingIcon,
  });

  @override
  State<V5PrimaryButton> createState() => _V5PrimaryButtonState();
}

class _V5PrimaryButtonState extends State<V5PrimaryButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final disabled = widget.isLoading;

    return MouseRegion(
      cursor: disabled ? SystemMouseCursors.forbidden : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) {
          if (!disabled) setState(() => _pressed = true);
        },
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: () {
          if (!disabled) {
            HapticFeedback.mediumImpact();
            widget.onTap();
          }
        },
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 160),
          opacity: disabled ? 0.78 : 1.0,
          child: AnimatedScale(
            scale: _pressed && !disabled ? 0.984 : 1.0,
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: V5Motion.hover,
              width: double.infinity,
              height: widget.height,
              decoration: BoxDecoration(
                color: _hovered && !disabled
                    ? V5Colors.ctaBgHover
                    : V5Colors.ctaBg,
                borderRadius: BorderRadius.circular(widget.borderRadius),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x47FFFFFF),
                    blurRadius: 24,
                    spreadRadius: -8,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: widget.isLoading
                    ? Row(
                        key: const ValueKey<String>('v5_btn_loading'),
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const V5Spinner(
                            size: 16,
                            strokeWidth: 2.2,
                            color: V5Colors.ctaText,
                          ),
                          const SizedBox(width: 9),
                          Text(
                            widget.loadingLabel,
                            style: V5Typography.sans(
                              fontSize: widget.fontSize,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.15,
                              color: V5Colors.ctaText,
                            ),
                          ),
                        ],
                      )
                    : Row(
                        key: ValueKey<String>('v5_btn_${widget.label}'),
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.label,
                            style: V5Typography.sans(
                              fontSize: widget.fontSize,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.15,
                              color: V5Colors.ctaText,
                            ),
                          ),
                          if (widget.trailingIcon != null) ...[
                            const SizedBox(width: 8),
                            widget.trailingIcon!,
                          ],
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Enlace inferior de cambio de vista ("¿Ya tienes una cuenta? Iniciar sesión") ─

class V5SwitchAuthLink extends StatefulWidget {
  final String prompt;
  final String actionText;
  final VoidCallback onTap;

  const V5SwitchAuthLink({
    super.key,
    required this.prompt,
    required this.actionText,
    required this.onTap,
  });

  @override
  State<V5SwitchAuthLink> createState() => _V5SwitchAuthLinkState();
}

class _V5SwitchAuthLinkState extends State<V5SwitchAuthLink> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 5,
      runSpacing: 4,
      children: [
        Text(
          widget.prompt,
          textAlign: TextAlign.center,
          style: V5Typography.sans(
            fontSize: 13.5,
            fontWeight: FontWeight.w400,
            color: V5Colors.textMuted,
          ),
        ),
        MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.selectionClick();
              widget.onTap();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 3),
              child: Text(
                widget.actionText,
                style: V5Typography.sans(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: _hovered ? V5Colors.violet300 : V5Colors.white,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Sistema de Bottom Sheets Modernos de Pivote v5.0 ────────────────────────

enum V5LegalTab { terms, privacy }

Future<T?> showV5BottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool enableDrag = true,
}) {
  FocusScope.of(context).unfocus();
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    enableDrag: enableDrag,
    isDismissible: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0xC2000000),
    sheetAnimationStyle: const AnimationStyle(
      duration: V5Motion.modalIn,
      reverseDuration: Duration(milliseconds: 240),
      curve: V5Motion.sheetSpring,
      reverseCurve: Curves.easeInCubic,
    ),
    builder: (sheetCtx) => Theme(
      data: AppTheme.darkTheme,
      child: builder(sheetCtx),
    ),
  );
}

/// Contenedor estructural de Bottom Sheet moderno para Pivote v5.0:
/// - Barra de arrastre superior (`drag handle`)
/// - Resplandor radial violeta sutil en la corona del sheet
/// - Adaptación en vivo y sin saltos al teclado (`MediaQuery.viewInsetsOf`)
/// - En tablets/escritorio (`>= 560px`), se centra con margen flotante elegante.
class _V5SheetContainer extends StatelessWidget {
  final double maxWidth;
  final double? maxHeight;
  final Widget child;
  final bool padForKeyboard;

  const _V5SheetContainer({
    required this.maxWidth,
    this.maxHeight,
    required this.child,
    this.padForKeyboard = false,
  });

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final bottomKeyboard =
        padForKeyboard ? MediaQuery.viewInsetsOf(context).bottom : 0.0;
    final isFloatingWide = screenWidth >= 560;

    final borderRadius = isFloatingWide
        ? BorderRadius.circular(24)
        : const BorderRadius.vertical(top: Radius.circular(26));

    Widget sheet = Container(
      decoration: BoxDecoration(
        color: V5Colors.modalBg,
        borderRadius: borderRadius,
        border: Border.all(color: V5Colors.modalBorder, width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0xE6000000),
            blurRadius: 60,
            offset: Offset(0, -10),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // Resplandor ambiental violeta sutil en el borde superior del sheet
          Positioned(
            top: -70,
            left: 0,
            right: 0,
            height: 160,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.0, -0.4),
                    radius: 1.05,
                    colors: [
                      V5Colors.violet500.withValues(alpha: 0.18),
                      V5Colors.violet700.withValues(alpha: 0.05),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.55, 1.0],
                  ),
                ),
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Indicador de arrastre (Drag Handle)
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 4),
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: V5Colors.white.withValues(alpha: 0.20),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              Flexible(child: child),
            ],
          ),
        ],
      ),
    );

    if (maxHeight != null) {
      sheet = ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight!),
        child: sheet,
      );
    } else {
      sheet = ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: sheet,
      );
    }

    return Padding(
      padding: EdgeInsets.only(
        left: isFloatingWide ? 20 : 0,
        right: isFloatingWide ? 20 : 0,
        bottom: bottomKeyboard + (isFloatingWide ? 14 : 0),
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        heightFactor: 1.0,
        child: sheet,
      ),
    );
  }
}

/// Sheet 1: Términos de servicio y Política de privacidad con control segmentado
/// deslizante y datos 100% reales de la arquitectura de Pivote.
class V5LegalModal extends StatefulWidget {
  final V5LegalTab initialTab;
  final VoidCallback onAccepted;

  const V5LegalModal({
    super.key,
    required this.initialTab,
    required this.onAccepted,
  });

  static Future<void> show({
    required BuildContext context,
    required V5LegalTab initialTab,
    required VoidCallback onAccepted,
  }) {
    return showV5BottomSheet<void>(
      context: context,
      builder: (_) => V5LegalModal(
        initialTab: initialTab,
        onAccepted: onAccepted,
      ),
    );
  }

  @override
  State<V5LegalModal> createState() => _V5LegalModalState();
}

class _V5LegalModalState extends State<V5LegalModal> {
  late V5LegalTab _activeTab;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab;
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _selectTab(V5LegalTab next) {
    if (_activeTab == next) return;
    HapticFeedback.selectionClick();
    setState(() => _activeTab = next);
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 220),
        curve: V5Motion.springOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final maxHeight = media.size.height * 0.87;
    final bottomSafe = media.padding.bottom;
    final horizontalPad = media.size.width >= 640 ? 24.0 : 20.0;
    final isTerms = _activeTab == V5LegalTab.terms;

    return _V5SheetContainer(
      maxWidth: 560,
      maxHeight: maxHeight,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Encabezado del Sheet Legal
          Padding(
            padding: EdgeInsets.fromLTRB(horizontalPad, 10, horizontalPad, 14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: V5Colors.violet500.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: V5Colors.violet400.withValues(alpha: 0.28),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: V5VectorIcon(
                    kind: isTerms ? V5IconKind.fileText : V5IconKind.shield,
                    size: 19,
                    strokeWidth: 1.85,
                    color: V5Colors.violet300,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isTerms
                            ? 'Términos de servicio'
                            : 'Política de privacidad',
                        style: V5Typography.sans(
                          fontSize: 17.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.3,
                          color: V5Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Pivote v5.0 · Vigente desde noviembre de 2026',
                        style: V5Typography.sans(
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          color: V5Colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                _V5SheetIconCloseBtn(
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),

          // Control segmentado animado (Términos <-> Privacidad)
          Padding(
            padding: EdgeInsets.fromLTRB(horizontalPad, 0, horizontalPad, 14),
            child: Container(
              height: 40,
              padding: const EdgeInsets.all(3.5),
              decoration: BoxDecoration(
                color: V5Colors.sheetSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: V5Colors.white.withValues(alpha: 0.08),
                ),
              ),
              child: Stack(
                children: [
                  AnimatedAlign(
                    duration: const Duration(milliseconds: 240),
                    curve: V5Motion.springOut,
                    alignment: isTerms
                        ? Alignment.centerLeft
                        : Alignment.centerRight,
                    child: FractionallySizedBox(
                      widthFactor: 0.5,
                      heightFactor: 1.0,
                      child: Container(
                        decoration: BoxDecoration(
                          color: V5Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: V5Colors.white.withValues(alpha: 0.10),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _selectTab(V5LegalTab.terms),
                          child: Center(
                            child: Text(
                              'Términos de servicio',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: V5Typography.sans(
                                fontSize: 12.5,
                                fontWeight: isTerms
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: isTerms
                                    ? V5Colors.white
                                    : V5Colors.textMuted,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _selectTab(V5LegalTab.privacy),
                          child: Center(
                            child: Text(
                              'Política de privacidad',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: V5Typography.sans(
                                fontSize: 12.5,
                                fontWeight: !isTerms
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: !isTerms
                                    ? V5Colors.white
                                    : V5Colors.textMuted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const Divider(height: 1, thickness: 1, color: V5Colors.subtleDivider),

          // Cuerpo desplazable con datos reales de Pivote
          Flexible(
            child: RawScrollbar(
              controller: _scrollController,
              thumbVisibility: true,
              thickness: 5,
              radius: const Radius.circular(999),
              thumbColor: V5Colors.white.withValues(alpha: 0.16),
              padding: const EdgeInsets.only(right: 4, top: 8, bottom: 8),
              child: SingleChildScrollView(
                controller: _scrollController,
                physics: const ClampingScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  horizontalPad,
                  18,
                  horizontalPad,
                  20,
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: V5Motion.springOut,
                  child: isTerms
                      ? const _TermsLegalBody(
                          key: ValueKey<String>('legal_terms_real'),
                        )
                      : const _PrivacyLegalBody(
                          key: ValueKey<String>('legal_privacy_real'),
                        ),
                ),
              ),
            ),
          ),

          // Pie fijo del Sheet con acciones
          Container(
            padding: EdgeInsets.fromLTRB(
              horizontalPad,
              14,
              horizontalPad,
              14 + bottomSafe,
            ),
            decoration: BoxDecoration(
              color: V5Colors.sheetSurface.withValues(alpha: 0.75),
              border: const Border(
                top: BorderSide(color: V5Colors.subtleDivider, width: 1),
              ),
            ),
            child: Row(
              children: [
                _V5SheetSecondaryBtn(
                  label: 'Cerrar',
                  height: 44,
                  onTap: () => Navigator.of(context).pop(),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: V5PrimaryButton(
                    label: 'Entendido y aceptar',
                    height: 44,
                    borderRadius: 12,
                    fontSize: 13.8,
                    onTap: () {
                      widget.onAccepted();
                      Navigator.of(context).pop();
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TermsLegalBody extends StatelessWidget {
  const _TermsLegalBody({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _LegalHighlightChip(label: 'Acceso privado por código'),
            _LegalHighlightChip(label: 'Control de dispositivos'),
            _LegalHighlightChip(label: 'TV, Radio y Fútbol en vivo'),
          ],
        ),
        const SizedBox(height: 16),
        Text.rich(
          TextSpan(
            style: V5Typography.sans(
              fontSize: 13.5,
              height: 1.58,
              color: V5Colors.textModalBody,
            ),
            children: [
              const TextSpan(text: 'Bienvenido a '),
              TextSpan(
                text: 'Pivote',
                style: V5Typography.sans(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  height: 1.58,
                  color: V5Colors.white,
                ),
              ),
              const TextSpan(
                text:
                    '. Estos términos regulan el acceso y uso de nuestra aplicación de señales de TV en vivo, emisoras de radio en segundo plano y seguimiento deportivo en tiempo real.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const _LegalSectionCard(
          number: '01',
          title: 'Registro privado y código de acceso',
          body:
              'El alta de nuevas cuentas requiere un código de invitación válido y de un solo uso (formato PVT-XXXX-XXXX-XXXX). Según el tipo de invitación emitida, tu cuenta puede habilitarse de inmediato o quedar sujeta a activación por parte del administrador.',
        ),
        const SizedBox(height: 12),
        const _LegalSectionCard(
          number: '02',
          title: 'Planes, vigencia y renovación',
          body:
              'El acceso al catálogo en vivo depende de contar con un estado activo y vigencia al día (planes Standard o VIP). Si el período de tu suscripción vence o la cuenta es pausada desde administración, la sesión se cerrará de forma automática y segura hasta su renovación.',
        ),
        const SizedBox(height: 12),
        const _LegalSectionCard(
          number: '03',
          title: 'Dispositivos vinculados e intransferibilidad',
          body:
              'Tu cuenta es personal e intransferible y cuenta con un cupo máximo de equipos autorizados. Al iniciar sesión vinculamos el dispositivo actual; si cambias de teléfono o alcanzas el límite permitido, deberás solicitar el restablecimiento de equipos al administrador.',
        ),
        const SizedBox(height: 12),
        const _LegalSectionCard(
          number: '04',
          title: 'Uso personal permitido y propiedad intelectual',
          body:
              'Pivote se otorga exclusivamente para visualización personal y privada. Queda prohibida la retransmisión pública, reventa de accesos, extracción automatizada de enlaces de streaming o alteración del cliente. Las señales, logotipos de canales, radios y torneos pertenecen a sus respectivos titulares.',
        ),
      ],
    );
  }
}

class _PrivacyLegalBody extends StatelessWidget {
  const _PrivacyLegalBody({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _LegalHighlightChip(label: 'Cifrado TLS + Firebase Auth'),
            _LegalHighlightChip(label: 'Sin venta de datos'),
            _LegalHighlightChip(label: 'Historial controlable'),
          ],
        ),
        const SizedBox(height: 16),
        Text.rich(
          TextSpan(
            style: V5Typography.sans(
              fontSize: 13.5,
              height: 1.58,
              color: V5Colors.textModalBody,
            ),
            children: [
              const TextSpan(text: 'En '),
              TextSpan(
                text: 'Pivote',
                style: V5Typography.sans(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  height: 1.58,
                  color: V5Colors.white,
                ),
              ),
              const TextSpan(
                text:
                    ' recolectamos únicamente los datos indispensables para autenticar tu membresía, proteger el cupo de tus equipos y sincronizar tus preferencias.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const _LegalSectionCard(
          number: '01',
          title: 'Datos de cuenta y equipo autorizado',
          body:
              'Almacenamos tu nombre, apellido, correo electrónico, código de invitación asociado, vigencia de plan e identificadores técnicos del dispositivo autorizado (modelo, sistema operativo e identificador anónimo de app) para impedir accesos no autorizados.',
        ),
        const SizedBox(height: 12),
        const _LegalSectionCard(
          number: '02',
          title: 'Favoritos, agenda de fútbol e historial',
          body:
              'Tus canales y radios favoritos, tus equipos y ligas seguidas, tu foto de perfil opcional y el historial de reproducción se sincronizan de forma privada en Cloud Firestore para que conserves tu configuración al reinstalar la app. Puedes pausar el registro de historial en cualquier momento desde Perfil → Privacidad y seguridad.',
        ),
        const SizedBox(height: 12),
        const _LegalSectionCard(
          number: '03',
          title: 'Alertas deportivas y notificaciones (FCM)',
          body:
              'Si habilitas las notificaciones en tu dispositivo, registramos el token de Firebase Cloud Messaging exclusivamente para enviarte avisos de inicio de partidos seguidos y novedades operativas de tu cuenta.',
        ),
        const SizedBox(height: 12),
        const _LegalSectionCard(
          number: '04',
          title: 'Seguridad criptográfica y tus derechos',
          body:
              'Tus credenciales son gestionadas mediante Firebase Authentication bajo cifrado unidireccional y conexiones TLS seguras. Nunca vendemos ni cedemos tu información a anunciantes ni terceros. Puedes editar tu perfil, borrar tu caché local o solicitar al administrador la eliminación definitiva de tu cuenta.',
        ),
      ],
    );
  }
}

class _LegalHighlightChip extends StatelessWidget {
  final String label;

  const _LegalHighlightChip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: V5Colors.violet500.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: V5Colors.violet400.withValues(alpha: 0.25),
        ),
      ),
      child: Text(
        label,
        style: V5Typography.sans(
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
          color: V5Colors.violet200,
        ),
      ),
    );
  }
}

class _LegalSectionCard extends StatelessWidget {
  final String number;
  final String title;
  final String body;

  const _LegalSectionCard({
    required this.number,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: V5Colors.sheetSurface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: V5Colors.white.withValues(alpha: 0.07),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: V5Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  number,
                  style: V5Typography.mono(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: V5Colors.violet300,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: V5Typography.sans(
                    fontSize: 13.8,
                    fontWeight: FontWeight.w600,
                    color: V5Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style: V5Typography.sans(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              height: 1.56,
              color: V5Colors.textModalBody,
            ),
          ),
        ],
      ),
    );
  }
}

/// Sheet 2: Recuperar contraseña en formato Bottom Sheet moderno, 100% adaptable
/// al teclado (`MediaQuery.viewInsetsOf`) y con transición a estado de éxito.
class V5ForgotPasswordModal extends StatefulWidget {
  final String initialEmail;
  final BuildContext hostContext;

  const V5ForgotPasswordModal({
    super.key,
    required this.initialEmail,
    required this.hostContext,
  });

  static Future<void> show({
    required BuildContext context,
    required String initialEmail,
  }) {
    return showV5BottomSheet<void>(
      context: context,
      builder: (_) => V5ForgotPasswordModal(
        initialEmail: initialEmail,
        hostContext: context,
      ),
    );
  }

  @override
  State<V5ForgotPasswordModal> createState() => _V5ForgotPasswordModalState();
}

class _V5ForgotPasswordModalState extends State<V5ForgotPasswordModal> {
  late final TextEditingController _emailCtrl;
  final FocusNode _emailFocus = FocusNode();
  final V5ShakeController _shakeCtrl = V5ShakeController();

  bool _isSending = false;
  bool _sentSuccess = false;
  String _dispatchedEmail = '';
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _emailCtrl = TextEditingController(text: widget.initialEmail.trim());
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _emailFocus.dispose();
    super.dispose();
  }

  Future<void> _submitReset() async {
    if (_isSending) return;

    final email = _emailCtrl.text.trim().toLowerCase();
    if (email.isEmpty || !UserModel.isValidEmail(email)) {
      setState(() => _errorText = 'Ingresa un correo electrónico válido.');
      unawaited(HapticFeedback.heavyImpact());
      _shakeCtrl.shake();
      _emailFocus.requestFocus();
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _isSending = true;
      _errorText = null;
    });

    try {
      await AuthService.sendPasswordResetEmail(email);
      if (!mounted) return;
      unawaited(HapticFeedback.mediumImpact());
      setState(() {
        _isSending = false;
        _sentSuccess = true;
        _dispatchedEmail = email;
      });
    } catch (e) {
      if (!mounted) return;
      unawaited(HapticFeedback.heavyImpact());
      _shakeCtrl.shake();
      setState(() {
        _isSending = false;
        _errorText = AuthService.getErrorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final bottomSafe = media.padding.bottom;
    final hPad = media.size.width >= 640 ? 24.0 : 20.0;

    return _V5SheetContainer(
      maxWidth: 480,
      padForKeyboard: true,
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 20 + bottomSafe),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: V5Motion.springOut,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            switchInCurve: V5Motion.springOut,
            child: _sentSuccess
                ? _buildSentState(context)
                : _buildFormState(context),
          ),
        ),
      ),
    );
  }

  Widget _buildFormState(BuildContext context) {
    return Column(
      key: const ValueKey<String>('forgot_sheet_form'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: V5Colors.violet500.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: V5Colors.violet400.withValues(alpha: 0.30),
                ),
              ),
              alignment: Alignment.center,
              child: const V5VectorIcon(
                kind: V5IconKind.mail,
                size: 19,
                strokeWidth: 1.85,
                color: V5Colors.violet300,
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Recuperar contraseña',
                    style: V5Typography.sans(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.35,
                      color: V5Colors.white,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Te enviaremos un enlace seguro para crear una nueva contraseña en Pivote.',
                    style: V5Typography.sans(
                      fontSize: 13,
                      fontWeight: FontWeight.w400,
                      height: 1.45,
                      color: V5Colors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _V5SheetIconCloseBtn(
              onTap: () {
                if (!_isSending) Navigator.of(context).pop();
              },
            ),
          ],
        ),
        const SizedBox(height: 20),
        V5TextField(
          label: 'Correo electrónico de tu cuenta',
          placeholder: 'Ej. nombre@correo.com',
          controller: _emailCtrl,
          focusNode: _emailFocus,
          leadingIcon: V5IconKind.mail,
          autofocus: true,
          shakeController: _shakeCtrl,
          errorText: _errorText,
          height: 50,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.send,
          autofillHints: const [AutofillHints.email],
          onChanged: (_) {
            if (_errorText != null) {
              setState(() => _errorText = null);
            }
          },
          onSubmitted: (_) => _submitReset(),
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            _V5SheetSecondaryBtn(
              label: 'Cancelar',
              height: 48,
              onTap: () {
                if (!_isSending) Navigator.of(context).pop();
              },
            ),
            const SizedBox(width: 10),
            Expanded(
              child: V5PrimaryButton(
                label: 'Enviar enlace',
                loadingLabel: 'Enviando...',
                isLoading: _isSending,
                height: 48,
                borderRadius: 12.5,
                fontSize: 14.5,
                onTap: _submitReset,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSentState(BuildContext context) {
    return Column(
      key: const ValueKey<String>('forgot_sheet_sent'),
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 6),
        Container(
          width: 58,
          height: 58,
          decoration: BoxDecoration(
            color: V5Colors.validBadgeBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: V5Colors.validBadgeBorder),
          ),
          alignment: Alignment.center,
        child: const V5VectorIcon(
          kind: V5IconKind.mailCheck,
          size: 26,
          strokeWidth: 1.9,
          color: V5Colors.emerald400,
        ),
        ),
        const SizedBox(height: 16),
        Text(
          'Enlace enviado a tu correo',
          textAlign: TextAlign.center,
          style: V5Typography.sans(
            fontSize: 19,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.35,
            color: V5Colors.white,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: V5Colors.sheetSurface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: V5Colors.fieldBorder),
          ),
          child: Text(
            _dispatchedEmail,
            style: V5Typography.mono(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: V5Colors.violet200,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Abre el mensaje que te enviamos para restablecer tu contraseña. Si no aparece en unos minutos, revisa la carpeta de Spam o Promociones.',
          textAlign: TextAlign.center,
          style: V5Typography.sans(
            fontSize: 13.2,
            fontWeight: FontWeight.w400,
            height: 1.52,
            color: V5Colors.textModalBody,
          ),
        ),
        const SizedBox(height: 22),
        V5PrimaryButton(
          label: 'Listo',
          height: 48,
          borderRadius: 12.5,
          fontSize: 14.5,
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _V5SheetIconCloseBtn extends StatefulWidget {
  final VoidCallback onTap;

  const _V5SheetIconCloseBtn({required this.onTap});

  @override
  State<_V5SheetIconCloseBtn> createState() => _V5SheetIconCloseBtnState();
}

class _V5SheetIconCloseBtnState extends State<_V5SheetIconCloseBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: _hovered
                ? V5Colors.white.withValues(alpha: 0.10)
                : V5Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: V5Colors.white.withValues(alpha: 0.07),
            ),
          ),
          alignment: Alignment.center,
          child: V5VectorIcon(
            kind: V5IconKind.close,
            size: 16,
            strokeWidth: 2.0,
            color: _hovered ? V5Colors.white : V5Colors.textMuted,
          ),
        ),
      ),
    );
  }
}

class _V5SheetSecondaryBtn extends StatefulWidget {
  final String label;
  final VoidCallback onTap;
  final double height;

  const _V5SheetSecondaryBtn({
    required this.label,
    required this.onTap,
    this.height = 44,
  });

  @override
  State<_V5SheetSecondaryBtn> createState() => _V5SheetSecondaryBtnState();
}

class _V5SheetSecondaryBtnState extends State<_V5SheetSecondaryBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: widget.height,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            color: _hovered
                ? V5Colors.white.withValues(alpha: 0.09)
                : V5Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(12.5),
            border: Border.all(
              color: V5Colors.white.withValues(alpha: 0.09),
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            widget.label,
            style: V5Typography.sans(
              fontSize: 13.8,
              fontWeight: FontWeight.w500,
              color: _hovered ? V5Colors.white : V5Colors.textModalBody,
            ),
          ),
        ),
      ),
    );
  }
}
