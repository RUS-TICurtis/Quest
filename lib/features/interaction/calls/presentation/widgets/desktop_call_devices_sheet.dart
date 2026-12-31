import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/satin_modal_dialog.dart';

/// Desktop audio/video device selector for 1:1 calls (Microphone, Speaker,
/// Camera) powered directly by `livekit_client`'s `Hardware.instance`.
class DesktopCallDevicesSheet extends StatefulWidget {
  final Room room;
  final bool isVideoCall;

  const DesktopCallDevicesSheet({
    super.key,
    required this.room,
    required this.isVideoCall,
  });

  static Future<void> show(
    BuildContext context, {
    required Room room,
    required bool isVideoCall,
  }) {
    return showSatinModalDialog<void>(
      context: context,
      maxWidth: 380,
      barrierLabel: 'Dismiss device selector',
      builder: (_) => DesktopCallDevicesSheet(
        room: room,
        isVideoCall: isVideoCall,
      ),
    );
  }

  @override
  State<DesktopCallDevicesSheet> createState() =>
      _DesktopCallDevicesSheetState();
}

class _DesktopCallDevicesSheetState extends State<DesktopCallDevicesSheet> {
  List<MediaDevice> _audioInputs = const [];
  List<MediaDevice> _audioOutputs = const [];
  List<MediaDevice> _videoInputs = const [];
  String? _selectedAudioIn;
  String? _selectedAudioOut;
  String? _selectedVideoIn;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadDevices();
  }

  Future<void> _loadDevices() async {
    try {
      final devices = await Hardware.instance.enumerateDevices();
      if (!mounted) return;
      setState(() {
        _audioInputs =
            devices.where((d) => d.kind == 'audioinput').toList();
        _audioOutputs =
            devices.where((d) => d.kind == 'audiooutput').toList();
        _videoInputs =
            devices.where((d) => d.kind == 'videoinput').toList();
        _selectedAudioIn = widget.room.selectedAudioInputDeviceId;
        _selectedAudioOut = widget.room.selectedAudioOutputDeviceId;
        _selectedVideoIn = widget.room.selectedVideoInputDeviceId;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: _loading
            ? const SizedBox(
                height: 140,
                child: Center(child: CircularProgressIndicator()),
              )
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Call Devices',
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _DeviceSection(
                      icon: LucideIcons.mic,
                      title: 'Microphone',
                      devices: _audioInputs,
                      selectedId: _selectedAudioIn,
                      onSelect: (d) async {
                        try {
                          await widget.room.setAudioInputDevice(d);
                          if (mounted) {
                            setState(() => _selectedAudioIn = d.deviceId);
                          }
                        } catch (_) {}
                      },
                    ),
                    const SizedBox(height: 12),
                    _DeviceSection(
                      icon: LucideIcons.volume2,
                      title: 'Speaker',
                      devices: _audioOutputs,
                      selectedId: _selectedAudioOut,
                      onSelect: (d) async {
                        try {
                          await widget.room.setAudioOutputDevice(d);
                          if (mounted) {
                            setState(() => _selectedAudioOut = d.deviceId);
                          }
                        } catch (_) {}
                      },
                    ),
                    if (widget.isVideoCall && _videoInputs.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _DeviceSection(
                        icon: LucideIcons.video,
                        title: 'Camera',
                        devices: _videoInputs,
                        selectedId: _selectedVideoIn,
                        onSelect: (d) async {
                          try {
                            await widget.room.setVideoInputDevice(d);
                            if (mounted) {
                              setState(() => _selectedVideoIn = d.deviceId);
                            }
                          } catch (_) {}
                        },
                      ),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}

class _DeviceSection extends StatelessWidget {
  final IconData icon;
  final String title;
  final List<MediaDevice> devices;
  final String? selectedId;
  final ValueChanged<MediaDevice> onSelect;

  const _DeviceSection({
    required this.icon,
    required this.title,
    required this.devices,
    required this.selectedId,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 15, color: colors.textMuted),
            const SizedBox(width: 6),
            Text(
              title,
              style: TextStyle(
                color: colors.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (devices.isEmpty)
          Text(
            'System default',
            style: TextStyle(color: colors.textSecondary, fontSize: 13),
          )
        else
          ...devices.map((d) {
            final selected = d.deviceId == selectedId;
            return ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(
                d.label.isNotEmpty ? d.label : 'Default $title',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? colors.questBlue : colors.textPrimary,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  fontSize: 13.5,
                ),
              ),
              trailing: selected
                  ? Icon(LucideIcons.check, size: 16, color: colors.questBlue)
                  : null,
              onTap: () => onSelect(d),
            );
          }),
      ],
    );
  }
}
