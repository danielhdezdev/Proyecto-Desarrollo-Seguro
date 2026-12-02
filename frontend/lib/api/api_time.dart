/// Fecha de la API con zona y segundos enteros. Sin fracciones de segundo.
String formatApiDateTime(DateTime value) {
  final local = value.toLocal();
  final offset = local.timeZoneOffset;
  final sign = offset.isNegative ? '-' : '+';
  final hours = offset.inHours.abs().toString().padLeft(2, '0');
  final minutes = (offset.inMinutes.abs() % 60).toString().padLeft(2, '0');
  String two(int number) => number.toString().padLeft(2, '0');
  return '${local.year.toString().padLeft(4, '0')}-'
      '${two(local.month)}-${two(local.day)}'
      'T${two(local.hour)}:${two(local.minute)}:${two(local.second)}'
      '$sign$hours:$minutes';
}

String formatLocalDateTime(DateTime value) {
  final local = value.toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year} '
      '${two(local.hour)}:${two(local.minute)}';
}

DateTime? combineLocalDateAndTime(String date, String time) {
  final dateMatch = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$')
      .firstMatch(date.trim());
  final timeMatch = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(time.trim());
  if (dateMatch == null || timeMatch == null) return null;
  return DateTime(
    int.parse(dateMatch.group(1)!),
    int.parse(dateMatch.group(2)!),
    int.parse(dateMatch.group(3)!),
    int.parse(timeMatch.group(1)!),
    int.parse(timeMatch.group(2)!),
  );
}
