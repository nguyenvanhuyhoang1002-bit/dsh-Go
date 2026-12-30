import 'package:dsh_app/ui/shell/nova_mascot_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('plays the supplied NOVA rabbit GIF and its idle motion', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: NovaMascotMotion(height: 64))),
      ),
    );

    final state = tester.state<NovaMascotMotionState>(find.byType(NovaMascotMotion));
    expect(state.isMoving, isTrue);
    final initialPhase = state.motionValue;
    await tester.pump(const Duration(milliseconds: 480));
    expect(state.motionValue, isNot(initialPhase));

    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<AssetImage>());
    expect((image.image as AssetImage).assetName, NovaMascotMotion.asset);
    expect(NovaMascotMotion.asset, 'assets/nova/nova_mascot.gif');
  });

  testWidgets('stops both motion layers when reduced animations are requested', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: const Scaffold(body: Center(child: NovaMascotMotion(height: 64))),
        ),
      ),
    );

    final state = tester.state<NovaMascotMotionState>(find.byType(NovaMascotMotion));
    expect(state.isMoving, isFalse);
    await tester.pump(const Duration(seconds: 2));
    expect(state.isMoving, isFalse);
  });

  testWidgets('respects TickerMode and explicit pause', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: TickerMode(
          enabled: false,
          child: Scaffold(body: Center(child: NovaMascotMotion(height: 64))),
        ),
      ),
    );
    var state = tester.state<NovaMascotMotionState>(find.byType(NovaMascotMotion));
    expect(state.isMoving, isFalse);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: NovaMascotMotion(height: 64, paused: true))),
      ),
    );
    state = tester.state<NovaMascotMotionState>(find.byType(NovaMascotMotion));
    expect(state.isMoving, isFalse);
  });
  testWidgets('freezes in the background and resumes when the app is visible', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Center(child: NovaMascotMotion(height: 64)))),
    );
    final state = tester.state<NovaMascotMotionState>(find.byType(NovaMascotMotion));
    expect(state.isMoving, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    expect(state.isMoving, isFalse);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(state.isMoving, isTrue);
  });

}
