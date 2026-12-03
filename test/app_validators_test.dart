import 'package:flutter_test/flutter_test.dart';

import 'package:aquaqueu/shared.dart';

void main() {
  group('AppValidators.requiredField', () {
    test('rejects missing and whitespace-only input', () {
      expect(AppValidators.requiredField(null), 'This field is required.');
      expect(AppValidators.requiredField(''), 'This field is required.');
      expect(AppValidators.requiredField(' \t '), 'This field is required.');
    });

    test('accepts non-empty input', () {
      expect(AppValidators.requiredField(' AquaQueue '), isNull);
    });
  });

  group('AppValidators.emailAddress', () {
    test('reports missing and malformed email addresses', () {
      expect(AppValidators.emailAddress(null), 'Enter your email address.');
      expect(AppValidators.emailAddress('  '), 'Enter your email address.');
      expect(
        AppValidators.emailAddress('not-an-email'),
        'Enter a valid email address.',
      );
    });

    test('accepts valid email addresses with surrounding whitespace', () {
      expect(AppValidators.emailAddress(' customer@example.com '), isNull);
    });
  });

  group('AppValidators.philippineContactNumber', () {
    test('requires a Philippine mobile number', () {
      expect(
        AppValidators.philippineContactNumber(null),
        'This field is required.',
      );
      expect(
        AppValidators.philippineContactNumber(' \t '),
        'This field is required.',
      );
      expect(
        AppValidators.philippineContactNumber('12345'),
        'Enter a valid Philippine contact number.',
      );
    });

    test('accepts local and international mobile formats', () {
      expect(AppValidators.philippineContactNumber('09171234567'), isNull);
      expect(AppValidators.philippineContactNumber('+639171234567'), isNull);
      expect(AppValidators.philippineContactNumber('639171234567'), isNull);
      expect(AppValidators.philippineContactNumber(' 09171234567 '), isNull);
    });
  });
}
