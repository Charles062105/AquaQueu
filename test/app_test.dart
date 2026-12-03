import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aquaqueu/app.dart';
import 'package:aquaqueu/shared.dart';

import 'test_dependencies.dart';

void main() {
  test('Material 3 theme uses the AquaQueue design palette', () {
    expect(AppTheme.light.useMaterial3, isTrue);
    expect(AppColors.primary, const Color(0xFF1688C7));
    expect(AppColors.darkBlue, const Color(0xFF075985));
    expect(AppColors.lightBlue, const Color(0xFFE0F2FE));
    expect(AppColors.background, const Color(0xFFF8FCFF));
    expect(AppColors.white, const Color(0xFFFFFFFF));
    expect(AppColors.primaryText, const Color(0xFF172B3A));
    expect(AppColors.secondaryText, const Color(0xFF64748B));
    expect(AppColors.border, const Color(0xFFDCEAF3));
    expect(AppColors.success, const Color(0xFF16A34A));
    expect(AppColors.warning, const Color(0xFFF59E0B));
    expect(AppColors.error, const Color(0xFFDC2626));
    expect(AppTheme.light.colorScheme.primary, AppColors.primary);
  });

  testWidgets('application launches and shows AquaQueue', (tester) async {
    await tester.pumpWidget(createTestApp());
    await tester.pumpAndSettle();

    expect(find.text('AquaQueue'), findsOneWidget);
  });

  testWidgets('unknown routes show the fallback page', (tester) async {
    await tester.pumpWidget(createTestApp());
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.text('AquaQueue'))).pushNamed('/missing');
    await tester.pumpAndSettle();

    expect(find.text('Page not found'), findsOneWidget);
    expect(find.text('This page is unavailable.'), findsOneWidget);
  });
}
