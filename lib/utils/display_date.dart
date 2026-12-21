/// Formats a date in the reader's local time as MM/DD/YYYY.
String formatDisplayDate(DateTime date) {
  final local = date.toLocal();
  return '${local.month.toString().padLeft(2, '0')}/'
      '${local.day.toString().padLeft(2, '0')}/'
      '${local.year.toString().padLeft(4, '0')}';
}
