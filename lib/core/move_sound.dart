import 'package:dartchess/dartchess.dart';

enum MoveSound { moveSelf, moveOpponent, capture, castle, check, promote, gameEnd }

class SoundStep {
  const SoundStep(this.file, {this.delayMs = 0, this.volume = 0.6, this.rate = 1});

  final String file;
  final int delayMs;
  final double volume;
  final double rate;

  Map<String, Object> toMap() => {
    'asset': 'assets/sounds/$file',
    'delay': delayMs,
    'volume': volume,
    'rate': rate,
  };
}

const Map<MoveSound, List<SoundStep>> moveSoundSteps = {
  MoveSound.moveSelf: [SoundStep('wood_move.ogg')],
  MoveSound.moveOpponent: [SoundStep('wood_move.ogg', volume: 0.55, rate: 0.9)],
  MoveSound.capture: [
    SoundStep('plank.ogg', volume: 0.55, rate: 1.1),
    SoundStep('wood_capture.ogg', delayMs: 35, volume: 0.45, rate: 1.15),
  ],
  MoveSound.castle: [
    SoundStep('wood_soft.ogg', volume: 0.55),
    SoundStep('wood_move.ogg', delayMs: 120, volume: 0.55, rate: 0.95),
  ],
  MoveSound.check: [
    SoundStep('wood_capture.ogg', volume: 0.5, rate: 1.35),
    SoundStep('wood_soft.ogg', delayMs: 80, volume: 0.45, rate: 1.6),
  ],
  MoveSound.promote: [
    SoundStep('wood_move.ogg', volume: 0.55),
    SoundStep('wood_soft.ogg', delayMs: 90, volume: 0.45, rate: 1.5),
    SoundStep('wood_soft.ogg', delayMs: 180, volume: 0.4, rate: 1.8),
  ],
  MoveSound.gameEnd: [
    SoundStep('wood_heavy.ogg', volume: 0.5, rate: 0.85),
    SoundStep('bell.ogg', delayMs: 140, volume: 0.22, rate: 0.9),
  ],
};

Set<String> get moveSoundFiles => {
  for (final steps in moveSoundSteps.values)
    for (final s in steps) s.file,
};

MoveSound soundFor(Position before, Move move, {required Side player}) {
  final after = before.play(move);
  if (after.isGameOver) return MoveSound.gameEnd;
  if (after.isCheck) return MoveSound.check;
  if (move is NormalMove) {
    final piece = before.board.pieceAt(move.from);
    final target = before.board.pieceAt(move.to);
    if (piece?.role == Role.king && (target?.color == piece?.color || (move.to.file - move.from.file).abs() == 2)) {
      return MoveSound.castle;
    }
    if (move.promotion != null) return MoveSound.promote;
    final enPassant = piece?.role == Role.pawn && target == null && move.from.file != move.to.file;
    if ((target != null && target.color != piece?.color) || enPassant) return MoveSound.capture;
  }
  return before.turn == player ? MoveSound.moveSelf : MoveSound.moveOpponent;
}
