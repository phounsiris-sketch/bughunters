import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/gs_extras.dart';
import '../theme/gs_text.dart';
import '../theme/type_scale.dart';

/// css `.form-group` + `.form-label` + `.form-input`: label 13/600 --text-secondary (margin-bottom 6), field 14,
/// padding 10x12, radius 10, 1px border (--control-border), --input-bg, focus border --primary. Group margin-bottom 14.
class GsInput extends StatelessWidget {
  const GsInput({
    super.key,
    this.label,
    this.hint,
    this.controller,
    this.initialValue,
    this.onChanged,
    this.keyboardType,
    this.inputFormatters,
    this.maxLines = 1,
    this.enabled = true,
    this.obscure = false,
    this.errorText,
    this.prefixText,
    this.focusNode,
    this.textInputAction,
    this.onSubmitted,
    this.group = true,
    this.autofillHints,
    this.maxLength,
    this.suffix,
  });

  final String? label;
  final String? hint;
  final TextEditingController? controller;
  final String? initialValue;
  final ValueChanged<String>? onChanged;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLines;
  final bool enabled;
  final bool obscure;
  final String? errorText;

  /// the `.phone-prefix` box: a fixed text before the field (e.g. +856 20)
  final String? prefixText;
  final FocusNode? focusNode;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;

  /// wrap in the `.form-group` margin (bottom 14)
  final bool group;

  /// OS autofill (email / password / new-password / tel ...); wrap a form in an AutofillGroup so it is saved
  final Iterable<String>? autofillHints;

  /// web `maxlength` (no counter shown)
  final int? maxLength;

  /// a control inside the right edge of the box (the "Show" of `.pw-wrap` + `.pw-toggle`)
  final Widget? suffix;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final b = Theme.of(context).brightness;
    OutlineInputBorder border(Color c, {bool prefix = false}) => OutlineInputBorder(
          borderRadius: prefixText != null
              ? const BorderRadius.horizontal(right: Radius.circular(Gs.rInput))
              : BorderRadius.circular(Gs.rInput),
          borderSide: BorderSide(color: c, width: Gs.bw),
        );
    final field = TextFormField(
      controller: controller,
      initialValue: controller == null ? initialValue : null,
      onChanged: onChanged,
      onFieldSubmitted: onSubmitted,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      maxLines: obscure ? 1 : maxLines,
      enabled: enabled,
      obscureText: obscure,
      focusNode: focusNode,
      textInputAction: textInputAction,
      autofillHints: autofillHints,
      maxLength: maxLength,
      maxLengthEnforcement: MaxLengthEnforcement.enforced,
      buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
      style: GsText.input.copyWith(color: t.text, letterSpacing: prefixText != null ? 1 : null),
      cursorColor: t.accent,
      decoration: InputDecoration(
        hintText: hint,
        errorText: errorText,
        suffixIcon: suffix == null ? null : Padding(padding: const EdgeInsets.only(right: 4), child: suffix),
        suffixIconConstraints: const BoxConstraints(minHeight: 44),
        enabledBorder: border(t.controlBorder),
        border: border(t.controlBorder),
        focusedBorder: border(t.primary),
        errorBorder: border(t.red),
        focusedErrorBorder: border(t.red),
        disabledBorder: border(t.border),
        errorStyle: GsText.small.copyWith(color: t.dangerText(b)),
      ),
    );
    final body = prefixText == null
        ? field
        : IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: t.chipBg,
                  border: Border(top: BorderSide(color: t.controlBorder), bottom: BorderSide(color: t.controlBorder), left: BorderSide(color: t.controlBorder)),
                  borderRadius: const BorderRadius.horizontal(left: Radius.circular(Gs.rInput)),
                ),
                child: Text(prefixText!, style: GsText.input.copyWith(fontWeight: FontWeight.w600, color: t.textSecondary)),
              ),
              Expanded(child: field),
            ]),
          );
    return Padding(
      padding: EdgeInsets.only(bottom: group ? Gs.groupGap : 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (label != null) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(label!, style: GsText.formLabel.copyWith(color: t.textSecondary))),
        body,
      ]),
    );
  }
}
