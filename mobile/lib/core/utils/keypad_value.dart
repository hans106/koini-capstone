String keypadValue(
  String value,
  String key,
  int maxLength, {
  bool stripLeadingZeros = false,
}) {
  if (key == 'Hapus') {
    return value.isEmpty ? '' : value.substring(0, value.length - 1);
  }
  final raw = '$value$key';
  if (!stripLeadingZeros) {
    return raw.length > maxLength ? value : raw;
  }
  final normalized = raw.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  return normalized.length > maxLength ? value : normalized;
}
