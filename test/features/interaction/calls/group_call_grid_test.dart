import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quest/features/interaction/calls/group/group_call_grid.dart';
import 'package:quest/features/interaction/calls/group/group_call_provider.dart';

void main() {
  test('GroupCallGrid.computeColumns adapts across participant counts and widths', () {
    expect(GroupCallGrid.computeColumns(1, 360), 1);
    expect(GroupCallGrid.computeColumns(2, 360), 1);
    expect(GroupCallGrid.computeColumns(2, 800), 2);
    expect(GroupCallGrid.computeColumns(4, 400), 2);
    expect(GroupCallGrid.computeColumns(9, 400), 3);
    expect(GroupCallGrid.computeColumns(12, 1200), 4);
  });

  testWidgets('GroupCallGrid renders 12 participants with filmstrip without overflow', (tester) async {
    final participants = List.generate(
      12,
      (i) => GroupCallParticipantTileData(
        id: 'u$i',
        name: 'Member $i',
        avatar: '',
        isSpeaking: i == 0,
        isMuted: i.isOdd,
        isLocal: i == 0,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            disableAnimations: true,
          ),
          child: Scaffold(
            backgroundColor: const Color(0xFF070B16),
            body: GroupCallGrid(participants: participants),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('You'), findsOneWidget);
    expect(find.text('Member 1'), findsOneWidget);
  });
}
