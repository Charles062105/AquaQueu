import 'package:flutter/material.dart';

abstract final class AppColors {
  static const primary = Color(0xFF1688C7);
  static const secondary = Color(0xFFE0F2FE);
  static const background = Color(0xFFF8FCFF);
  static const white = Color(0xFFFFFFFF);
  static const text = Color(0xFF172B3A);
  static const secondaryText = Color(0xFF64748B);
  static const border = Color(0xFFDCEAF3);
  static const success = Color(0xFF16A34A);
  static const warning = Color(0xFFF59E0B);
  static const error = Color(0xFFDC2626);

  static const primaryBlue = primary;
  static const darkBlue = Color(0xFF075985);
  static const lightBlue = secondary;
  static const primaryText = text;
}

abstract final class AppConstants {
  static const appName = 'AquaQueue';
  static const tagline = 'Refill. Book. Relax.';
  static const welcomeDescription =
      'A simpler way to plan your water refills and delivery.';
  static const deliveryFee = 30;
}

abstract final class AppSpacing {
  static const double xSmall = 4;
  static const double small = 8;
  static const double smallMedium = 12;
  static const double medium = 16;
  static const double mediumLarge = 20;
  static const double large = 24;
  static const double largeMedium = 28;
  static const double xLarge = 32;
  static const double xxLarge = 48;

  static const double radiusSmall = 8;
  static const double radiusMedium = 12;
  static const double radiusLarge = 16;
  static const double radiusExtraLarge = 24;
}

abstract final class AppFormatters {
  static String currency(int amount) => '₱$amount';

  static String date(DateTime value) =>
      '${_month(value.month)} ${value.day}, ${value.year}';

  static String dateTime(DateTime value) =>
      '${date(value)} · ${value.hour.toString().padLeft(2, '0')}:'
      '${value.minute.toString().padLeft(2, '0')}';

  static String _month(int month) => const [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ][month - 1];
}

abstract final class AppValidators {
  static String? requiredField(String? value) =>
      value == null || value.trim().isEmpty ? 'This field is required.' : null;

  static String? philippineContactNumber(String? value) {
    final number = value?.trim() ?? '';
    if (number.isEmpty) return 'This field is required.';
    if (!RegExp(r'^(09[0-9]{9}|\+639[0-9]{9}|639[0-9]{9})$').hasMatch(number)) {
      return 'Enter a valid Philippine contact number.';
    }
    return null;
  }

  static String? emailAddress(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Enter your email address.';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Enter a valid email address.';
    }
    return null;
  }
}
