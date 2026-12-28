import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/storage/local_database_service.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/video/feed_video_pool.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/identity/settings/presentation/dialogs/change_password_dialog.dart';
import 'package:quest/features/identity/settings/presentation/dialogs/delete_account_dialog.dart';
import 'package:quest/features/identity/settings/presentation/dialogs/sign_out_dialog.dart';
import 'package:quest/features/identity/settings/presentation/dialogs/theme_palette_sheet.dart';
import 'package:quest/features/identity/settings/presentation/widgets/settings_profile_card.dart';
import 'package:quest/features/identity/settings/presentation/widgets/settings_section_card.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  static const List<({String name, Color color})> _accentColors = [
    (name: 'Quest Blue', color: Color(0xFF007AFF)),
    (name: 'Emerald', color: Color(0xFF10B981)),
    (name: 'Aurora Purple', color: Color(0xFF8B5CF6)),
    (name: 'Crimson', color: Color(0xFFEF4444)),
    (name: 'Gold', color: Color(0xFFF59E0B)),
  ];

  bool _directMessages = true;
  bool _groupMessages = true;
  bool _questReminders = true;
  bool _eventAlerts = true;
  bool _soundEnabled = true;
  bool _hapticFeedback = true;
  String _storyPrivacy = 'Everyone';
  bool _readReceipts = true;
  bool _autoDownloadWifiOnly = true;
  String _selectedTheme = 'Midnight OLED';
  String _selectedAccent = 'Quest Blue';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final prefs = ref.read(localStorageServiceProvider);
      if (!mounted) return;
      setState(() {
        _directMessages = prefs.notifyDMs;
        _groupMessages = prefs.notifyGroups;
        _questReminders = prefs.notifyQuests;
        _eventAlerts = prefs.notifyEvents;
        _soundEnabled = prefs.soundEnabled;
        _hapticFeedback = prefs.hapticEnabled;
        _storyPrivacy = prefs.storyPrivacy;
        _readReceipts = prefs.readReceipts;
        _autoDownloadWifiOnly = prefs.wifiOnly;
        _selectedTheme = prefs.selectedTheme;
        _selectedAccent = prefs.selectedAccent;
      });
    });
  }

  Widget _switchTile({
    required IconData icon,
    required String title,
    String? subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final colors = context.colors;
    return SwitchListTile.adaptive(
      secondary: Icon(icon, color: colors.questBlue),
      value: value,
      title: Text(
        title,
        style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w600),
      ),
      subtitle: subtitle != null
          ? Text(subtitle, style: TextStyle(color: colors.textMuted, fontSize: 12))
          : null,
      activeTrackColor: colors.questBlue,
      onChanged: onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final userState = ref.watch(userProvider).value ?? UserState.initial();
    final email =
        Supabase.instance.client.auth.currentUser?.email ??
            'quest_explorer@quest.app';
    final prefs = ref.read(localStorageServiceProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('Settings'),
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(LucideIcons.arrowLeft),
          onPressed: () {
            HapticFeedback.lightImpact();
            context.canPop() ? context.pop() : context.go('/profile');
          },
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        children: [
          SettingsProfileCard(userState: userState, email: email),
          const SizedBox(height: 24),

          const SettingsSectionHeader('Account & Security'),
          SettingsSectionCard(
            children: [
              ListTile(
                leading: Icon(LucideIcons.mail, color: colors.questBlue),
                title: Text('Email Address',
                    style: TextStyle(
                        color: colors.textPrimary, fontWeight: FontWeight.w600)),
                subtitle: Text(email,
                    style: TextStyle(color: colors.textMuted, fontSize: 12)),
              ),
              const SettingsDivider(),
              ListTile(
                leading: Icon(LucideIcons.keyRound, color: colors.questBlue),
                title: Text('Change Password',
                    style: TextStyle(
                        color: colors.textPrimary, fontWeight: FontWeight.w600)),
                subtitle: Text('Update your password',
                    style: TextStyle(color: colors.textMuted, fontSize: 12)),
                trailing: Icon(LucideIcons.chevronRight, color: colors.textMuted),
                onTap: () {
                  HapticFeedback.lightImpact();
                  ChangePasswordDialog.show(context);
                },
              ),
              const SettingsDivider(),
              ListTile(
                leading: Icon(LucideIcons.eye, color: colors.questBlue),
                title: Text('Story & Status Privacy',
                    style: TextStyle(
                        color: colors.textPrimary, fontWeight: FontWeight.w600)),
                subtitle: Text(_storyPrivacy,
                    style: TextStyle(color: colors.textMuted, fontSize: 12)),
                trailing: Icon(LucideIcons.chevronRight, color: colors.textMuted),
                onTap: () {
                  HapticFeedback.lightImpact();
                  setState(() {
                    _storyPrivacy = _storyPrivacy == 'Everyone'
                        ? 'Followers Only'
                        : 'Everyone';
                  });
                  prefs.setString(
                    LocalStorageService.keyStoryPrivacy,
                    _storyPrivacy,
                  );
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Story privacy set to: $_storyPrivacy'),
                      backgroundColor: colors.card,
                    ),
                  );
                },
              ),
              const SettingsDivider(),
              _switchTile(
                icon: LucideIcons.checkCheck,
                title: 'Read Receipts',
                subtitle: 'Let others know when you read their messages',
                value: _readReceipts,
                onChanged: (v) {
                  setState(() => _readReceipts = v);
                  prefs.setBool(LocalStorageService.keyReadReceipts, v);
                },
              ),
              const SettingsDivider(),
              ListTile(
                leading: Icon(LucideIcons.trash2, color: colors.crimson),
                title: Text('Delete Account',
                    style: TextStyle(
                        color: colors.crimson, fontWeight: FontWeight.w600)),
                subtitle: Text('Permanently delete your account and data',
                    style: TextStyle(color: colors.textMuted, fontSize: 12)),
                trailing: Icon(LucideIcons.chevronRight, color: colors.textMuted),
                onTap: () {
                  HapticFeedback.lightImpact();
                  DeleteAccountDialog.show(context);
                },
              ),
            ],
          ),
          const SizedBox(height: 24),

          const SettingsSectionHeader('Appearance & Theme'),
          SettingsSectionCard(
            children: [
              ListTile(
                leading: Icon(LucideIcons.moon, color: colors.gold),
                title: Text('Theme Palette',
                    style: TextStyle(
                        color: colors.textPrimary, fontWeight: FontWeight.w600)),
                subtitle: Text('$_selectedTheme (Active)',
                    style: TextStyle(color: colors.textMuted, fontSize: 12)),
                trailing: Icon(LucideIcons.chevronRight, color: colors.textMuted),
                onTap: () => ThemePaletteSheet.show(
                  context,
                  selectedTheme: _selectedTheme,
                  onSelected: (t) {
                    setState(() => _selectedTheme = t);
                    prefs.setString(LocalStorageService.keySelectedTheme, t);
                  },
                ),
              ),
              const SettingsDivider(),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Accent Color',
                        style: TextStyle(
                            color: colors.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontSize: 14)),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: _accentColors.map((acc) {
                        final isSelected = _selectedAccent == acc.name;
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _selectedAccent = acc.name);
                            prefs.setString(
                              LocalStorageService.keySelectedAccent,
                              acc.name,
                            );
                          },
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: acc.color,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isSelected
                                    ? Colors.white
                                    : Colors.transparent,
                                width: 3,
                              ),
                              boxShadow: isSelected
                                  ? [
                                      BoxShadow(
                                        color: acc.color.withValues(alpha: 0.5),
                                        blurRadius: 10,
                                        spreadRadius: 2,
                                      ),
                                    ]
                                  : null,
                            ),
                            child: isSelected
                                ? const Icon(LucideIcons.check,
                                    color: Colors.white, size: 22)
                                : null,
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const SettingsDivider(),
              _switchTile(
                icon: LucideIcons.vibrate,
                title: 'Tactile Haptics',
                subtitle: 'Vibrations on state transitions and haptic taps',
                value: _hapticFeedback,
                onChanged: (v) {
                  setState(() => _hapticFeedback = v);
                  prefs.setBool(LocalStorageService.keyHapticEnabled, v);
                },
              ),
            ],
          ),
          const SizedBox(height: 24),

          const SettingsSectionHeader('Notifications & Sounds'),
          SettingsSectionCard(
            children: [
              _switchTile(
                icon: LucideIcons.messageCircle,
                title: 'Direct Messages',
                value: _directMessages,
                onChanged: (v) {
                  setState(() => _directMessages = v);
                  prefs.setBool(LocalStorageService.keyNotifyDMs, v);
                },
              ),
              const SettingsDivider(),
              _switchTile(
                icon: LucideIcons.users,
                title: 'Group & Community Chats',
                value: _groupMessages,
                onChanged: (v) {
                  setState(() => _groupMessages = v);
                  prefs.setBool(LocalStorageService.keyNotifyGroups, v);
                },
              ),
              const SettingsDivider(),
              _switchTile(
                icon: LucideIcons.calendarCheck,
                title: 'Event RSVP Reminders',
                subtitle: '1 hour before scheduled events',
                value: _eventAlerts,
                onChanged: (v) {
                  setState(() => _eventAlerts = v);
                  prefs.setBool(LocalStorageService.keyNotifyEvents, v);
                },
              ),
              const SettingsDivider(),
              _switchTile(
                icon: LucideIcons.award,
                title: 'Daily Quest Reset Alerts',
                value: _questReminders,
                onChanged: (v) {
                  setState(() => _questReminders = v);
                  prefs.setBool(LocalStorageService.keyNotifyQuests, v);
                },
              ),
              const SettingsDivider(),
              _switchTile(
                icon: LucideIcons.volume2,
                title: 'In-App Sounds',
                value: _soundEnabled,
                onChanged: (v) {
                  setState(() => _soundEnabled = v);
                  prefs.setBool(LocalStorageService.keySoundEnabled, v);
                },
              ),
            ],
          ),
          const SizedBox(height: 24),

          const SettingsSectionHeader('Data & Storage'),
          SettingsSectionCard(
            children: [
              _switchTile(
                icon: LucideIcons.wifi,
                title: 'Auto-Download on Wi-Fi Only',
                subtitle: 'Saves cellular data when viewing feeds and stories',
                value: _autoDownloadWifiOnly,
                onChanged: (v) {
                  setState(() => _autoDownloadWifiOnly = v);
                  prefs.setBool(LocalStorageService.keyWifiOnly, v);
                },
              ),
              const SettingsDivider(),
              ListTile(
                leading: Icon(LucideIcons.hardDrive, color: colors.questBlue),
                title: Text('Manage Storage & Backups',
                    style: TextStyle(
                        color: colors.textPrimary, fontWeight: FontWeight.w600)),
                subtitle: Text(
                    'Quest folders, gallery visibility, local backups & trash',
                    style: TextStyle(color: colors.textMuted, fontSize: 12)),
                trailing: Icon(LucideIcons.chevronRight, color: colors.textMuted),
                onTap: () {
                  HapticFeedback.lightImpact();
                  context.push('/settings/storage');
                },
              ),
              const SettingsDivider(),
              ListTile(
                leading: Icon(LucideIcons.eraser, color: colors.questBlue),
                title: Text('Clear Downloaded Media',
                    style: TextStyle(
                        color: colors.textPrimary, fontWeight: FontWeight.w600)),
                subtitle: Text('Free up temporary image and video storage',
                    style: TextStyle(color: colors.textMuted, fontSize: 12)),
                trailing: Icon(LucideIcons.chevronRight, color: colors.textMuted),
                onTap: () async {
                  HapticFeedback.mediumImpact();
                  PaintingBinding.instance.imageCache.clear();
                  PaintingBinding.instance.imageCache.clearLiveImages();
                  try {
                    ref.read(feedVideoPoolProvider.notifier).clearAll();
                    final localDb = ref.read(localDatabaseProvider);
                    await localDb.clearFeedVideoCache();
                    await localDb.clearStoryCache();
                  } catch (_) {}
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: const Text('Downloaded media cleared'),
                        backgroundColor: colors.emerald,
                      ),
                    );
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 24),

          SettingsSectionCard(
            children: [
              ListTile(
                leading: Icon(LucideIcons.shieldCheck, color: colors.emerald),
                title: Text('Organization & Host Portal',
                    style: TextStyle(
                        color: colors.textPrimary, fontWeight: FontWeight.bold)),
                subtitle: Text('Access community management and analytics',
                    style: TextStyle(color: colors.textMuted, fontSize: 12)),
                trailing: Icon(LucideIcons.chevronRight, color: colors.textMuted),
                onTap: () {
                  HapticFeedback.lightImpact();
                  context.push('/organization');
                },
              ),
            ],
          ),
          const SizedBox(height: 24),

          SettingsSectionCard(
            children: [
              ListTile(
                leading: Icon(LucideIcons.logOut, color: colors.crimson),
                title: Text('Sign Out',
                    style: TextStyle(
                        color: colors.crimson, fontWeight: FontWeight.bold)),
                subtitle: Text('Sign out of your account',
                    style: TextStyle(color: colors.textMuted, fontSize: 12)),
                onTap: () {
                  HapticFeedback.lightImpact();
                  SignOutDialog.show(context);
                },
              ),
            ],
          ),
          const SizedBox(height: 32),
          Center(
            child: Text(
              'Quest • Version 2.0.0 (Build 42)',
              style: TextStyle(color: colors.textMuted, fontSize: 12),
            ),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}
