import 'package:flutter/services.dart';

import '../core/game_analyzer.dart';

final bool isSlim = appFlavor == 'slim';

EngineProfile get engineProfile => isSlim ? slimProfile : fullProfile;

int get engineThreads => isSlim ? 2 : 6;

int get engineHashMb => isSlim ? 32 : 128;
