import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors.dart';

/// Compact anchored desktop popover (`320×380px` max) for selecting Microphone,
/// Speaker, and Camera devices without stretching into a mobile bottom sheet.
class DesktopCallDevicesPopover extends StatefulWidget {
  final Room? room;
  final bool isVideoCall;

  const DesktopCallDevicesPopover({
    super.key,
    required this.room,
    required this.isVideoCall,
  });

  static Future<void> show(
    BuildContext context, {
    required Room? room,
    required bool isVideoCall,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.25),
      builder: (ctx) => Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 108),
          child: Material(
            color: Colors.transparent,
            child: DesktopCallDevicesPopover(
              room: room,
              isVideoCall: isVideoCall,
            ),
          ),
        ),
      ),
    );
  }

  @override
  State<DesktopCallDevicesPopover> createState() =>
      _DesktopCallDevicesPopoverState();
}

class _DesktopCallDevicesPopoverState extends State<DesktopCallDevicesPopover> {
  static const IconData _micIcon = LucideIcons.mic;
  static const IconData _speakerIcon = LucideIcons.volume2;
  static const IconData _cameraIcon = LucideIcons.video;
  static const IconData _checkIcon = LucideIcons.check;
  static const IconData _closeIcon = LucideIcons.x;

  List<MediaDevice> _mics = const [];
  List<MediaDevice> _speakers = const [];
  List<MediaDevice> _cameras = const [];
  String? _selectedMicId;
  String? _selectedSpeakerId;
  String? _selectedCameraId;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_loadDevices());
  }

  Future<void> _loadDevices() async {
    try {
      final devices = await Hardware.instance.enumerateDevices();
      if (!mounted) return;
      final room = widget.room;
      setState(() {
        _mics = devices.where((d) => d.kind == 'audioinput').toList();
        _speakers = devices.where((d) => d.kind == 'audiooutput').toList();
        _cameras = devices.where((d) => d.kind == 'videoinput').toList();
        _selectedMicId =
            room?.selectedAudioInputDeviceId ?? _mics.firstOrNull?.deviceId;
        _selectedSpeakerId =
            room?.selectedAudioOutputDeviceId ?? _speakers.firstOrNull?.deviceId;
        _selectedCameraId =
            room?.selectedVideoInputDeviceId ?? _cameras.firstOrNull?.deviceId;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _selectDevice(MediaDevice device) async {
    final room = widget.room;
    if (room == null) return;
    try {
      switch (device.kind) {
        case 'audioinput':
          await room.setAudioInputDevice(device);
          setState(() => _selectedMicId = device.deviceId);
        case 'audiooutput':
          await room.setAudioOutputDevice(device);
          setState(() => _selectedSpeakerId = device.deviceId);
        case 'videoinput':
          await room.setVideoInputDevice(device);
          setState(() => _selectedCameraId = device.deviceId);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          width: 340,
          constraints: const BoxConstraints(maxHeight: 400),
          decoration: BoxDecoration(
            color: const Color(0xFF141B2D).withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.14),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Audio & Video Devices',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(
                        _closeIcon,
                        color: Colors.white70,
                        size: 18,
                      ),
                      tooltip: 'Close',
                    ),
                  ],
                ),
              ),
              Divider(
                height: 0.5,
                thickness: 0.5,
                color: Colors.white.withValues(alpha: 0.12),
              ),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    children: [
                      _DeviceSection(
                        title: 'MICROPHONE',
                        icon: _micIcon,
                        devices: _mics,
                        selectedId: _selectedMicId,
                        checkIcon: _checkIcon,
                        onSelect: _selectDevice,
                      ),
                      _DeviceSection(
                        title: 'SPEAKER',
                        icon: _speakerIcon,
                        devices: _speakers,
                        selectedId: _selectedSpeakerId,
                        checkIcon: _checkIcon,
                        onSelect: _selectDevice,
                      ),
                      if (widget.isVideoCall)
                        _DeviceSection(
                          title: 'CAMERA',
                          icon: _cameraIcon,
                          devices: _cameras,
                          selectedId: _selectedCameraId,
                          checkIcon: _checkIcon,
                          onSelect: _selectDevice,
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeviceSection extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<MediaDevice> devices;
  final String? selectedId;
  final IconData checkIcon;
  final ValueChanged<MediaDevice> onSelect;

  const _DeviceSection({
    required this.title,
    required this.icon,
    required this.devices,
    required this.selectedId,
    required this.checkIcon,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    if (devices.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(
            children: [
              Icon(icon, size: 13, color: Colors.white54),
              const SizedBox(width: 6),
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
        ),
        for (final device in devices)
          _HoverDeviceRow(
            label: device.label.isNotEmpty ? device.label : 'Default device',
            selected: device.deviceId == selectedId,
            checkIcon: checkIcon,
            onTap: () => onSelect(device),
          ),
      ],
    );
  }
}

class _HoverDeviceRow extends StatefulWidget {
  final String label;
  final bool selected;
  final IconData checkIcon;
  final VoidCallback onTap;

  const _HoverDeviceRow({
    required this.label,
    required this.selected,
    required this.checkIcon,
    required this.onTap,
  });

  @override
  State<_HoverDeviceRow> createState() => _HoverDeviceRowState();
}

class _HoverDeviceRowState extends State<_HoverDeviceRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          color: _hovered
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.transparent,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: widget.selected ? Colors.white : Colors.white70,
                    fontSize: 13.5,
                    fontWeight:
                        widget.selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              if (widget.selected)
                Icon(widget.checkIcon, size: 16, color: AppColors.emerald),
            ],
          ),
        ),
      ),
    );
  }
}
