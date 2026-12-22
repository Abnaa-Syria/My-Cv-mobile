import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/theme.dart';
import 'icons.dart';

/// Label above a white rounded field, as in the Figma forms. The error shows under the field.
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.label,
    this.controller,
    this.icon,
    this.hint,
    this.error,
    this.password = false,
    this.keyboardType,
    this.textInputAction,
    this.onSubmitted,
    this.onChanged,
    this.autofillHints,
    this.autofocus = false,
    this.enabled = true,
    this.helper,
    this.maxLines = 1,
    this.required = false,
    this.inputFormatters,
    this.maxLength,
  });

  final String label;
  final TextEditingController? controller;
  final IconData? icon;
  final String? hint;
  final String? error;
  final bool password;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final Iterable<String>? autofillHints;
  final bool autofocus;
  final bool enabled;
  final String? helper;
  final int maxLines;
  final bool required;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLength;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  bool _hidden = true;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasError = widget.error != null;
    final focused = _focus.hasFocus;
    final borderColor = hasError ? AppColors.error : (focused ? AppColors.primary : AppColors.border);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.label.isNotEmpty) ...[
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: widget.label, style: AppText.label),
                if (widget.required)
                  TextSpan(
                    text: ' *',
                    style: AppText.label.copyWith(color: AppColors.error),
                  ),
              ],
            ),
            semanticsLabel: widget.required ? '${widget.label}, required' : widget.label,
          ),
          const SizedBox(height: 8),
        ],
        AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          decoration: BoxDecoration(
            color: widget.enabled ? Colors.white : AppColors.canvas,
            borderRadius: BorderRadius.circular(AppRadius.md + 2),
            border: Border.all(color: borderColor, width: focused || hasError ? 1.5 : 1),
            boxShadow: focused && !hasError ? const [BoxShadow(color: Color(0x295267F0), blurRadius: 0, spreadRadius: 3)] : null,
          ),
          child: Row(
            crossAxisAlignment: widget.maxLines > 1 ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            children: [
              if (widget.icon != null)
                Padding(
                  padding: EdgeInsets.only(left: 14, top: widget.maxLines > 1 ? 14 : 0),
                  child: Icon(widget.icon, size: 20, color: focused ? AppColors.primary : AppColors.textSecondary),
                ),
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: _focus,
                  obscureText: widget.password && _hidden,
                  enableSuggestions: !widget.password,
                  autocorrect: !widget.password,
                  keyboardType: widget.keyboardType,
                  textInputAction: widget.textInputAction,
                  onSubmitted: widget.onSubmitted,
                  onChanged: widget.onChanged,
                  autofillHints: widget.autofillHints,
                  autofocus: widget.autofocus,
                  enabled: widget.enabled,
                  maxLines: widget.password ? 1 : widget.maxLines,
                  minLines: widget.maxLines > 1 ? 3 : null,
                  inputFormatters: widget.inputFormatters,
                  maxLength: widget.maxLength,
                  style: AppText.bodyLarge,
                  cursorColor: AppColors.primary,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: widget.hint,
                    hintStyle: AppText.bodyLarge.copyWith(color: AppColors.textTertiary),
                    border: InputBorder.none,
                    counterText: '',
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
                  ),
                ),
              ),
              if (widget.password)
                IconButton(
                  tooltip: _hidden ? 'Show password' : 'Hide password',
                  onPressed: () => setState(() => _hidden = !_hidden),
                  icon: Icon(_hidden ? AppIcons.eyeSlash : AppIcons.eye, size: 20, color: AppColors.textSecondary),
                ),
            ],
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(AppIcons.info, size: 14, color: AppColors.error),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(widget.error!, style: AppText.bodySmall.copyWith(color: AppColors.errorFg)),
              ),
            ],
          ),
        ] else if (widget.helper != null) ...[
          const SizedBox(height: 6),
          Text(widget.helper!, style: AppText.bodySmall.copyWith(color: AppColors.textTertiary)),
        ],
      ],
    );
  }
}

/// Six separate boxes; paste fills them all. Calls [onCompleted] when every box has a digit.
class OtpInput extends StatefulWidget {
  const OtpInput({super.key, this.length = 6, required this.onChanged, this.onCompleted, this.error = false});
  final int length;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onCompleted;
  final bool error;
  @override
  State<OtpInput> createState() => _OtpInputState();
}

class _OtpInputState extends State<OtpInput> {
  late final _controllers = List.generate(widget.length, (_) => TextEditingController());
  late final _nodes = List.generate(widget.length, (_) => FocusNode());

  @override
  void initState() {
    super.initState();
    for (final n in _nodes) {
      n.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    for (final n in _nodes) {
      n.dispose();
    }
    super.dispose();
  }

  String get _code => _controllers.map((c) => c.text).join();

  void _changed(int i, String v) {
    final digits = v.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 1) {
      // Pasted or autofilled code: spread it across the boxes.
      for (var k = 0; k < widget.length; k++) {
        _controllers[k].text = k < digits.length ? digits[k] : '';
      }
      _nodes[(digits.length.clamp(1, widget.length)) - 1].requestFocus();
    } else {
      _controllers[i].text = digits;
      if (digits.isNotEmpty && i < widget.length - 1) _nodes[i + 1].requestFocus();
    }
    widget.onChanged(_code);
    if (_code.length == widget.length) widget.onCompleted?.call(_code);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Verification code, ${widget.length} digits',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (var i = 0; i < widget.length; i++)
            SizedBox(
              width: 48,
              height: 56,
              child: KeyboardListener(
                focusNode: FocusNode(skipTraversal: true),
                onKeyEvent: (e) {
                  if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.backspace && _controllers[i].text.isEmpty && i > 0) {
                    _nodes[i - 1].requestFocus();
                    _controllers[i - 1].clear();
                    widget.onChanged(_code);
                  }
                },
                child: TextField(
                  controller: _controllers[i],
                  focusNode: _nodes[i],
                  autofocus: i == 0,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  autofillHints: i == 0 ? const [AutofillHints.oneTimeCode] : null,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: AppText.h2,
                  cursorColor: AppColors.primary,
                  onChanged: (v) => _changed(i, v),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: Colors.white,
                    counterText: '',
                    contentPadding: EdgeInsets.zero,
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      borderSide: BorderSide(color: widget.error ? AppColors.error : AppColors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      borderSide: BorderSide(color: widget.error ? AppColors.error : AppColors.primary, width: 1.5),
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
