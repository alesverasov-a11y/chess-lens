import 'dart:convert';
import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/game_analyzer.dart';
import '../core/opening_book.dart';
import '../core/saved_game.dart';
import '../core/training.dart';
import 'opening_book_loader.dart';

const int plainGameLimit = 1000;

class StoredGame {
  const StoredGame(this.meta, {this.body, this.packed});

  final GameMeta meta;
  final String? body;
  final Uint8List? packed;

  String get text => body ?? utf8.decode(gzip.decode(packed!));
}

Uint8List packBody(String body) => Uint8List.fromList(gzip.encode(utf8.encode(body)));

abstract class GameStore {
  Future<List<GameMeta>> metas();
  Future<StoredGame?> get(String id);
  Future<void> put(StoredGame game);
  Future<void> delete(String id);
}

class MemoryGameStore implements GameStore {
  final Map<String, StoredGame> rows = {};

  @override
  Future<List<GameMeta>> metas() async => rows.values.map((r) => r.meta).toList();

  @override
  Future<StoredGame?> get(String id) async => rows[id];

  @override
  Future<void> put(StoredGame game) async => rows[game.meta.id] = game;

  @override
  Future<void> delete(String id) async => rows.remove(id);
}

class SqliteGameStore implements GameStore {
  Future<Database>? _db;

  Future<Database> get _open => _db ??= getDatabasesPath().then(
    (dir) => openDatabase(
      p.join(dir, 'chess_lens.db'),
      version: 1,
      onCreate: (db, _) => db.execute(
        'CREATE TABLE games (id TEXT PRIMARY KEY, saved_at INTEGER NOT NULL, meta TEXT NOT NULL, body TEXT, packed BLOB)',
      ),
    ),
  );

  @override
  Future<List<GameMeta>> metas() async {
    final rows = await (await _open).query('games', columns: ['meta']);
    return [for (final r in rows) GameMeta.fromJson((jsonDecode(r['meta']! as String) as Map).cast())];
  }

  @override
  Future<StoredGame?> get(String id) async {
    final rows = await (await _open).query('games', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final r = rows.first;
    return StoredGame(
      GameMeta.fromJson((jsonDecode(r['meta']! as String) as Map).cast()),
      body: r['body'] as String?,
      packed: r['packed'] as Uint8List?,
    );
  }

  @override
  Future<void> put(StoredGame game) async {
    await (await _open).insert('games', {
      'id': game.meta.id,
      'saved_at': game.meta.savedAt.millisecondsSinceEpoch,
      'meta': jsonEncode(game.meta.toJson()),
      'body': game.body,
      'packed': game.packed,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> delete(String id) async {
    await (await _open).delete('games', where: 'id = ?', whereArgs: [id]);
  }
}

class GameHistory extends ChangeNotifier {
  GameHistory({GameStore? store, this.plainLimit = plainGameLimit, Future<OpeningBook?> Function()? bookLoader})
    : _store = store ?? SqliteGameStore(),
      _bookLoader = bookLoader ?? loadOpeningBook;

  final GameStore _store;
  final int plainLimit;
  final Future<OpeningBook?> Function() _bookLoader;
  List<GameMeta> games = const [];
  bool ready = false;
  Future<void>? _loading;

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      games = _sorted(await _store.metas());
    } on Object {
      games = const [];
    }
    ready = true;
    notifyListeners();
  }

  List<GameMeta> _sorted(List<GameMeta> list) => [...list]..sort((a, b) => b.savedAt.compareTo(a.savedAt));

  GameMeta? find(String id) {
    for (final g in games) {
      if (g.id == id) return g;
    }
    return null;
  }

  Future<Side> save(GameAnalysis analysis, {Side? side, DateTime? now}) async {
    await load();
    final id = gameId(analysis);
    final chosen = side ?? find(id)?.side ?? Side.white;
    final meta = GameMeta.of(analysis, id: id, side: chosen, savedAt: now ?? DateTime.now());
    await _store.put(StoredGame(meta, body: encodeAnalysis(analysis)));
    games = _sorted([...games.where((g) => g.id != id), meta]);
    await _compressOld();
    notifyListeners();
    return chosen;
  }

  Future<void> _compressOld() async {
    final plain = games.where((g) => !g.compressed).toList();
    if (plain.length <= plainLimit) return;
    final packedIds = <String, GameMeta>{};
    for (final meta in plain.skip(plainLimit)) {
      final stored = await _store.get(meta.id);
      final body = stored?.body;
      if (body == null) continue;
      final packed = meta.copyWith(compressed: true);
      await _store.put(StoredGame(packed, packed: packBody(body)));
      packedIds[meta.id] = packed;
    }
    games = [for (final g in games) packedIds[g.id] ?? g];
  }

  Future<void> setSide(String id, Side side) async {
    final meta = find(id);
    if (meta == null || meta.side == side) return;
    final stored = await _store.get(id);
    if (stored == null) return;
    final updated = meta.copyWith(side: side);
    await _store.put(StoredGame(updated, body: stored.body, packed: stored.packed));
    games = [for (final g in games) g.id == id ? updated : g];
    notifyListeners();
  }

  Future<void> delete(String id) async {
    await _store.delete(id);
    games = games.where((g) => g.id != id).toList();
    notifyListeners();
  }

  Future<GameAnalysis> open(String id) async {
    final stored = await _store.get(id);
    if (stored == null) throw StateError('Разбор не найден');
    final data = decodeAnalysis(stored.text);
    return buildAnalysis(data.game, data.evals, book: await _bookLoader());
  }
}
