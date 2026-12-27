// <module>
// Lets the shopper explicitly choose the market whose order to apply.
// </module>

import 'package:einkaufsliste/core/market_catalog/market_catalog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// <description>
// Loads available markets and returns the selected snapshot to the list.
// </description>
class MarketSortDialog extends ConsumerWidget {
  const MarketSortDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final markets = ref.watch(marketCatalogProvider);
    return AlertDialog(
      title: const Text('Nach Markt sortieren'),
      content: SizedBox(
        width: 340,
        child: markets.when(
          loading: () => const LinearProgressIndicator(),
          error: (error, _) => Text(
            error is MarketCatalogUnavailable
                ? 'Dieses Konto hat keinen Zugriff auf den Marktkatalog.'
                : 'Die Märkte konnten nicht geladen werden.',
          ),
          data: (markets) => markets.isEmpty
              ? const Text(
                  'Lege zuerst unter Einstellungen → Märkte einen Markt an.',
                )
              : SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final market in markets)
                        ListTile(
                          title: Text(market.name),
                          onTap: () => Navigator.pop(context, market),
                        ),
                    ],
                  ),
                ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Abbrechen'),
        ),
      ],
    );
  }
}
