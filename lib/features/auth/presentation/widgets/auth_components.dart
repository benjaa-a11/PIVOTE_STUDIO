import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

    // Mapear cantidad de caracteres alfanuméricos previos al índice exacto formateado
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
        // Reproduce @keyframes fieldShake: 0, -3px (25%), +3px (50%), -3px (75%), 0 (100%)
        final t = _anim.value;
        double dx = 0.0;
        if (t > 0.0 && t < 1.0) {
          dx = -math.sin(t * math.pi * 4) * 3.0 * (1.0 - (t * 0.25));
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
      duration: const Duration(milliseconds: 180),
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

    if (hasError) {
      bgColor = _focused ? V5Colors.fieldFocus : V5Colors.fieldBg;
      borderColor = V5Colors.errorBorder;
      boxShadow = const [
        BoxShadow(color: V5Colors.errorRing, spreadRadius: 3, blurRadius: 0),
      ];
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
    } else if (_isValid) {
      bgColor = _hovered ? V5Colors.fieldHover : V5Colors.fieldBg;
      borderColor = V5Colors.validBorder;
      boxShadow = const [
        BoxShadow(color: V5Colors.validRing, spreadRadius: 3, blurRadius: 0),
      ];
    } else if (_hovered) {
      bgColor = V5Colors.fieldHover;
      borderColor = V5Colors.fieldBorderHover;
      boxShadow = null;
    } else {
      bgColor = V5Colors.fieldBg;
      borderColor = V5Colors.fieldBorder;
      boxShadow = null;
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
                padding: const EdgeInsets.only(left: 14, right: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: widget.controller,
                        focusNode: widget.focusNode,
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
                          fontSize: compact ? 13.0 : 14.0,
                          fontWeight: FontWeight.w500,
                          letterSpacing: compact ? 1.0 : 1.4,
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
                            fontSize: compact ? 13.0 : 14.0,
                            fontWeight: FontWeight.w500,
                            letterSpacing: compact ? 1.0 : 1.4,
                            color: V5Colors.placeholderMono,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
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
          scale: _pressed ? 0.97 : 1.0,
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
                color: V5Colors.white.withValues(alpha: 0.10),
                width: 1,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              'Pegar',
              style: V5Typography.sans(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: V5Colors.white.withValues(alpha: 0.90),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Campo de Texto Estándar Oscuro (Nombre, Apellido, Correo) ───────────────

class V5TextField extends StatefulWidget {
  final String label;
  final String placeholder;
  final TextEditingController controller;
  final FocusNode focusNode;
  final V5ShakeController? shakeController;
  final String? errorText;
  final TextInputType keyboardType;
  final TextInputAction textInputAction;
  final TextCapitalization textCapitalization;
  final bool autocorrect;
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
    this.shakeController,
    this.errorText,
    this.keyboardType = TextInputType.text,
    this.textInputAction = TextInputAction.next,
    this.textCapitalization = TextCapitalization.none,
    this.autocorrect = false,
    this.autofillHints,
    this.height = 48,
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

    if (hasError) {
      bgColor = _focused ? V5Colors.fieldFocus : V5Colors.fieldBg;
      borderColor = V5Colors.errorBorder;
      boxShadow = const [
        BoxShadow(color: V5Colors.errorRing, spreadRadius: 3, blurRadius: 0),
      ];
    } else if (_focused) {
      bgColor = V5Colors.fieldFocus;
      borderColor = V5Colors.focusBorder;
      boxShadow = const [
        BoxShadow(color: V5Colors.focusRing, spreadRadius: 3, blurRadius: 0),
      ];
    } else if (_hovered) {
      bgColor = V5Colors.fieldHover;
      borderColor = V5Colors.fieldBorderHover;
      boxShadow = null;
    } else {
      bgColor = V5Colors.fieldBg;
      borderColor = V5Colors.fieldBorder;
      boxShadow = null;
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
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor, width: 1),
            boxShadow: boxShadow,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.centerLeft,
          child: TextField(
            controller: widget.controller,
            focusNode: widget.focusNode,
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
              fontSize: 14,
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
        const SizedBox(height: 6),
        inputBox,
        V5InlineErrorText(errorText: widget.errorText),
      ],
    );
  }
}

// ─── Campo de Contraseña con Ojo Vectorial + Medidor de Fortaleza ─────────────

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

    if (hasError) {
      bgColor = _focused ? V5Colors.fieldFocus : V5Colors.fieldBg;
      borderColor = V5Colors.errorBorder;
      boxShadow = const [
        BoxShadow(color: V5Colors.errorRing, spreadRadius: 3, blurRadius: 0),
      ];
    } else if (_focused) {
      bgColor = V5Colors.fieldFocus;
      borderColor = V5Colors.focusBorder;
      boxShadow = const [
        BoxShadow(color: V5Colors.focusRing, spreadRadius: 3, blurRadius: 0),
      ];
    } else if (_hovered) {
      bgColor = V5Colors.fieldHover;
      borderColor = V5Colors.fieldBorderHover;
      boxShadow = null;
    } else {
      bgColor = V5Colors.fieldBg;
      borderColor = V5Colors.fieldBorder;
      boxShadow = null;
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
          height: 48,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor, width: 1),
            boxShadow: boxShadow,
          ),
          padding: const EdgeInsets.only(left: 14, right: 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: widget.focusNode,
                  obscureText: _obscured,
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
                    fontSize: 14,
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
                            ? V5Colors.white.withValues(alpha: 0.06)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 160),
                        transitionBuilder: (child, anim) => FadeTransition(
                          opacity: anim,
                          child: ScaleTransition(
                            scale: Tween<double>(begin: 0.88, end: 1.0)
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
        const SizedBox(height: 6),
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
      bar1 = V5Colors.amber400.withValues(alpha: 0.80);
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
        bar1 = V5Colors.emerald400.withValues(alpha: 0.80);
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
        const SizedBox(height: 6),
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
                  fontWeight: FontWeight.w500,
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
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      height: 3,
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
          color: Color(0x999333EA), // rgba(147, 51, 234, 0.6)
          blurRadius: 10,
          spreadRadius: -2,
          offset: Offset(0, 2),
        ),
      ];
    } else if (widget.hasError) {
      bg = V5Colors.fieldBg;
      border = const Color(0xD9F87171); // rgba(248, 113, 113, 0.85)
      shadow = const [
        BoxShadow(
          color: Color(0x2EEF4444), // rgba(239, 68, 68, 0.18)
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
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: border, width: 1),
              boxShadow: shadow,
            ),
            alignment: Alignment.center,
            child: AnimatedScale(
              scale: checked ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeInOut,
              child: const V5VectorIcon(
                kind: V5IconKind.check,
                size: 11,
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
/// enlaces subrayados independientes y error alineado bajo el texto (`pl-[30px]`).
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
      decorationColor: V5Colors.white.withValues(alpha: 0.35),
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
          padding: const EdgeInsets.only(top: 6, left: 30),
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
    this.height = 50,
    this.borderRadius = 13,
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
          opacity: disabled ? 0.75 : 1.0,
          child: AnimatedScale(
            scale: _pressed && !disabled ? 0.985 : 1.0,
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
                    color: Color(0x47FFFFFF), // rgba(255,255,255,0.28)
                    blurRadius: 24,
                    spreadRadius: -8,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 160),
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
                          const SizedBox(width: 8),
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
      spacing: 4,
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
              padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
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

// ─── Sistema de Modales Oscuros de Pivote v5.0 (Legal y Recuperación) ────────

enum V5LegalTab { terms, privacy }

Future<T?> showV5Dialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Cerrar ventana',
    barrierColor: Colors.transparent,
    transitionDuration: V5Motion.modalIn,
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return Builder(builder: builder);
    },
    transitionBuilder: (dialogContext, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: V5Motion.springOut,
        reverseCurve: Curves.easeInCubic,
      );
      return Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(dialogContext).maybePop(),
              child: FadeTransition(
                opacity: curved,
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                  child: const ColoredBox(
                    color: Color(0xBF000000), // bg-black/75
                  ),
                ),
              ),
            ),
          ),
          Center(
            child: AnimatedBuilder(
              animation: curved,
              builder: (context, modalChild) {
                final t = curved.value;
                return Opacity(
                  opacity: t.clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset(0, 12.0 * (1.0 - t)),
                    child: Transform.scale(
                      scale: 0.97 + (0.03 * t),
                      child: modalChild,
                    ),
                  ),
                );
              },
              child: child,
            ),
          ),
        ],
      );
    },
  );
}

