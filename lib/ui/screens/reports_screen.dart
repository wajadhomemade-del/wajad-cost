import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/strings.dart';
import '../../services/export_service.dart';
import '../../services/report_service.dart';
import '../../state/app_state.dart';
import '../widgets.dart';

class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  static const _icons = {
    ReportType.productCost: Icons.bakery_dining_outlined,
    ReportType.ingredientPrice: Icons.egg_alt_outlined,
    ReportType.productionBatch: Icons.history,
    ReportType.profitability: Icons.trending_up,
    ReportType.sellingPrice: Icons.sell_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('reports'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(s.t('reports_intro'),
              style: TextStyle(color: cs.onSurfaceVariant)),
          const SizedBox(height: 16),
          for (final t in ReportType.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ReportViewScreen(type: t)),
                ),
                child: Row(
                  children: [
                    Icon(_icons[t], color: cs.primary),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(s.t(t.titleKey),
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 16)),
                    ),
                    Icon(Icons.chevron_right, color: cs.outline),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class ReportViewScreen extends StatefulWidget {
  const ReportViewScreen({super.key, required this.type});

  final ReportType type;

  @override
  State<ReportViewScreen> createState() => _ReportViewScreenState();
}

class _ReportViewScreenState extends State<ReportViewScreen> {
  Future<ReportData>? _future;
  bool _exporting = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= ReportBuilder(context.read<AppState>(), S.of(context))
        .build(widget.type);
  }

  String get _stamp => DateTime.now().toIso8601String().substring(0, 10);

  Future<void> _export(ReportData data, {required bool pdf}) async {
    final s = S.of(context);
    setState(() => _exporting = true);
    try {
      final name = 'wajad_${widget.type.fileStem}_$_stamp';
      if (pdf) {
        final bytes = await data.toPdf(rtl: s.isArabic);
        await ExportService()
            .shareBytes('$name.pdf', bytes, 'application/pdf');
      } else {
        await ExportService().shareText('$name.csv', data.toCsv(), 'text/csv');
      }
    } catch (_) {
      if (mounted) showMessage(context, s.t('err_export'), error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(s.t(widget.type.titleKey))),
      body: FutureBuilder<ReportData>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError || snap.data == null) {
            return EmptyState(icon: Icons.error_outline, text: s.t('err_generic'));
          }
          final data = snap.data!;
          return Column(
            children: [
              Expanded(
                child: data.rows.isEmpty
                    ? EmptyState(
                        icon: Icons.description_outlined, text: s.t('no_data'))
                    : SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final m in data.meta)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(m,
                                    style: TextStyle(
                                        fontSize: 12, color: cs.onSurfaceVariant)),
                              ),
                            const SizedBox(height: 12),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: DataTable(
                                columns: [
                                  for (final h in data.headers)
                                    DataColumn(label: Text(h)),
                                ],
                                rows: [
                                  for (final r in data.rows)
                                    DataRow(cells: [
                                      for (final c in r) DataCell(Text(c)),
                                    ]),
                                ],
                              ),
                            ),
                            for (final n in data.notes)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(n,
                                    style: TextStyle(
                                        fontSize: 12, color: cs.onSurfaceVariant)),
                              ),
                          ],
                        ),
                      ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: (_exporting || data.rows.isEmpty)
                              ? null
                              : () => _export(data, pdf: false),
                          icon: const Icon(Icons.table_chart_outlined),
                          label: Text(s.t('export_csv')),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: (_exporting || data.rows.isEmpty)
                              ? null
                              : () => _export(data, pdf: true),
                          icon: const Icon(Icons.picture_as_pdf_outlined),
                          label: Text(s.t('export_pdf')),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
