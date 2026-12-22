import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/opening_book.dart';

Future<OpeningBook>? _book;

Future<OpeningBook> loadOpeningBook() => _book ??= rootBundle
    .loadString('assets/openings/openings.tsv')
    .then((tsv) => compute(OpeningBook.parseTsv, tsv));
