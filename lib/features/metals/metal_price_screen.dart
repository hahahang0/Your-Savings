import 'package:material_ui/material_ui.dart';
import 'package:sqflite_sqlcipher/sqlite_api.dart' show Database;

import '../../services/metal_price_service.dart';
import '../finance/finance_repository.dart';

class MetalPriceScreen extends StatefulWidget {
  const MetalPriceScreen({required this.database, super.key});
  final Database database;
  @override
  State<MetalPriceScreen> createState() => _MetalPriceScreenState();
}

class _MetalPriceScreenState extends State<MetalPriceScreen> {
  late final _service = MetalPriceService(widget.database);
  List<MetalQuote> _quotes = [];
  bool _loading = true;
  bool _refreshing = false;
  String? _error;

  @override
  void dispose() {
    _service.close();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadCache();
  }

  Future<void> _loadCache() async {
    final values = await _service.cachedQuotes();
    if (mounted) {
      setState(() {
        _quotes = values;
        _loading = false;
      });
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _refreshing = true;
      _error = null;
    });
    try {
      final values = await _service.refresh();
      if (mounted) setState(() => _quotes = values);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error =
              'Could not refresh from the official source. Showing the last saved prices, if available. ($error)',
        );
      }
    }
    if (mounted) setState(() => _refreshing = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Gold & silver'),
      actions: [
        IconButton(
          onPressed: _refreshing ? null : _refresh,
          tooltip: 'Refresh official rates',
          icon: _refreshing
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.refresh),
        ),
      ],
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                const Text(
                  'Nepal published market rates',
                  style: TextStyle(fontSize: 15),
                ),
                const SizedBox(height: 10),
                if (_error != null)
                  Card(
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(_error!),
                    ),
                  ),
                if (_quotes.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.wifi_tethering_error_rounded,
                            size: 38,
                          ),
                          const SizedBox(height: 8),
                          const Text('No saved prices yet.'),
                          const SizedBox(height: 8),
                          FilledButton.icon(
                            onPressed: _refreshing ? null : _refresh,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Fetch official prices'),
                          ),
                        ],
                      ),
                    ),
                  ),
                for (final metal in ['Gold', 'Silver'])
                  if (_quotes.any((quote) => quote.metal == metal))
                    _metalCard(context, metal),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Source',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        const Text('Nepal Gold and Silver Dealers Association'),
                        const SelectableText('https://negosida.org/'),
                        const SizedBox(height: 8),
                        const Text(
                          'Rates are read from the association’s public page when you refresh. Prices are cached on this device. This source does not expose a documented API or previous-day figure, so the app leaves prior-price changes blank until it has observed a changed rate itself. Retail making charges, taxes, and shop prices may differ.',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
  );

  Widget _metalCard(BuildContext context, String metal) {
    final tola = _quotes
        .where((quote) => quote.metal == metal && quote.unit == 'tola')
        .firstOrNull;
    final tenGram = _quotes
        .where((quote) => quote.metal == metal && quote.unit == '10g')
        .firstOrNull;
    final latest = tola ?? tenGram!;
    final comparison = tola ?? tenGram!;
    final age = DateTime.now().difference(latest.fetchedAt);
    final stale = age > const Duration(hours: 24);
    final color = metal == 'Gold'
        ? const Color(0xffb1833d)
        : const Color(0xff718493);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: color.withValues(alpha: .14),
                  child: Icon(
                    metal == 'Gold'
                        ? Icons.workspace_premium_outlined
                        : Icons.circle_outlined,
                    color: color,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    metal,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                Text(
                  stale ? 'Cached · refresh' : 'Latest saved',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (tola != null)
              Text(
                '${formatNpr(tola.priceMinor)} / tola',
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            if (tenGram != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '${formatNpr((tenGram.priceMinor / 10).round())} / gram · converted from the published 10 g rate',
                ),
              ),
            if (comparison.previousPriceMinor != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Previous observed rate: ${_displayQuoteAmount(comparison, comparison.previousPriceMinor!)} · ${comparison.changeMinor! >= 0 ? '+' : ''}${_displayQuoteAmount(comparison, comparison.changeMinor!)} (${comparison.changePercent!.toStringAsFixed(2)}%)',
                ),
              )
            else
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Previous price and change are unavailable from the source.',
                ),
              ),
            const SizedBox(height: 8),
            Text(
              'Retrieved ${latest.fetchedAt.toLocal().toString().substring(0, 16)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

String _displayQuoteAmount(MetalQuote quote, int amountMinor) =>
    formatNpr(quote.unit == '10g' ? (amountMinor / 10).round() : amountMinor);
