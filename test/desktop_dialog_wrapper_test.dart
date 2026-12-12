import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tubesavely/app/modules/desktop/widgets/desktop_dialog_wrapper.dart';

void main() {
  for (final platform in [
    TargetPlatform.macOS,
    TargetPlatform.windows,
    TargetPlatform.linux,
  ]) {
    testWidgets('close follows $platform window conventions in RTL',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(platform: platform),
        home: Builder(builder: (context) {
          return TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => const Directionality(
                textDirection: TextDirection.rtl,
                child: DesktopDialogWrapper(child: Text('Content')),
              ),
            ),
            child: const Text('Open'),
          );
        }),
      ));

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final dialog = tester.getRect(find.byType(DesktopDialogWrapper));
      final close = find.byTooltip('Close');
      final center = tester.getCenter(close);
      if (platform == TargetPlatform.macOS) {
        expect(center.dx - dialog.left, lessThan(dialog.right - center.dx));
      } else {
        expect(dialog.right - center.dx, lessThan(center.dx - dialog.left));
      }

      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(find.text('Content'), findsNothing);
    });
  }
}
