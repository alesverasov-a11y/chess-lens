import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../core/pgn_loader.dart';
import '../core/saved_game.dart';
import '../data/game_history.dart';
import '../data/settings.dart';
import '../data/share_receiver.dart';
import 'analysis_screen.dart';
import 'review_screen.dart';
import 'settings_screen.dart';
import 'widgets/history_list.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.receiveShares = true, this.onShared});

  final bool receiveShares;
  final VoidCallback? onShared;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _controller = TextEditingController();
  ShareReceiver? _shares;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.receiveShares) {
      _shares = ShareReceiver((text) {
        if (!mounted) return;
        Navigator.of(context).popUntil((route) => route.isFirst);
        widget.onShared?.call();
        setState(() {
          _controller.text = text;
          _error = null;
        });
      });
    }
  }

  @override
  void dispose() {
    _shares?.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.trim().isEmpty) {
      setState(() => _error = 'Буфер обмена пуст.');
      return;
    }
    setState(() {
      _controller.text = text;
      _error = null;
    });
  }

  void _analyze() {
    final LoadedGame game;
    try {
      game = loadPgn(_controller.text);
    } on PgnLoadException catch (e) {
      setState(() => _error = e.message);
      return;
    }
    setState(() => _error = null);
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => AnalysisScreen(game: game)),
    );
  }

  Future<void> _open(GameMeta meta) async {
    final history = context.read<GameHistory>();
    final username = context.read<Settings>().username;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final analysis = await history.open(meta.id);
      await navigator.push(
        MaterialPageRoute<void>(builder: (_) => ReviewScreen(analysis: analysis, player: meta.sideFor(username))),
      );
    } on Object catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Не удалось открыть разбор: $e')));
    }
  }

  Future<bool> _confirmDelete(GameMeta meta) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Удалить разбор?'),
        content: Text('${meta.white} — ${meta.black}'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Отмена')),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Удалить')),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final history = context.watch<GameHistory>();
    final username = context.watch<Settings>().username;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chess Lens'),
        actions: [
          IconButton(
            tooltip: 'Настройки',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: TextField(
                controller: _controller,
                minLines: 3,
                maxLines: 5,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Вставьте PGN партии',
                  errorText: _error,
                  errorMaxLines: 3,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _paste,
                      icon: const Icon(Icons.content_paste),
                      label: const Text('Вставить'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: 'Очистить',
                    onPressed: () => setState(() {
                      _controller.clear();
                      _error = null;
                    }),
                    icon: const Icon(Icons.delete_outline),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _analyze,
                      icon: const Icon(Icons.analytics_outlined),
                      label: const Text('Анализ'),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(
                history.games.isEmpty ? 'История' : 'История · ${history.games.length}',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
            ),
            Expanded(
              child: !history.ready
                  ? const Center(child: CircularProgressIndicator())
                  : history.games.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Здесь появятся разобранные партии',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textMuted),
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: history.games.length,
                      separatorBuilder: (_, _) => const Divider(height: 1, color: AppColors.surface),
                      itemBuilder: (context, i) {
                        final meta = history.games[i];
                        return Dismissible(
                          key: ValueKey(meta.id),
                          direction: DismissDirection.endToStart,
                          confirmDismiss: (_) => _confirmDelete(meta),
                          onDismissed: (_) => history.delete(meta.id),
                          background: Container(
                            color: const Color(0xFFD9534F),
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 24),
                            child: const Icon(Icons.delete_outline, color: Colors.white),
                          ),
                          child: HistoryRow(game: meta, username: username, onTap: () => _open(meta)),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}