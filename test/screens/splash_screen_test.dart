import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shell/screens/splash_screen.dart';

void main() {
  testWidgets('SplashScreen stays visible for at least 3 seconds',
      (tester) async {
    var finished = false;
    final initCompleter = Completer<void>();

    await tester.pumpWidget(
      MaterialApp(
        home: SplashScreen(
          initializationFuture: initCompleter.future,
          onFinished: () => finished = true,
        ),
      ),
    );

    expect(find.text('Entering the Wild...'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);

    // Complete initialization immediately; splash must still wait 3 seconds.
    initCompleter.complete();
    await tester.pump(const Duration(seconds: 2));
    expect(finished, isFalse);

    await tester.pump(const Duration(seconds: 1));
    expect(finished, isTrue);
  });

  testWidgets('SplashScreen waits for initializationFuture if slower than 3s',
      (tester) async {
    var finished = false;
    final initCompleter = Completer<void>();

    await tester.pumpWidget(
      MaterialApp(
        home: SplashScreen(
          initializationFuture: initCompleter.future,
          onFinished: () => finished = true,
        ),
      ),
    );

    await tester.pump(const Duration(seconds: 4));
    expect(finished, isFalse);

    initCompleter.complete();
    await tester.pump();
    expect(finished, isTrue);
  });
}
