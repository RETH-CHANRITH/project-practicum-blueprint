/// Visual weather/season live-wallpaper modes for JobMatch Cambodia.
enum SeasonAtmosphereMode {
  /// Automatically follows Cambodia's real calendar:
  /// May–October -> Rainy Season, November–April -> Dry Season.
  auto('auto'),

  /// Light, gentle rain with occasional soft lightning flash peaks (no sound).
  rainy('rainy'),

  /// Warm Cambodia dry-season sunlight rays and gentle golden heat shimmer.
  dry('dry'),

  /// Soft drifting snowflakes across the app.
  snow('snow'),

  /// Clean background with no weather effect.
  off('off');

  final String key;
  const SeasonAtmosphereMode(this.key);

  static SeasonAtmosphereMode fromKey(String? raw) {
    for (final mode in values) {
      if (mode.key == raw) return mode;
    }
    return SeasonAtmosphereMode.off;
  }

  /// Resolves Cambodia's current season using Indochina Time (ICT, UTC+7):
  /// - Rainy Season: May (5) through October (10)
  /// - Dry Season: November (11) through April (4)
  static SeasonAtmosphereMode cambodiaCurrentSeason({DateTime? utcNow}) {
    final ict = (utcNow ?? DateTime.now().toUtc()).add(const Duration(hours: 7));
    if (ict.month >= 5 && ict.month <= 10) {
      return SeasonAtmosphereMode.rainy;
    }
    return SeasonAtmosphereMode.dry;
  }

  /// Resolves `auto` into the active visual season (`rainy` or `dry`).
  SeasonAtmosphereMode resolveEffective({DateTime? utcNow}) {
    if (this == SeasonAtmosphereMode.auto) {
      return cambodiaCurrentSeason(utcNow: utcNow);
    }
    return this;
  }
}
