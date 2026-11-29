import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/currency.dart';
import '../../core/errors.dart';
import '../../core/format.dart';
import '../../core/validators.dart';
import '../../l10n/strings.dart';
import '../../state/app_state.dart';
import '../widgets.dart';

class CurrencyScreen extends StatefulWidget {
  const CurrencyScreen({super.key});

  @override
  State<CurrencyScreen> createState() => _CurrencyScreenState();
}

class _CurrencyScreenState extends State<CurrencyScreen> {
  bool _fetching = false;
  String? _message;
  bool _messageIsError = false;

  Future<void> _fetch() async {
    final s = S.of(context);
    final app = context.read<AppState>();
    setState(() {
      _fetching = true;
      _message = null;
    });
    try {
      final n = await app.fetchGlobalRates();
      if (!mounted) return;
      setState(() {
        _message = s.t('rates_updated', {'n': '$n'});
        _messageIsError = false;
      });
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _message = s.err(e);
        _messageIsError = true;
      });
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(s.t('currency'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CurrencyDropdown(
                  value: app.primaryCurrency,
                  label: s.t('primary_currency'),
                  onChanged: (v) => app.setPrimaryCurrency(v),
                ),
                const SizedBox(height: 8),
                Text(s.t('primary_currency_hint'),
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.t('online_rates'),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(s.t('online_rates_hint'),
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _fetching ? null : _fetch,
                  icon: _fetching
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.cloud_download_outlined),
                  label: Text(s.t('get_online_rates')),
                ),
                if (app.lastFetch != null) ...[
                  const SizedBox(height: 8),
                  Text('${s.t('last_fetch')}: ${fmtDate(app.lastFetch!)}',
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                ],
                if (_message != null) ...[
                  const SizedBox(height: 8),
                  Text(_message!,
                      style: TextStyle(
                          color: _messageIsError ? cs.error : cs.primary,
                          fontWeight: FontWeight.w600)),
                ],
                const SizedBox(height: 8),
                Text(s.t('rates_attribution'),
                    style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
              ],
            ),
          ),
          SectionTitle(s.t('exchange_rates')),
          Text(s.t('rates_explain'),
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          const SizedBox(height: 12),
          for (final c in supportedCurrencies)
            if (c.code != 'USD')
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _CurrencyCard(info: c),
              ),
          SectionTitle(s.t('converter')),
          const _ConverterCard(),
        ],
      ),
    );
  }
}

class _CurrencyCard extends StatelessWidget {
  const _CurrencyCard({required this.info});

  final CurrencyInfo info;

  Future<void> _edit(BuildContext context, RateSource src) async {
    final s = S.of(context);
    final app = context.read<AppState>();
    final existing = app.rateEntry(src, info.code);
    final ctl = TextEditingController(
        text: existing == null ? '' : plainNum(existing.perUsd));
    final key = GlobalKey<FormState>();
    final value = await showDialog<double>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${s.t(src.labelKey)} · ${info.code}'),
        content: Form(
          key: key,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (src == RateSource.parallel) ...[
                Text(s.t('unofficial_manual'),
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Theme.of(c).colorScheme.tertiary)),
                const SizedBox(height: 8),
              ],
              NumField(
                controller: ctl,
                label: '1 USD = ? ${info.code}',
                validator: vPositive,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c), child: Text(s.t('cancel'))),
          FilledButton(
            onPressed: () {
              if (!key.currentState!.validate()) return;
              Navigator.pop(c, parseNum(ctl.text));
            },
            child: Text(s.t('save')),
          ),
        ],
      ),
    );
    if (value == null) return;
    try {
      final hadActive = app.activeRate(info.code) != null;
      await app.saveRate(src, info.code, value);
      if (!hadActive) await app.setActiveSource(info.code, src);
    } on AppException catch (e) {
      if (context.mounted) showMessage(context, s.err(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;
    final active = app.sourceFor(info.code);

    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text('${info.code} · ${s.t(info.nameKey)}',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          ),
          const SizedBox(height: 4),
          for (final src in RateSource.values)
            Builder(builder: (context) {
              final e = app.rateEntry(src, info.code);
              final isActive = src == active;
              final lines = <String>[
                if (e != null)
                  '1 USD = ${fmtRate(e.perUsd)} ${info.code}'
                else
                  s.t('rate_not_set'),
                if (src == RateSource.parallel) s.t('unofficial_manual'),
                if (e != null)
                  '${s.t(e.origin == 'fetched' ? 'rate_fetched' : 'rate_manual')} · ${fmtDate(e.updatedAt)}',
              ];
              return ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                leading: Icon(
                  isActive ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: isActive ? cs.primary : cs.outline,
                ),
                title: Text(s.t(src.labelKey),
                    style: TextStyle(
                        fontWeight: isActive ? FontWeight.w700 : FontWeight.w500)),
                subtitle: Text(lines.join('\n')),
                isThreeLine: lines.length > 2,
                trailing: IconButton(
                  tooltip: s.t('edit'),
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _edit(context, src),
                ),
                onTap: () {
                  if (e == null) {
                    _edit(context, src);
                  } else {
                    app.setActiveSource(info.code, src);
                  }
                },
              );
            }),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
            child: Text(s.t('tap_to_use_rate'),
                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
          ),
        ],
      ),
    );
  }
}

class _ConverterCard extends StatefulWidget {
  const _ConverterCard();

  @override
  State<_ConverterCard> createState() => _ConverterCardState();
}

class _ConverterCardState extends State<_ConverterCard> {
  final _amount = TextEditingController(text: '1');
  String _from = 'USD';
  String? _to;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;
    final to = _to ?? app.primaryCurrency;
    final amt = parseNum(_amount.text);

    String result;
    var isError = false;
    if (amt == null) {
      result = '—';
    } else {
      try {
        result = fmtMoney(app.converter.convert(amt, _from, to), to);
      } on AppException catch (e) {
        result = s.err(e);
        isError = true;
      }
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NumField(
            controller: _amount,
            label: s.t('amount'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: CurrencyDropdown(
                  value: _from,
                  label: s.t('from_currency'),
                  onChanged: (v) => setState(() => _from = v),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: CurrencyDropdown(
                  value: to,
                  label: s.t('to_currency'),
                  onChanged: (v) => setState(() => _to = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(result,
              style: TextStyle(
                  fontSize: isError ? 14 : 24,
                  fontWeight: FontWeight.w800,
                  color: isError ? cs.error : cs.primary)),
        ],
      ),
    );
  }
}
