/// Exact Gregorian <-> Ethiopian Calendar (E.C.) date conversion and formatting.
class EthiopianDate {
  const EthiopianDate({
    required this.year,
    required this.month,
    required this.day,
  });

  final int year;
  final int month; // 1..13
  final int day; // 1..30 (or 1..6 for Pagume)

  static const int _ethiopianEpochOffset = 1723856;

  static const List<String> englishMonths = [
    'Meskerem',
    'Tikimt',
    'Hidar',
    'Tahsas',
    'Tir',
    'Yekatit',
    'Megabit',
    'Miazia',
    'Ginbot',
    'Sene',
    'Hamle',
    'Nehase',
    'Pagume',
  ];

  static const List<String> amharicMonths = [
    'መስከረም',
    'ጥቅምት',
    'ኅዳር',
    'ታኅሣሥ',
    'ጥር',
    'የካቲት',
    'መጋቢት',
    'ሚያዝያ',
    'ግንቦት',
    'ሰኔ',
    'ሐምሌ',
    'ነሐሴ',
    'ጳጉሜን',
  ];

  /// Convert a Gregorian DateTime (using its local calendar date) to EthiopianDate.
  factory EthiopianDate.fromGregorian(DateTime dt) {
    final local = dt.isUtc ? dt.toLocal() : dt;
    final gy = local.year;
    final gm = local.month;
    final gd = local.day;

    final a = (14 - gm) ~/ 12;
    final y = gy + 4800 - a;
    final m = gm + 12 * a - 3;
    final jdn = gd +
        (153 * m + 2) ~/ 5 +
        365 * y +
        y ~/ 4 -
        y ~/ 100 +
        y ~/ 400 -
        32045;

    final r = (jdn - _ethiopianEpochOffset) % 1461;
    final n = (r % 365) + 365 * (r ~/ 1460);
    final ey =
        4 * ((jdn - _ethiopianEpochOffset) ~/ 1461) + (r ~/ 365) - (r ~/ 1460);
    final em = (n ~/ 30) + 1;
    final ed = (n % 30) + 1;

    return EthiopianDate(year: ey, month: em, day: ed);
  }

  String format({bool amharic = false}) {
    final monthName = amharic
        ? amharicMonths[month - 1]
        : englishMonths[month - 1];
    final suffix = amharic ? 'ዓ.ም' : 'E.C.';
    return '$monthName $day, $year $suffix';
  }
}
