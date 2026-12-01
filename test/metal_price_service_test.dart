import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yoursavings/data/app_database.dart';
import 'package:yoursavings/services/metal_price_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  test(
    'caches source values and reports only an observed price change',
    () async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'yoursavings_prices_',
      );
      final appDatabase = AppDatabase.forTesting(
        factory: databaseFactoryFfi,
        path: path.join(temporaryDirectory.path, 'test.db'),
      );
      addTearDown(() async {
        await appDatabase.close();
        await temporaryDirectory.delete(recursive: true);
      });
      final database = await appDatabase.open();
      var goldRate = '250000';
      final client = MockClient((http.Request request) async {
        return http.Response(_sourcePage(goldRate), 200);
      });
      addTearDown(client.close);
      final service = MetalPriceService(database, client: client);

      var quotes = await service.refresh();
      final gold = quotes.singleWhere((quote) => quote.id == 'gold-tola');
      expect(gold.priceMinor, 25000000);
      expect(gold.previousPriceMinor, isNull);
      expect(gold.source, contains('Association'));
      expect(quotes, hasLength(4));

      goldRate = '252000';
      quotes = await service.refresh();
      final changedGold = quotes.singleWhere(
        (quote) => quote.id == 'gold-tola',
      );
      expect(changedGold.priceMinor, 25200000);
      expect(changedGold.previousPriceMinor, 25000000);
      expect(changedGold.changeMinor, 200000);
      expect(changedGold.changePercent, closeTo(0.8, 0.001));
      expect(await service.cachedQuotes(), hasLength(4));
    },
  );

  test('rejects a page without the expected published rate fields', () async {
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'yoursavings_bad_prices_',
    );
    final appDatabase = AppDatabase.forTesting(
      factory: databaseFactoryFfi,
      path: path.join(temporaryDirectory.path, 'test.db'),
    );
    addTearDown(() async {
      await appDatabase.close();
      await temporaryDirectory.delete(recursive: true);
    });
    final database = await appDatabase.open();
    final client = MockClient((_) async => http.Response('<html></html>', 200));
    addTearDown(client.close);

    await expectLater(
      MetalPriceService(database, client: client).refresh(),
      throwsFormatException,
    );
    expect(await database.query('metal_price_cache'), isEmpty);
  });
}

String _sourcePage(String goldRate) =>
    '''
<div class="bullion__wrapper">
  <span class="bullion__title">Fine Gold</span>
  <span class="bullion__weight">Per Tola</span>
  <span class="bullon__rate"><strong>$goldRate</strong></span>
</div>
<div class="bullion__wrapper">
  <span class="bullion__title">Fine Gold</span>
  <span class="bullion__weight">Per 10 Gram</span>
  <span class="bullon__rate"><strong>214500</strong></span>
</div>
<div class="bullion__wrapper">
  <span class="bullion__title">Silver</span>
  <span class="bullion__weight">Per Tola</span>
  <span class="bullon__rate"><strong>3300</strong></span>
</div>
<div class="bullion__wrapper">
  <span class="bullion__title">Silver</span>
  <span class="bullion__weight">Per 10 Gram</span>
  <span class="bullon__rate"><strong>2830</strong></span>
</div>
''';
