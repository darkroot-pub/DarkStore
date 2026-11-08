/// Game genres a developer can pick (all of them are listed in the Games tab).
const List<String> kGameGenres = [
  'Action Game',
  'Board Game',
  'Card Game',
  'Casual Game',
  'Educational Game',
  'Game Helper',
  'Party Game',
  'Platformer Game',
  'Puzzle Game',
  'Role-Playing Game',
  'Shooter Game',
  'Sport Game',
  'Strategy Game',
  'Word Game',
];

// Genre names that may be stored without the word "Game".
const Set<String> _kBareGenres = {
  'action',
  'board',
  'card',
  'casual',
  'educational',
  'party',
  'platformer',
  'puzzle',
  'role playing',
  'roleplaying',
  'rpg',
  'shooter',
  'sport',
  'strategy',
  'word',
};

String _norm(String c) =>
    c.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

/// "Games", "Puzzle Game", "puzzle-games", "GAME_ACTION", or a bare genre
/// such as "Puzzle" — everything that belongs in the Games tab.
bool isGameCategory(String c) {
  final n = _norm(c);
  if (n.isEmpty) return false;
  final words = n.split(' ');
  if (words.contains('game') ||
      words.contains('games') ||
      words.contains('gaming')) {
    return true;
  }
  return _kBareGenres.contains(n);
}

/// Only the genres ("Puzzle Game"), not the plain "Games" category.
bool isGameGenre(String c) => isGameCategory(c) && _norm(c) != 'games';
