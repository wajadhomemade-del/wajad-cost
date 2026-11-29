import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../l10n/strings.dart';
import '../../services/export_service.dart';
import '../../state/app_state.dart';
import '../widgets.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;

  Future<void> _backup() async {
    final s = S.of(context);
    final app = context.read<AppState>();
    setState(() => _busy = true);
    try {
      final data = await app.exportBackup();
      final stamp = DateTime.now().toIso8601String().substring(0, 10);
      await ExportService().shareText(
        'wajad_cost_backup_$stamp.json',
        jsonEncode(data),
        'application/json',
      );
    } catch (_) {
      if (mounted) showMessage(context, s.t('err_export'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    final s = S.of(context);
    final app = context.read<AppState>();
    try {
      final picked =
          await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
      if (picked == null || picked.files.isEmpty) return;
      final bytes = picked.files.single.bytes;
      if (bytes == null) throw const AppException('err_backup_invalid');
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map) throw const AppException('err_backup_invalid');
      if (!mounted) return;
      final ok = await confirm(
        context,
        title: s.t('restore_backup'),
        message: s.t('restore_confirm'),
        confirmLabel: s.t('restore'),
      );
      if (!ok) return;
      setState(() => _busy = true);
      await app.restoreBackup(Map<String, dynamic>.from(decoded));
      if (mounted) showMessage(context, s.t('restore_done'));
    } on AppException catch (e) {
      if (mounted) showMessage(context, s.err(e), error: true);
    } catch (_) {
      if (mounted) showMessage(context, s.t('err_backup_invalid'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(s.t('settings'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          SectionTitle(s.t('language')),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'en', label: Text(s.t('lang_en'))),
              ButtonSegment(value: 'ar', label: Text(s.t('lang_ar'))),
            ],
            selected: {app.language},
            onSelectionChanged: (v) => app.setLanguage(v.first),
          ),
          SectionTitle(s.t('theme')),
          SegmentedButton<ThemeMode>(
            segments: [
              ButtonSegment(
                  value: ThemeMode.system, label: Text(s.t('theme_system'))),
              ButtonSegment(
                  value: ThemeMode.light, label: Text(s.t('theme_light'))),
              ButtonSegment(
                  value: ThemeMode.dark, label: Text(s.t('theme_dark'))),
            ],
            selected: {app.themeMode},
            onSelectionChanged: (v) => app.setThemeMode(v.first),
          ),
          SectionTitle(s.t('primary_currency')),
          CurrencyDropdown(
            value: app.primaryCurrency,
            label: s.t('primary_currency'),
            onChanged: (v) => app.setPrimaryCurrency(v),
          ),
          SectionTitle(s.t('backup_restore')),
          Text(s.t('backup_hint'),
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : _backup,
            icon: const Icon(Icons.upload_file_outlined),
            label: Text(s.t('create_backup')),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _busy ? null : _restore,
            icon: const Icon(Icons.download_outlined),
            label: Text(s.t('restore_backup')),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          ),
          SectionTitle(s.t('about')),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.t('app_name'),
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(s.t('app_tagline'),
                    style: TextStyle(color: cs.onSurfaceVariant)),
                const SizedBox(height: 8),
                Text('${s.t('version')} 1.0.0'),
                const SizedBox(height: 8),
                Text(s.t('offline_note'),
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
