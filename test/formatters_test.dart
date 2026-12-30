import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lilam_bazar/core/formatters.dart';
import 'package:lilam_bazar/core/localization.dart';
import 'package:lilam_bazar/l10n/app_localizations.dart';

void main() {
  group('formatPrice', () {
    test('formats whole and fractional values with currency', () {
      expect(formatPrice(125, 'AFN'), '125 AFN');
      expect(formatPrice(12.5, 'USD'), '12.50 USD');
    });

    test('handles invalid and nullable values safely', () {
      expect(formatPrice(null), '0 AFN');
      expect(formatPrice('not a number'), '0 AFN');
    });
  });

  testWidgets('Pashto localization uses right-to-left layout', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ps'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
          BazarCupertinoFallbackDelegate(),
        ],
        home: Builder(
          builder: (context) => Text(
            AppLocalizations.of(context).marketplace,
            textDirection: Directionality.of(context),
          ),
        ),
      ),
    );

    expect(Directionality.of(tester.element(find.byType(Text))), TextDirection.rtl);
  });
}
