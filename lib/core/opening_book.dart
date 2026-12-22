import 'package:dartchess/dartchess.dart';

class Opening {
  const Opening(this.eco, this.name);

  final String eco;
  final String name;

  @override
  String toString() => '$eco $name';
}

String positionKey(Position position) =>
    position.fen.split(' ').take(4).join(' ');

class OpeningBook {
  const OpeningBook(this._named, this._known);

  factory OpeningBook.parseTsv(String tsv) {
    final named = <String, Opening>{};
    final known = <String>{};
    for (final line in tsv.split('\n')) {
      final cols = line.trimRight().split('\t');
      if (cols.length < 3 || cols[0] == 'eco') continue;
      Position pos = Chess.initial;
      for (final node in PgnGame.parsePgn(cols[2]).moves.mainline()) {
        final move = pos.parseSan(node.san);
        if (move == null) break;
        pos = pos.play(move);
        known.add(positionKey(pos));
      }
      named[positionKey(pos)] = Opening(cols[0], cols[1]);
    }
    return OpeningBook(named, known);
  }

  final Map<String, Opening> _named;
  final Set<String> _known;

  int get size => _known.length;

  bool contains(Position position) => _known.contains(positionKey(position));

  Opening? openingOf(Position position) => _named[positionKey(position)];
}
