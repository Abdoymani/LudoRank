/// A soft pattern drawn behind the app's pages (see `AppBackdrop`).
enum AppBackground {
  /// Plain colour, the default look.
  none('none', 'بدون'),

  /// A grid of small dots.
  dots('dots', 'نقاط'),

  /// Diamonds, like a board's tiles.
  diamonds('diamonds', 'معينات'),

  /// Dice pips, tokens and stars scattered softly.
  ludo('ludo', 'لودو');

  /// Saved in the settings; never change an id.
  final String id;

  /// Arabic name shown in the theme sheet.
  final String label;

  const AppBackground(this.id, this.label);

  /// The background saved as [id]; [none] when it is unknown.
  static AppBackground byId(String? id) {
    for (final value in values) {
      if (value.id == id) return value;
    }
    return none;
  }
}
