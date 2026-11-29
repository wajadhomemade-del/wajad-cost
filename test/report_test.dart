import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wajad_cost/services/report_service.dart';

ReportData _data() => ReportData(
      title: 'تقرير تكلفة المنتجات',
      meta: ['1 USD = 3,500 SDG (غير رسمي)'],
      headers: ['المنتج', 'Cost (₱)'],
      rows: [
        ['Pita <Bread> & "Rolls"', '14.55'],
        ['خبز بلدي', '₱ 9.50'],
      ],
      notes: ['* سعر يدوي'],
    );

void main() {
  group('Report HTML', () {
    test('Arabic report is right-to-left with the bundled font family', () {
      final html = _data().toHtml(rtl: true, fontCss: '@font-face{x}');
      expect(html, contains('dir="rtl"'));
      expect(html, contains('lang="ar"'));
      expect(html, contains('@font-face{x}'));
      expect(html, contains('font-family:"WajadText"'));
      expect(html, contains('text-align:right'));
      expect(html, contains('خبز بلدي'));
    });

    test('English report is left-to-right', () {
      final html = _data().toHtml(rtl: false);
      expect(html, contains('dir="ltr"'));
      expect(html, contains('lang="en"'));
      expect(html, contains('text-align:left'));
    });

    test('values are isolated with <bdi> and HTML-escaped', () {
      final html = _data().toHtml(rtl: true);
      expect(html, contains('<bdi>Pita &lt;Bread&gt; &amp; &quot;Rolls&quot;</bdi>'));
      expect(html, isNot(contains('<Bread>')));
    });

    test('CSV keeps Arabic text and starts with a BOM for Excel', () {
      final csv = _data().toCsv();
      expect(csv.startsWith('﻿'), isTrue);
      expect(csv, contains('خبز بلدي'));
      expect(csv, contains('"Pita <Bread> & ""Rolls"""'));
    });
  });

  group('Bundled PDF fonts', () {
    test('font CSS embeds all four faces, Arabic ones limited to Arabic', () {
      final css = ReportFonts.buildCss(
        latinRegularBytes: [1, 2, 3],
        latinBoldBytes: [4, 5, 6],
        arabicRegularBytes: [7, 8, 9],
        arabicBoldBytes: [10, 11, 12],
      );
      expect('@font-face'.allMatches(css).length, 4);
      expect('unicode-range'.allMatches(css).length, 2);
      expect(css, contains('font-weight:700'));
      expect(css, contains('data:font/ttf;base64,AQID')); // bytes 1,2,3
      // Arabic faces are declared last so they win for Arabic characters.
      expect(css.lastIndexOf('unicode-range'),
          greaterThan(css.indexOf('base64,BAUG')));
    });

    test('font files exist, are TrueType, and are listed in pubspec.yaml', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      for (final path in [
        ReportFonts.latinRegular,
        ReportFonts.latinBold,
        ReportFonts.arabicRegular,
        ReportFonts.arabicBold,
      ]) {
        final f = File(path);
        expect(f.existsSync(), isTrue, reason: '$path missing');
        expect(f.lengthSync(), greaterThan(100000), reason: '$path too small');
        final head = f.openSync().readSync(4);
        expect(head, [0, 1, 0, 0], reason: '$path is not a TrueType file');
        expect(pubspec, contains('- $path'), reason: '$path not in pubspec');
      }
      expect(File('assets/fonts/OFL.txt').existsSync(), isTrue);
    });
  });
}
