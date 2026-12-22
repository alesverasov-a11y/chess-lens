import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/pgn_loader.dart';
import '../data/share_receiver.dart';
import 'analysis_screen.dart';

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chess Lens')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  expands: true,
                  maxLines: null,
                  textAlignVertical: TextAlignVertical.top,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Вставьте PGN партии',
                    errorText: _error,
                    errorMaxLines: 3,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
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
            ],
          ),
        ),
      ),
    );
  }
}
