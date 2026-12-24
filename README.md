# Chess Lens

Анализатор шахматных партий и тренажёр для Android: оценивает каждый ход движком Stockfish прямо на телефоне, показывает категории ходов, точность, лучшие линии и советы, а также даёт задачи с рейтингом, тренировку по темам и план по слабым местам. Партию можно вставить как PGN или прислать через «Поделиться» из приложения chess.com.

## Сборки

| Сборка | Движок | Размер APK | Для чего |
|---|---|---|---|
| `full` — Chess Lens | Stockfish 19, полная сеть, глубина 16 | ~112 МБ | максимально близко к оценкам chess.com |
| `slim` — Chess Lens Slim | Stockfish, малая встроенная сеть, глубина 12, 2 потока | ~36 МБ | быстрее, меньше греет телефон |

Обе сборки ставятся рядом и не мешают друг другу.

## Сборка из исходников (Windows)

```
powershell -ExecutionPolicy Bypass -File tool\fetch_nnue.ps1
flutter pub get
flutter build apk --release --flavor full --split-per-abi
flutter build apk --release --flavor slim --split-per-abi
```

Готовые файлы: `build\app\outputs\flutter-apk\app-arm64-v8a-full-release.apk` и `app-arm64-v8a-slim-release.apk`.

## Лицензии

- Код проекта — GPL-3.0 (см. `LICENSE`), так как использует Stockfish.
- Stockfish — GPL-3.0, через пакет `multistockfish`.
- Доска и фигуры `cburnett` — пакет `chessground` (GPL-3.0); набор фигур Colin M.L. Burnett, GPLv2+.
- Дебютная база — lichess-org/chess-openings, CC0.
- Задачи — открытая база задач Lichess (database.lichess.org), CC0; выборка делается `tool/build_puzzles.dart`.
- Звуки ходов — Kenney «Impact Sounds», CC0.
- Нейросеть `nn-1a298aa575a0.nnue` не хранится в репозитории, скачивается `tool/fetch_nnue.ps1` из проекта Stockfish.
