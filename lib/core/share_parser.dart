sealed class SharedContent {
  const SharedContent();
}

class SharedPgn extends SharedContent {
  const SharedPgn(this.pgn);

  final String pgn;
}

class SharedChessComGame extends SharedContent {
  const SharedChessComGame({
    required this.url,
    required this.gameId,
    required this.gameType,
    this.username,
  });

  final String url;
  final String gameId;
  final String gameType;
  final String? username;
}

class SharedUnknown extends SharedContent {
  const SharedUnknown();
}

final RegExp _pgnTag = RegExp(r'^\s*\[\w+\s+"[^"]*"\]', multiLine: true);
final RegExp _moveNumber = RegExp(r'(^|\s)1\.\s*([KQRBN]?[a-h]?[1-8]?x?[a-h][1-8]|O-O)');
final RegExp _chessComUrl = RegExp(
  r'''(https?://)?([\w-]+\.)*chess\.com/[^\s<>"']*''',
  caseSensitive: false,
);
final RegExp _gamePath = RegExp(
  r'/(?:game/(live|daily)|(live|daily)/game)/(\d+)',
  caseSensitive: false,
);

SharedContent parseShared(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return const SharedUnknown();
  if (_pgnTag.hasMatch(trimmed) || _moveNumber.hasMatch(trimmed)) {
    return SharedPgn(trimmed);
  }
  for (final match in _chessComUrl.allMatches(trimmed)) {
    var raw = match.group(0)!.replaceAll(RegExp(r'[.,;:!?)\]]+$'), '');
    if (!raw.toLowerCase().startsWith('http')) raw = 'https://$raw';
    final uri = Uri.tryParse(raw);
    if (uri == null) continue;
    final path = _gamePath.firstMatch(uri.path);
    if (path == null) continue;
    final username = uri.queryParameters['username']?.trim();
    return SharedChessComGame(
      url: raw,
      gameId: path.group(3)!,
      gameType: (path.group(1) ?? path.group(2))!.toLowerCase(),
      username: username == null || username.isEmpty ? null : username,
    );
  }
  return const SharedUnknown();
}
