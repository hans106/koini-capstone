import 'package:flutter/services.dart';

String formatRupiahDigits(String raw, {int maxDigits = 9}) {
  var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return '';
  digits = digits.replaceFirst(RegExp(r'^0+'), '');
  if (digits.isEmpty) return '0';
  if (digits.length > maxDigits) {
    digits = digits.substring(0, maxDigits);
  }
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

String formatRupiahInput(int value) =>
    value <= 0 ? '0' : formatRupiahDigits('$value');

int parseRupiahInput(String value) {
  final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
  return int.tryParse(digits) ?? 0;
}

class RupiahInputFormatter extends TextInputFormatter {
  const RupiahInputFormatter({this.maxDigits = 9});

  final int maxDigits;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final formatted = formatRupiahDigits(newValue.text, maxDigits: maxDigits);
    if (formatted.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    final rawSelectionEnd = newValue.selection.end;
    final clampedEnd = rawSelectionEnd < 0
        ? newValue.text.length
        : rawSelectionEnd.clamp(0, newValue.text.length);
    var digitsBeforeCursor = 0;
    for (var i = 0; i < clampedEnd; i++) {
      final code = newValue.text.codeUnitAt(i);
      if (code >= 48 && code <= 57) {
        digitsBeforeCursor++;
      }
    }
    // Account for leading zero stripping when a user enters multiple zeros.
    final totalFormattedDigits = formatted.replaceAll('.', '').length;
    if (digitsBeforeCursor > totalFormattedDigits) {
      digitsBeforeCursor = totalFormattedDigits;
    }

    var seenDigits = 0;
    var cursorOffset = 0;
    for (var i = 0; i < formatted.length; i++) {
      if (seenDigits >= digitsBeforeCursor) break;
      cursorOffset = i + 1;
      if (formatted.codeUnitAt(i) != 46) {
        seenDigits++;
      }
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: cursorOffset),
    );
  }
}
