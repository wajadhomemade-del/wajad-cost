import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Writes a file to temporary storage and opens the system share sheet
/// (save to Files, WhatsApp, email, ...).
class ExportService {
  Future<void> shareBytes(String fileName, List<int> bytes, String mime) async {
    final dir = await getTemporaryDirectory();
    final path = p.join(dir.path, fileName);
    await File(path).writeAsBytes(bytes, flush: true);
    await Share.shareXFiles([XFile(path, mimeType: mime)]);
  }

  Future<void> shareText(String fileName, String text, String mime) =>
      shareBytes(fileName, utf8.encode(text), mime);
}
