import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/world/radar/data/radar_provider.dart';
import 'package:quest/features/world/radar/presentation/widgets/map_location_picker_sheet.dart';

class DropBeaconSheet {
  static void show({
    required BuildContext context,
    required RadarNotifier notifier,
    required HubLocation? currentHub,
    required bool isMember,
    required VoidCallback onPromptSignIn,
    LatLng? currentLocation,
  }) {
    if (!isMember) {
      onPromptSignIn();
      return;
    }

    final titleController = TextEditingController();
    final descController = TextEditingController();
    int selectedDurationMinutes = 120;
    LatLng? pickedLocation = currentLocation;
    String? pickedLabel;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        final colors = sheetCtx.colors;
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: colors.card,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(28)),
                  border: Border(
                    top: BorderSide(color: AppColors.coral, width: 2),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: colors.border,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.coral.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            LucideIcons.podcast,
                            color: AppColors.coral,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Ignite a Radar Beacon',
                                style: TextStyle(
                                  color: colors.textPrimary,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                pickedLabel != null
                                    ? 'Pinned at $pickedLabel'
                                    : (pickedLocation != null
                                        ? 'Pin a spontaneous meetup at your current location'
                                        : 'Broadcast a spontaneous meetup at ${currentHub?.name ?? 'current hub'}'),
                                style: TextStyle(
                                  color: colors.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed: () async {
                            final res = await MapLocationPickerSheet.show(
                              ctx,
                              initialLocation: pickedLocation,
                              initialLabel: pickedLabel ?? '',
                              title: 'Beacon Location',
                              confirmLabel: 'Pin Beacon Here',
                            );
                            if (res != null) {
                              setSheetState(() {
                                pickedLocation = res.point;
                                pickedLabel = res.label;
                              });
                            }
                          },
                          icon: Icon(
                            LucideIcons.mapPin,
                            size: 14,
                            color: colors.questBlue,
                          ),
                          label: Text(
                            'Pin',
                            style: TextStyle(
                              color: colors.questBlue,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      textCapitalization: TextCapitalization.sentences,
                      controller: titleController,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Meetup Title',
                        labelStyle: TextStyle(color: colors.textMuted),
                        hintText: 'e.g. Coffee & Fellowship, Evening Walk',
                        hintStyle: TextStyle(
                          color: colors.textMuted.withValues(alpha: 0.6),
                        ),
                        filled: true,
                        fillColor: colors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: colors.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                            color: AppColors.coral,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      textCapitalization: TextCapitalization.sentences,
                      controller: descController,
                      maxLines: 2,
                      style: TextStyle(color: colors.textPrimary),
                      decoration: InputDecoration(
                        labelText: 'Details / Where to find you',
                        labelStyle: TextStyle(color: colors.textMuted),
                        hintText: 'e.g. Sitting near the corner table…',
                        hintStyle: TextStyle(
                          color: colors.textMuted.withValues(alpha: 0.6),
                        ),
                        filled: true,
                        fillColor: colors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: colors.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                            color: AppColors.coral,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Beacon Duration',
                      style: TextStyle(
                        color: colors.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [30, 60, 120, 240].map((mins) {
                        final isSel = selectedDurationMinutes == mins;
                        final label = mins < 60 ? '${mins}m' : '${mins ~/ 60}h';
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(label),
                            selected: isSel,
                            selectedColor:
                                AppColors.coral.withValues(alpha: 0.25),
                            backgroundColor: colors.surface,
                            side: BorderSide(
                              color: isSel ? AppColors.coral : colors.border,
                            ),
                            labelStyle: TextStyle(
                              color: isSel
                                  ? AppColors.coral
                                  : colors.textMuted,
                              fontWeight: isSel
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              fontSize: 12,
                            ),
                            onSelected: (selected) {
                              if (selected) {
                                HapticFeedback.selectionClick();
                                setSheetState(() {
                                  selectedDurationMinutes = mins;
                                });
                              }
                            },
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.coral,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 4,
                        ),
                        icon: const Icon(LucideIcons.zap, size: 20),
                        label: const Text(
                          'Ignite Beacon (+50 XP)',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        onPressed: () async {
                          final title = titleController.text.trim();
                          if (title.isEmpty) {
                            ScaffoldMessenger.of(sheetCtx).showSnackBar(
                              SnackBar(
                                content: const Text(
                                  'Please provide a meetup title.',
                                ),
                                backgroundColor: colors.crimson,
                              ),
                            );
                            return;
                          }
                          HapticFeedback.heavyImpact();
                          Navigator.pop(sheetCtx);

                          final messenger = ScaffoldMessenger.of(context);
                          final success = await notifier.dropBeacon(
                            title: title,
                            description: descController.text.trim(),
                            hubId: currentHub?.id ?? 'hub_1',
                            durationMinutes: selectedDurationMinutes,
                            lat: pickedLocation?.latitude,
                            lng: pickedLocation?.longitude,
                          );

                          if (success) {
                            messenger.showSnackBar(
                              SnackBar(
                                content: const Text(
                                  '🔥 Beacon Ignited on Radar! +50 XP awarded.',
                                ),
                                backgroundColor: colors.emerald,
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      titleController.dispose();
      descController.dispose();
    });
  }
}