/// Modal 1: Términos de servicio y Política de privacidad con pestañas rápidas
/// y botón "Entendido y aceptar" que marca el checkbox automáticamente.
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
    FocusScope.of(context).unfocus();
    return showV5Dialog<void>(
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
      _scrollController.jumpTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final maxHeight = media.size.height * 0.84;
    final horizontalPad = media.size.width >= 640 ? 24.0 : 20.0;
    final isTerms = _activeTab == V5LegalTab.terms;

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: media.size.width >= 640 ? 24 : 16,
        vertical: 24,
      ),
      child: Material(
        color: Colors.transparent,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 540,
            maxHeight: maxHeight,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: V5Colors.modalBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: V5Colors.modalBorder, width: 1),
              boxShadow: const [
                BoxShadow(
                  color: Color(0xD9000000), // rgba(0,0,0,0.85)
                  blurRadius: 80,
                  offset: Offset(0, 24),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Encabezado
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: horizontalPad,
                    vertical: 16,
                  ),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: V5Colors.subtleDivider,
                        width: 1,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isTerms
                                  ? 'Términos de servicio'
                                  : 'Política de privacidad',
                              style: V5Typography.sans(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.25,
                                color: V5Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Última actualización: noviembre de 2026',
                              style: V5Typography.sans(
                                fontSize: 12,
                                fontWeight: FontWeight.w400,
                                color: V5Colors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _V5ModalIconCloseBtn(
                        onTap: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),

                // Barra de pestañas rápidas
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: horizontalPad,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: V5Colors.white.withValues(alpha: 0.02),
                    border: Border(
                      bottom: BorderSide(
                        color: V5Colors.white.withValues(alpha: 0.07),
                        width: 1,
                      ),
                    ),
                  ),
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      _V5LegalTabButton(
                        label: 'Términos de servicio',
                        active: isTerms,
                        onTap: () => _selectTab(V5LegalTab.terms),
                      ),
                      _V5LegalTabButton(
                        label: 'Política de privacidad',
                        active: !isTerms,
                        onTap: () => _selectTab(V5LegalTab.privacy),
                      ),
                    ],
                  ),
                ),

                // Contenido desplazable con scrollbar discreto
                Flexible(
                  child: RawScrollbar(
                    controller: _scrollController,
                    thumbVisibility: true,
                    thickness: 6,
                    radius: const Radius.circular(999),
                    thumbColor: V5Colors.white.withValues(alpha: 0.16),
                    padding: const EdgeInsets.only(right: 4, top: 6, bottom: 6),
                    child: SingleChildScrollView(
                      controller: _scrollController,
                      padding: EdgeInsets.symmetric(
                        horizontal: horizontalPad,
                        vertical: 20,
                      ),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        child: isTerms
                            ? const _TermsLegalBody(
                                key: ValueKey<String>('legal_terms_body'),
                              )
                            : const _PrivacyLegalBody(
                                key: ValueKey<String>('legal_privacy_body'),
                              ),
                      ),
                    ),
                  ),
                ),

                // Pie del modal
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: horizontalPad,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: V5Colors.white.withValues(alpha: 0.015),
                    border: const Border(
                      top: BorderSide(
                        color: V5Colors.subtleDivider,
                        width: 1,
                      ),
                    ),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      _V5ModalSecondaryBtn(
                        label: 'Cerrar',
                        height: 38,
                        onTap: () => Navigator.of(context).pop(),
                      ),
                      _V5ModalPrimaryBtn(
                        label: 'Entendido y aceptar',
                        height: 38,
                        onTap: () {
                          HapticFeedback.lightImpact();
                          widget.onAccepted();
                          Navigator.of(context).pop();
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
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
        Text.rich(
          TextSpan(
            style: V5Typography.sans(
              fontSize: 13.5,
              height: 1.6,
              color: V5Colors.textModalBody,
            ),
            children: [
              const TextSpan(text: 'Bienvenido a '),
              TextSpan(
                text: 'Pivote',
                style: V5Typography.sans(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  height: 1.6,
                  color: V5Colors.white,
                ),
              ),
              const TextSpan(
                text:
                    '. Al crear una cuenta o utilizar nuestra plataforma, aceptas cumplir con los presentes Términos de servicio y con todas las normativas aplicables.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const _LegalSectionItem(
          title: '1. Uso de la cuenta y código de acceso',
          body:
              'El registro en Pivote requiere un código de acceso válido y personal. Eres responsable de mantener la confidencialidad de tus credenciales y de toda la actividad realizada desde tu cuenta.',
        ),
        const SizedBox(height: 16),
        const _LegalSectionItem(
          title: '2. Conducta permitida',
          body:
              'Te comprometes a utilizar los servicios únicamente con fines lícitos, evitando intentos de acceso no autorizado, ingeniería inversa o cualquier acción que comprometa la disponibilidad e integridad de la infraestructura.',
        ),
        const SizedBox(height: 16),
        const _LegalSectionItem(
          title: '3. Propiedad intelectual',
          body:
              'La marca Pivote, su diseño visual, código fuente y documentación pertenecen exclusivamente a Pivote y están protegidos por las leyes vigentes de propiedad intelectual.',
        ),
        const SizedBox(height: 16),
        const _LegalSectionItem(
          title: '4. Suspensión y modificaciones',
          body:
              'Podemos actualizar estos términos periódicamente para reflejar mejoras en el servicio. Cualquier cambio relevante será notificado oportunamente por correo electrónico.',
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
        Text.rich(
          TextSpan(
            style: V5Typography.sans(
              fontSize: 13.5,
              height: 1.6,
              color: V5Colors.textModalBody,
            ),
            children: [
              const TextSpan(text: 'En '),
              TextSpan(
                text: 'Pivote',
                style: V5Typography.sans(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  height: 1.6,
                  color: V5Colors.white,
                ),
              ),
              const TextSpan(
                text:
                    ' protegemos tu privacidad y tratamos tus datos personales bajo estrictos estándares de seguridad y transparencia.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const _LegalSectionItem(
          title: '1. Información que recopilamos',
          body:
              'Recopilamos únicamente los datos necesarios para crear y administrar tu cuenta: nombre, apellido, correo electrónico, código de acceso asociado y registros técnicos mínimos de seguridad.',
        ),
        const SizedBox(height: 16),
        const _LegalSectionItem(
          title: '2. Finalidad del tratamiento',
          body:
              'Tus datos se emplean para autenticar tu identidad, brindarte soporte técnico, enviarte avisos críticos de seguridad y mejorar continuamente el rendimiento de la plataforma.',
        ),
        const SizedBox(height: 16),
        const _LegalSectionItem(
          title: '3. Seguridad y cifrado',
          body:
              'Las contraseñas se almacenan mediante algoritmos criptográficos de un solo sentido y todas las comunicaciones viajan cifradas mediante protocolos TLS actualizados. Nunca vendemos tu información a terceros.',
        ),
        const SizedBox(height: 16),
        const _LegalSectionItem(
          title: '4. Tus derechos',
          body:
              'Puedes solicitar en cualquier momento el acceso, rectificación, exportación o eliminación definitiva de tus datos personales desde la configuración de tu cuenta o contactando a nuestro equipo de privacidad.',
        ),
      ],
    );
  }
}

class _LegalSectionItem extends StatelessWidget {
  final String title;
  final String body;

  const _LegalSectionItem({
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: V5Typography.sans(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: V5Colors.white,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          body,
          style: V5Typography.sans(
            fontSize: 13.5,
            fontWeight: FontWeight.w400,
            height: 1.6,
            color: V5Colors.textModalBody,
          ),
        ),
      ],
    );
  }
}

class _V5LegalTabButton extends StatefulWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _V5LegalTabButton({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  State<_V5LegalTabButton> createState() => _V5LegalTabButtonState();
}

class _V5LegalTabButtonState extends State<_V5LegalTabButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bg = widget.active
        ? V5Colors.white.withValues(alpha: 0.12)
        : (_hovered
            ? V5Colors.white.withValues(alpha: 0.05)
            : Colors.transparent);
    final fg = widget.active || _hovered ? V5Colors.white : V5Colors.textMuted;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            widget.label,
            style: V5Typography.sans(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}

/// Modal 2: Recuperar contraseña conectado a `AuthService.sendPasswordResetEmail`.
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
    FocusScope.of(context).unfocus();
    return showV5Dialog<void>(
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
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _emailCtrl = TextEditingController(text: widget.initialEmail.trim());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _emailFocus.requestFocus();
    });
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
      final parentCtx = widget.hostContext;
      Navigator.of(context).pop();
      if (parentCtx.mounted) {
        V5Toast.show(
          parentCtx,
          'Enviamos un enlace de recuperación a $email.',
          type: V5ToastType.success,
        );
      }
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
    final pad = media.size.width >= 640 ? 24.0 : 20.0;

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: 16 + media.viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Material(
          color: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Container(
              padding: EdgeInsets.all(pad),
              decoration: BoxDecoration(
                color: V5Colors.modalBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: V5Colors.modalBorder, width: 1),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0xD9000000),
                    blurRadius: 80,
                    offset: Offset(0, 24),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Recuperar contraseña',
                              style: V5Typography.sans(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.36,
                                color: V5Colors.white,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Ingresa tu correo electrónico y te enviaremos un enlace seguro para restablecer tu contraseña.',
                              style: V5Typography.sans(
                                fontSize: 13,
                                fontWeight: FontWeight.w400,
                                height: 1.5,
                                color: V5Colors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      _V5ModalIconCloseBtn(
                        size: 32,
                        iconSize: 17,
                        onTap: () {
                          if (!_isSending) Navigator.of(context).pop();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  V5TextField(
                    label: 'Correo electrónico',
                    placeholder: 'Ej. nombre@correo.com',
                    controller: _emailCtrl,
                    focusNode: _emailFocus,
                    shakeController: _shakeCtrl,
                    errorText: _errorText,
                    height: 46,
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
                  const SizedBox(height: 20),
                  Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      _V5ModalSecondaryBtn(
                        label: 'Cancelar',
                        height: 42,
                        fontSize: 13.5,
                        onTap: () {
                          if (!_isSending) Navigator.of(context).pop();
                        },
                      ),
                      _V5ModalPrimaryBtn(
                        label: 'Enviar enlace',
                        loadingLabel: 'Enviando...',
                        isLoading: _isSending,
                        height: 42,
                        fontSize: 13.5,
                        horizontalPadding: 20,
                        onTap: _submitReset,
                      ),
                    ],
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

class _V5ModalIconCloseBtn extends StatefulWidget {
  final VoidCallback onTap;
  final double size;
  final double iconSize;

  const _V5ModalIconCloseBtn({
    required this.onTap,
    this.size = 36,
    this.iconSize = 18,
  });

  @override
  State<_V5ModalIconCloseBtn> createState() => _V5ModalIconCloseBtnState();
}

class _V5ModalIconCloseBtnState extends State<_V5ModalIconCloseBtn> {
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
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: _hovered
                ? V5Colors.white.withValues(alpha: 0.08)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: V5VectorIcon(
            kind: V5IconKind.close,
            size: widget.iconSize,
            strokeWidth: 2.0,
            color: _hovered ? V5Colors.white : V5Colors.textMuted,
          ),
        ),
      ),
    );
  }
}

class _V5ModalSecondaryBtn extends StatefulWidget {
  final String label;
  final VoidCallback onTap;
  final double height;
  final double fontSize;

  const _V5ModalSecondaryBtn({
    required this.label,
    required this.onTap,
    this.height = 38,
    this.fontSize = 13,
  });

  @override
  State<_V5ModalSecondaryBtn> createState() => _V5ModalSecondaryBtnState();
}

class _V5ModalSecondaryBtnState extends State<_V5ModalSecondaryBtn> {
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
          height: widget.height,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: _hovered
                ? V5Colors.white.withValues(alpha: 0.06)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Text(
            widget.label,
            style: V5Typography.sans(
              fontSize: widget.fontSize,
              fontWeight: FontWeight.w500,
              color: _hovered ? V5Colors.white : V5Colors.textModalBody,
            ),
          ),
        ),
      ),
    );
  }
}

class _V5ModalPrimaryBtn extends StatefulWidget {
  final String label;
  final String loadingLabel;
  final bool isLoading;
  final VoidCallback onTap;
  final double height;
  final double fontSize;
  final double horizontalPadding;

  const _V5ModalPrimaryBtn({
    required this.label,
    this.loadingLabel = 'Enviando...',
    this.isLoading = false,
    required this.onTap,
    this.height = 38,
    this.fontSize = 13,
    this.horizontalPadding = 16,
  });

  @override
  State<_V5ModalPrimaryBtn> createState() => _V5ModalPrimaryBtnState();
}

class _V5ModalPrimaryBtnState extends State<_V5ModalPrimaryBtn> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: widget.isLoading
          ? SystemMouseCursors.forbidden
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) {
          if (!widget.isLoading) setState(() => _pressed = true);
        },
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: () {
          if (!widget.isLoading) widget.onTap();
        },
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: widget.isLoading ? 0.75 : 1.0,
          child: AnimatedScale(
            scale: _pressed && !widget.isLoading ? 0.98 : 1.0,
            duration: const Duration(milliseconds: 120),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              height: widget.height,
              padding: EdgeInsets.symmetric(
                horizontal: widget.horizontalPadding,
              ),
              decoration: BoxDecoration(
                color: _hovered && !widget.isLoading
                    ? V5Colors.ctaBgHover
                    : V5Colors.ctaBg,
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.isLoading) ...[
                    const V5Spinner(
                      size: 14,
                      strokeWidth: 2.0,
                      color: V5Colors.ctaText,
                    ),
                    const SizedBox(width: 8),
                  ],
                  Text(
                    widget.isLoading ? widget.loadingLabel : widget.label,
                    style: V5Typography.sans(
                      fontSize: widget.fontSize,
                      fontWeight: FontWeight.w600,
                      color: V5Colors.ctaText,
                    ),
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
