import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:quest/core/media/overlays/media_overlay_item.dart';
import 'package:quest/core/utils/inline_markdown_editing_controller.dart';
import 'package:quest/core/widgets/media_overlay_content.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('MediaOverlayItem fontStyle & textAlign serialization', () {
    test('round-trips fontStyle and textAlign in JSON', () {
      const original = MediaOverlayItem(
        id: 'cap_1',
        type: MediaOverlayType.caption,
        text: 'Hello Quest',
        styleMode: CaptionStyleMode.solidPill,
        fontStyle: CaptionFontStyle.script,
        textAlign: TextAlign.left,
        color: Colors.white,
      );

      final decoded = MediaOverlayItem.fromJson(original.toJson());
      expect(decoded.fontStyle, CaptionFontStyle.script);
      expect(decoded.textAlign, TextAlign.left);
      expect(decoded.styleMode, CaptionStyleMode.solidPill);
    });

    test('defaults safely for legacy JSON missing fontStyle and textAlign', () {
      final decoded = MediaOverlayItem.fromJson({
        'id': 'legacy_1',
        'type': 'caption',
        'text': 'Legacy',
        'styleIndex': 1,
      });
      expect(decoded.styleMode, CaptionStyleMode.translucentPill);
      expect(decoded.fontStyle, CaptionFontStyle.sans);
      expect(decoded.textAlign, TextAlign.center);
    });
  });

  group('MediaOverlayContent Per-Line Pill & Contrast Rendering', () {
    test('inverts foreground text color at luminance > 0.65', () {
      expect(MediaOverlayContent.contrastForegroundFor(Colors.white), Colors.black);
      expect(MediaOverlayContent.contrastForegroundFor(Colors.yellow), Colors.black);
      expect(MediaOverlayContent.contrastForegroundFor(Colors.black87), Colors.white);
      expect(
        MediaOverlayContent.contrastForegroundFor(const Color(0xFF1D4ED8)),
        Colors.white,
      );
    });

    testWidgets('renders all 6 styles with multi-line text without errors', (
      tester,
    ) async {
      for (final mode in CaptionStyleMode.values) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: MediaOverlayContent(
                  item: MediaOverlayItem(
                    id: 'test_${mode.name}',
                    type: MediaOverlayType.caption,
                    text: 'Line one is long enough to wrap\nLine two',
                    styleMode: mode,
                    fontStyle: CaptionFontStyle.sans,
                    textAlign: TextAlign.center,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('InlineMarkdownEditingController', () {
    test('styles *bold*, _italic_, ~strike~, and ```mono``` preserving text length', () {
      const input = 'Hi *bold* _italic_ ~strike~ ```code```!';
      final span = buildInlineMarkdownSpan(
        input,
        const TextStyle(color: Colors.white),
        preserveMarkers: true,
      );

      // Reconstructed plain text must match input length 1:1 so cursor offsets never drift
      expect(span.toPlainText(), input);

      final children = span.children!.whereType<TextSpan>().toList();
      expect(
        children.any((s) => s.text == 'bold' && s.style?.fontWeight == FontWeight.w700),
        isTrue,
      );
      expect(
        children.any((s) => s.text == 'italic' && s.style?.fontStyle == FontStyle.italic),
        isTrue,
      );
      expect(
        children.any(
          (s) => s.text == 'strike' && s.style?.decoration == TextDecoration.lineThrough,
        ),
        isTrue,
      );
      expect(
        children.any((s) => s.text == 'code' && s.style?.fontFamily == 'monospace'),
        isTrue,
      );
    });
  });
}
