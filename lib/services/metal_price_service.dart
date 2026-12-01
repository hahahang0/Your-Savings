import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:sqflite_sqlcipher/sqlite_api.dart'
    show ConflictAlgorithm, Database;

class MetalQuote {
  const MetalQuote({
    required this.id,
    required this.metal,
    required this.unit,
    required this.priceMinor,
    required this.previousPriceMinor,
    required this.changeMinor,
    required this.changePercent,
    required this.source,
    required this.fetchedAt,
  });

  final String id;
  final String metal;
  final String unit;
  final int priceMinor;
  final int? previousPriceMinor;
  final int? changeMinor;
  final double? changePercent;
  final String source;
  final DateTime fetchedAt;
}

class MetalPriceService {
  MetalPriceService(this.database, {http.Client? client})
    : _client = client ?? http.Client();

  final Database database;
  final http.Client _client;
  static final Uri _source = Uri.https('negosida.org', '/');
  static const _sourceLabel = 'Nepal Gold and Silver Dealers Association';

  void close() => _client.close();

  Future<List<MetalQuote>> cachedQuotes() async {
    final rows = await database.query(
      'metal_price_cache',
      orderBy: 'metal, unit',
    );
    return rows.map(_fromRow).toList();
  }

  Future<List<MetalQuote>> refresh() async {
    final response = await _client
        .get(
          _source,
          headers: {'User-Agent': 'YourSavings/1.0 (manual price refresh)'},
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw StateError('Price source returned HTTP ${response.statusCode}.');
    }
    final document = html_parser.parse(response.body);
    final quotes = <({String metal, String unit, int amountMinor})>[];
    for (final card in document.querySelectorAll('.bullion__wrapper')) {
      final title = card
          .querySelector('.bullion__title')
          ?.text
          .trim()
          .toLowerCase();
      final weight = card
          .querySelector('.bullion__weight')
          ?.text
          .trim()
          .toLowerCase();
      final raw = card.querySelector('.bullon__rate strong')?.text.trim();
      if (title == null || weight == null || raw == null) continue;
      final amount = double.tryParse(raw.replaceAll(',', ''));
      if (amount == null) continue;
      final metal = title.contains('silver')
          ? 'Silver'
          : title.contains('fine gold')
          ? 'Gold'
          : null;
      final unit = weight.contains('tola')
          ? 'tola'
          : weight.contains('10 gram')
          ? '10g'
          : null;
      if (metal == null || unit == null) continue;
      quotes.add((
        metal: metal,
        unit: unit,
        amountMinor: (amount * 100).round(),
      ));
    }
    if (!quotes.any((quote) => quote.metal == 'Gold' && quote.unit == 'tola') ||
        !quotes.any(
          (quote) => quote.metal == 'Silver' && quote.unit == 'tola',
        )) {
      throw const FormatException(
        'The official price page did not contain the expected gold and silver fields.',
      );
    }

    final fetchedAt = DateTime.now();
    final batch = database.batch();
    for (final quote in quotes) {
      final id = '${quote.metal.toLowerCase()}-${quote.unit}';
      final prior = await database.query(
        'metal_price_cache',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      final old = prior.firstOrNull;
      final oldPrice = (old?['price_minor'] as num?)?.toInt();
      final previous = oldPrice != null && oldPrice != quote.amountMinor
          ? oldPrice
          : (old?['previous_price_minor'] as num?)?.toInt();
      final change = previous == null ? null : quote.amountMinor - previous;
      batch.insert('metal_price_cache', {
        'id': id,
        'metal': quote.metal,
        'unit': quote.unit,
        'currency_code': 'NPR',
        'price_minor': quote.amountMinor,
        'previous_price_minor': previous,
        'change_minor': change,
        'change_percent': previous == null || previous == 0
            ? null
            : change! * 100 / previous,
        'source': _sourceLabel,
        'observed_at': fetchedAt.toIso8601String(),
        'fetched_at': fetchedAt.toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
    return cachedQuotes();
  }

  MetalQuote _fromRow(Map<String, Object?> row) => MetalQuote(
    id: row['id']! as String,
    metal: row['metal']! as String,
    unit: row['unit']! as String,
    priceMinor: (row['price_minor'] as num).toInt(),
    previousPriceMinor: (row['previous_price_minor'] as num?)?.toInt(),
    changeMinor: (row['change_minor'] as num?)?.toInt(),
    changePercent: (row['change_percent'] as num?)?.toDouble(),
    source: row['source']! as String,
    fetchedAt: DateTime.parse(row['fetched_at']! as String),
  );
}
