import 'package:flutter_test/flutter_test.dart';
import '../lib/payment_checkout.dart';

void main() {
  test('Checkout destinations accept only the Paystack HTTPS host', () {
    expect(
      pulsePaymentCheckout('https://checkout.paystack.com/ref/pay'),
      isNotNull,
    );
    for (final value in [
      'http://checkout.paystack.com/ref',
      'https://checkout.paystack.com.evil.test/ref',
      'https://evil.test@checkout.paystack.com/ref',
      'https://checkout.paystack.com:8443/ref',
      'https://checkout.korapay.com/ref',
      'https://pay.squadco.com/ref',
      'https://evil.test/ref',
    ]) {
      expect(pulsePaymentCheckout(value), isNull, reason: value);
    }
  });

  test('Payment confirmation accepts only the returned NGN quote', () {
    expect(
      pulseCheckoutPrice({'amount': 150000, 'currency': 'NGN'}),
      '₦1500.00',
    );
    expect(
      pulseCheckoutPrice({'amount': 100, 'currency': 'NGN'}),
      '₦1.00',
    );
    expect(pulseCheckoutPrice({'amount': 1.5, 'currency': 'NGN'}), isNull);
    expect(pulseCheckoutPrice({'amount': 100, 'currency': 'USD'}), isNull);
    expect(pulseCheckoutPrice({'amount': 100, 'currency': 'XYZ'}), isNull);
  });
}
