import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../core/errors.dart';
import 'strings_ar.dart';
import 'strings_en.dart';

/// App translations. Every user-facing string goes through [t] so nothing is
/// hardcoded in the UI. Placeholders look like {name}.
class S {
  S(this.locale);

  final Locale locale;

  bool get isArabic => locale.languageCode == 'ar';

  static S of(BuildContext context) =>
      Localizations.of<S>(context, S) ?? S(const Locale('en'));

  static const LocalizationsDelegate<S> delegate = _SDelegate();

  String t(String key, [Map<String, String>? params]) {
    final map = isArabic ? arStrings : enStrings;
    var v = map[key] ?? enStrings[key] ?? key;
    if (params != null) {
      params.forEach((k, val) => v = v.replaceAll('{$k}', val));
    }
    return v;
  }

  /// Localised message for any error.
  String err(Object e) {
    if (e is AppException) return t(e.key, e.params);
    return t('err_generic');
  }
}

class _SDelegate extends LocalizationsDelegate<S> {
  const _SDelegate();

  @override
  bool isSupported(Locale locale) =>
      locale.languageCode == 'en' || locale.languageCode == 'ar';

  @override
  Future<S> load(Locale locale) => SynchronousFuture<S>(S(locale));

  @override
  bool shouldReload(_SDelegate old) => false;
}
