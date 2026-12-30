String formatPrice(Object? value, [String currency = 'AFN']) {
  final price = value is num ? value : num.tryParse('$value') ?? 0;
  return '${price.toStringAsFixed(price % 1 == 0 ? 0 : 2)} $currency';
}
