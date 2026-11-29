import 'package:flutter/material.dart';

import '../../l10n/strings.dart';
import '../widgets.dart';
import 'calculator_screen.dart';
import 'currency_screen.dart';
import 'ingredients_screen.dart';
import 'products_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final cs = Theme.of(context).colorScheme;

    void open(Widget w) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => w));

    final tiles = <_Tile>[
      _Tile(Icons.bakery_dining_outlined, s.t('products'), s.t('products_hint'),
          () => open(const ProductsScreen())),
      _Tile(Icons.egg_alt_outlined, s.t('ingredients'), s.t('ingredients_hint'),
          () => open(const IngredientsScreen())),
      _Tile(Icons.calculate_outlined, s.t('cost_calculator'),
          s.t('calculator_hint'), () => open(const CalculatorScreen())),
      _Tile(Icons.currency_exchange, s.t('currency'), s.t('currency_hint'),
          () => open(const CurrencyScreen())),
      _Tile(Icons.assessment_outlined, s.t('reports'), s.t('reports_hint'),
          () => open(const ReportsScreen())),
      _Tile(Icons.settings_outlined, s.t('settings'), s.t('settings_hint'),
          () => open(const SettingsScreen())),
    ];

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(builder: (context, c) {
          final cols = c.maxWidth >= 700 ? 3 : 2;
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 32, 24, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.t('app_name'),
                        style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: cs.primary,
                              letterSpacing: 0.5,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        s.t('app_tagline'),
                        style: TextStyle(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.05,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, i) => _TileCard(tile: tiles[i]),
                    childCount: tiles.length,
                  ),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}

class _Tile {
  const _Tile(this.icon, this.title, this.subtitle, this.onTap);

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
}

class _TileCard extends StatelessWidget {
  const _TileCard({required this.tile});

  final _Tile tile;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AppCard(
      onTap: tile.onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: cs.primaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(tile.icon, color: cs.onPrimaryContainer, size: 26),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tile.title,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(
                tile.subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
