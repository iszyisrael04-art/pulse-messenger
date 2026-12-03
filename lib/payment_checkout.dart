Uri? pulsePaymentCheckout(String value, {bool test = false}) {
  final url = Uri.tryParse(value);
  const hosts = {'checkout.paystack.com'};
  if (test || url == null || url.scheme != 'https' || !hosts.contains(url.host) ||
      url.userInfo.isNotEmpty || url.hasPort) return null;
  return url;
}

String? pulseCheckoutPrice(Map data) {
  final amount = data['amount'];
  final currency = data['currency'];
  if (amount is! num || !amount.isFinite || amount <= 0 ||
      amount != amount.roundToDouble() || currency != 'NGN') return null;
  return '₦${(amount / 100).toStringAsFixed(2)}';
}
