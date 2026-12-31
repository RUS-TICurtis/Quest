import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/services/call_hardware_service.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Mobile Telegram/WhatsApp-style audio output route picker sheet (Bluetooth,
/// Earpiece, Speaker, Wired Headset) following anti-card edge-to-edge rows.
class CallAudioRouteSheet extends StatelessWidget {
  final List<CallAudioRouteInfo> routes;
  final CallAudioRoute activeRoute;
  final ValueChanged<CallAudioRoute> onSelect;

  const CallAudioRouteSheet({
    super.key,
    required this.routes,
    required this.activeRoute,
    required this.onSelect,
  });

  static const IconData _bluetoothIcon = LucideIcons.bluetooth;
  static const IconData _speakerIcon = LucideIcons.volume2;
  static const IconData _earpieceIcon = LucideIcons.phone;
  static const IconData _headsetIcon = LucideIcons.headphones;
  static const IconData _checkIcon = LucideIcons.check;

  IconData _iconFor(CallAudioRoute route) => switch (route) {
        CallAudioRoute.bluetooth => _bluetoothIcon,
        CallAudioRoute.speaker => _speakerIcon,
        CallAudioRoute.wiredHeadset => _headsetIcon,
        CallAudioRoute.earpiece => _earpieceIcon,
      };

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: colors.textPrimary.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Audio output',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            Divider(
              height: 0.5,
              thickness: 0.5,
              color: colors.border.withValues(alpha: 0.45),
            ),
            for (int i = 0; i < routes.length; i++) ...[
              InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onSelect(routes[i].route);
                  Navigator.of(context).pop();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _iconFor(routes[i].route),
                        size: 20,
                        color: routes[i].route == activeRoute
                            ? AppColors.emerald
                            : colors.textSecondary,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          routes[i].label,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 15,
                            fontWeight: routes[i].route == activeRoute
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                      if (routes[i].route == activeRoute)
                        const Icon(
                          _checkIcon,
                          size: 18,
                          color: AppColors.emerald,
                        ),
                    ],
                  ),
                ),
              ),
              if (i < routes.length - 1)
                Divider(
                  height: 0.5,
                  thickness: 0.5,
                  indent: 54,
                  color: colors.border.withValues(alpha: 0.45),
                ),
            ],
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }
}
