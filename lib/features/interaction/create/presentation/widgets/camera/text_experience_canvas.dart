import 'package:flutter/material.dart';

class TextExperienceCanvas extends StatelessWidget {
  final List<Color> gradientColors;
  final TextEditingController textController;

  const TextExperienceCanvas({
    super.key,
    required this.gradientColors,
    required this.textController,
  });

  double _computeFontSize(int length) {
    if (length <= 40) return 18;
    if (length >= 200) return 13;
    // Linearly shrink from 18 down to 13 between 40 and 200 characters.
    return 18 - ((length - 40) / 160) * 5;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradientColors,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Center(
        child: ValueListenableBuilder<TextEditingValue>(
          valueListenable: textController,
          builder: (context, value, _) {
            final len = value.text.characters.length;
            final fontSize = _computeFontSize(len);
            return TextField(
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              controller: textController,
              textAlign: TextAlign.center,
              maxLength: 200,
              style: TextStyle(
                color: Colors.white,
                fontSize: fontSize,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
              maxLines: null,
              cursorColor: Colors.white,
              decoration: const InputDecoration(
                filled: false,
                fillColor: Colors.transparent,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                counterText: '',
              ),
            );
          },
        ),
      ),
    );
  }
}
