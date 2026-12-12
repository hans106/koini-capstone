class SaverLevel {
  const SaverLevel({
    required this.level,
    required this.title,
    required this.minStars,
    required this.nextStars,
  });

  final int level;
  final String title;
  final int minStars;
  final int? nextStars;

  double progress(int stars) {
    final next = nextStars;
    if (next == null) return 1.0;
    final span = next - minStars;
    if (span <= 0) return 1.0;
    return ((stars - minStars) / span).clamp(0.0, 1.0);
  }

  int remainingStars(int stars) {
    final next = nextStars;
    if (next == null) return 0;
    return (next - stars).clamp(0, next);
  }
}

const kSaverLevels = <SaverLevel>[
  SaverLevel(level: 1, title: 'Penabung Pemula', minStars: 0, nextStars: 15),
  SaverLevel(level: 2, title: 'Penjaga Celengan', minStars: 15, nextStars: 40),
  SaverLevel(level: 3, title: 'Pengatur Koin', minStars: 40, nextStars: 80),
  SaverLevel(level: 4, title: 'Kapten Tabungan', minStars: 80, nextStars: 130),
  SaverLevel(
    level: 5,
    title: 'Master Rasi Koin',
    minStars: 130,
    nextStars: null,
  ),
];

SaverLevel saverLevelFor(int stars) {
  for (var i = kSaverLevels.length - 1; i >= 0; i--) {
    if (stars >= kSaverLevels[i].minStars) return kSaverLevels[i];
  }
  return kSaverLevels.first;
}
