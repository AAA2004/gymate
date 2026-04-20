import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymate_app/coach_details_screen.dart';

void main() {
  testWidgets('coach details screen shows service information', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: CoachDetailsScreen(
          expertId: 'expert-1',
          name: 'Coach Omar',
          bio: 'Strength and transformation specialist.',
          expertiseType: 'Coach',
          monthlyPrice: 120,
          averageRating: 4.8,
          ratingCount: 22,
          clientCount: 48,
          isAssigned: false,
          hasPendingRequest: false,
        ),
      ),
    );

    expect(find.text('Coach Omar'), findsOneWidget);
    expect(
      find.text('Strength and transformation specialist.'),
      findsOneWidget,
    );
    expect(find.text('Request Assignment'), findsOneWidget);
    expect(find.text('Rate This Expert'), findsOneWidget);
  });
}
