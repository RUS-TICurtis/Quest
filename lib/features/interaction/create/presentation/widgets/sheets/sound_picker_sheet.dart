import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class SoundPickerSheet {
  static void show({
    required BuildContext context,
    required String? selectedSoundTitle,
    required ValueChanged<String?> onSelectSound,
  }) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF17212B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final tracks = [
          {'title': 'Original Sound (Device Audio)', 'duration': 'Standard'},
          {'title': 'Chill Lo-Fi Beat', 'duration': '0:45'},
          {'title': 'Quest Adventure Theme', 'duration': '0:30'},
          {'title': 'Midnight Neon Synth', 'duration': '0:15'},
          {'title': 'Acoustic Sunrise', 'duration': '1:00'},
        ];
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Text(
                      'Select Soundtrack',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    if (selectedSoundTitle != null)
                      TextButton(
                        onPressed: () {
                          onSelectSound(null);
                          Navigator.pop(ctx);
                        },
                        child: const Text('Clear',
                            style: TextStyle(color: Colors.redAccent)),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                ...tracks.map((t) {
                  final isSelected = selectedSoundTitle == t['title'];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? const Color(0xFF2AABEE)
                            : Colors.white12,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isSelected ? LucideIcons.music : LucideIcons.play,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    title: Text(
                      t['title']!,
                      style: TextStyle(
                        color: isSelected
                            ? const Color(0xFF2AABEE)
                            : Colors.white,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.w500,
                        fontSize: 14.5,
                      ),
                    ),
                    subtitle: Text(
                      t['duration']!,
                      style:
                          const TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                    trailing: isSelected
                        ? const Icon(LucideIcons.check, color: Color(0xFF2AABEE))
                        : null,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onSelectSound(t['title']);
                      Navigator.pop(ctx);
                    },
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }
}
