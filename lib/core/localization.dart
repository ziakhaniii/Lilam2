import 'package:flutter/cupertino.dart';

class BazarCupertinoFallbackDelegate
    extends LocalizationsDelegate<CupertinoLocalizations> {
  const BazarCupertinoFallbackDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<CupertinoLocalizations> load(Locale locale) =>
      DefaultCupertinoLocalizations.load(locale);

  @override
  bool shouldReload(BazarCupertinoFallbackDelegate old) => false;
}
