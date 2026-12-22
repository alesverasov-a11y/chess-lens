import 'engine_service.dart';

class FakeEngine implements EngineService {
  FakeEngine(this._evaluate, {this.second});

  FakeEngine.fromMap(
    Map<String, EngineEval> evals, {
    EngineEval fallback = const EngineEval(cp: 0),
    this.second,
  }) : _evaluate = ((fen) => evals[fen] ?? fallback);

  final EngineEval Function(String fen) _evaluate;
  final EngineEval Function(String fen, List<String> searchMoves)? second;
  final List<String> requests = [];
  final List<int?> depths = [];
  final List<String> secondRequests = [];

  @override
  String get id => 'fake';

  @override
  Future<void> init() async {}

  @override
  Future<EngineEval> evaluate(
    String fen, {
    required int movetimeMs,
    int? depth,
    List<String>? searchMoves,
  }) async {
    if (searchMoves != null) {
      secondRequests.add(fen);
      final custom = second;
      if (custom != null) return custom(fen, searchMoves);
      final main = _evaluate(fen);
      return EngineEval(cp: main.cp, mate: main.mate);
    }
    requests.add(fen);
    depths.add(depth);
    return _evaluate(fen);
  }

  @override
  Future<void> dispose() async {}
}
