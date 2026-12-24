import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/flat_section.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/data/chat_repository_interface.dart';
import 'package:quest/features/interaction/messaging/domain/chat_link_config.dart';
import 'package:quest/features/interaction/messaging/domain/chat_permissions.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/creation/contact_picker_step.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/creation/container_avatar_picker.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/creation/handle_availability_field.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/creation/private_invite_link_card.dart';

/// 3-Step Channel Creation Wizard (flat, edge-to-edge native messaging layout).
class CreateChannelScreen extends ConsumerStatefulWidget {
  const CreateChannelScreen({super.key});

  @override
  ConsumerState<CreateChannelScreen> createState() =>
      _CreateChannelScreenState();
}

class _CreateChannelScreenState extends ConsumerState<CreateChannelScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descController = TextEditingController();
  final TextEditingController _handleController = TextEditingController();

  int _currentStep = 0;
  String? _avatarLocalPath;
  bool _isPublic = true;
  bool _isHandleAvailable = false;
  bool _isCheckingHandle = false;
  bool _handleEditedManually = false;
  bool _restrictSaving = false;
  bool _isCreating = false;

  final Set<String> _selectedUserIds = {};
  final List<Map<String, dynamic>> _selectedUsers = [];
  List<Map<String, dynamic>> _availableUsers = [];
  bool _isLoadingUsers = false;
  bool _usersLoaded = false;

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _handleController.dispose();
    super.dispose();
  }

  Future<void> _ensureUsersLoaded() async {
    if (_usersLoaded) return;
    setState(() => _isLoadingUsers = true);
    try {
      final currentUserId = Supabase.instance.client.auth.currentUser?.id;
      final res = await Supabase.instance.client
          .from('profiles')
          .select('id, name, username, avatar_url, bio')
          .neq('id', currentUserId ?? '')
          .order('name', ascending: true)
          .limit(200);
      if (mounted) {
        setState(() {
          _availableUsers = List<Map<String, dynamic>>.from(res);
          _isLoadingUsers = false;
          _usersLoaded = true;
        });
      }
    } catch (e) {
      debugPrint('[CreateChannelScreen] Error loading users: $e');
      if (mounted) setState(() => _isLoadingUsers = false);
    }
  }

  void _toggleUser(Map<String, dynamic> user) {
    final id = user['id'] as String;
    setState(() {
      if (_selectedUserIds.contains(id)) {
        _selectedUserIds.remove(id);
        _selectedUsers.removeWhere((u) => u['id'] == id);
      } else {
        _selectedUserIds.add(id);
        _selectedUsers.add(user);
      }
    });
  }

  bool get _canAdvanceStep0 => _nameController.text.trim().isNotEmpty;

  bool get _canAdvanceStep1 =>
      !_isPublic || (_isHandleAvailable && !_isCheckingHandle);

  Future<void> _handleCreateChannel() async {
    if (_isCreating || !_canAdvanceStep0 || !_canAdvanceStep1) return;
    HapticFeedback.mediumImpact();
    setState(() => _isCreating = true);
    try {
      final config = ContainerCreationConfig(
        type: ContainerType.channel,
        title: _nameController.text.trim(),
        description: _descController.text.trim(),
        avatarLocalPath: _avatarLocalPath,
        isPublic: _isPublic,
        handle: _isPublic
            ? ChatLinkConfig.normalizeHandle(_handleController.text)
            : null,
        restrictSavingContent: _restrictSaving,
        initialMemberIds: _selectedUserIds.toList(),
      );
      final roomId = await ref.read(chatProvider.notifier).createContainer(config);
      if (mounted) context.pushReplacement('/connect/$roomId');
    } catch (e) {
      if (mounted) {
        setState(() => _isCreating = false);
        final errLower = e.toString().toLowerCase();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is ChatAvatarUploadException
                  ? "Couldn't upload photo. Try again."
                  : e is ChatAuthenticationException
                      ? 'Sign in to create a channel.'
                      : errLower.contains('handle is already taken')
                          ? 'That handle is already taken. Choose another.'
                          : "Couldn't create channel. Try again.",
            ),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    const titles = ['New Channel', 'Channel Type', 'Add Subscribers'];

    return PopScope(
      canPop: _currentStep == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _currentStep > 0) {
          setState(() => _currentStep -= 1);
        }
      },
      child: Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(0.5),
          child: FlatHairlineDivider(),
        ),
        leading: IconButton(
          tooltip: 'Back',
          icon: Icon(LucideIcons.arrowLeft, color: colors.textPrimary),
          onPressed: () {
            if (_currentStep > 0) {
              setState(() => _currentStep -= 1);
            } else {
              context.pop();
            }
          },
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titles[_currentStep],
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              'Step ${_currentStep + 1} of 3',
              style: TextStyle(color: colors.textMuted, fontSize: 12),
            ),
          ],
        ),
        actions: [
          if (_currentStep == 2)
            TextButton(
              onPressed: _isCreating ? null : _handleCreateChannel,
              child: Text(
                _selectedUserIds.isEmpty ? 'Skip' : 'Create',
                style: TextStyle(
                  color: colors.questBlue,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
      body: _currentStep == 0
          ? _buildMetadataStep(context)
          : (_currentStep == 1
              ? _buildTypeAndLinkStep(context)
              : ContactPickerStep(
                  users: _availableUsers,
                  selectedUserIds: _selectedUserIds,
                  selectedUsers: _selectedUsers,
                  isLoading: _isLoadingUsers,
                  onToggleUser: _toggleUser,
                  searchHint: 'Search founding subscribers...',
                )),
      floatingActionButton: _buildFab(context),
      ),
    );
  }

  Widget _buildFab(BuildContext context) {
    final colors = context.colors;
    if (_currentStep == 0) {
      return FloatingActionButton(
        elevation: 0,
        backgroundColor: _canAdvanceStep0 ? colors.questBlue : colors.border,
        onPressed: _canAdvanceStep0
            ? () {
                HapticFeedback.lightImpact();
                setState(() => _currentStep = 1);
              }
            : null,
        child: const Icon(LucideIcons.arrowRight, color: Colors.white),
      );
    }
    if (_currentStep == 1) {
      return FloatingActionButton(
        elevation: 0,
        backgroundColor: _canAdvanceStep1 ? colors.questBlue : colors.border,
        onPressed: _canAdvanceStep1
            ? () {
                HapticFeedback.lightImpact();
                _ensureUsersLoaded();
                setState(() => _currentStep = 2);
              }
            : null,
        child: const Icon(LucideIcons.arrowRight, color: Colors.white),
      );
    }
    return FloatingActionButton(
      elevation: 0,
      backgroundColor: colors.questBlue,
      onPressed: _isCreating ? null : _handleCreateChannel,
      child: _isCreating
          ? const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                color: Colors.white,
                strokeWidth: 2,
              ),
            )
          : const Icon(LucideIcons.check, color: Colors.white),
    );
  }

  Widget _buildMetadataStep(BuildContext context) {
    final colors = context.colors;
    return ListView(
      padding: const EdgeInsets.only(bottom: 100),
      children: [
        Container(
          color: colors.surface,
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
          child: Column(
            children: [
              Row(
                children: [
                  ContainerAvatarPicker(
                    size: 72,
                    localImagePath: _avatarLocalPath,
                    fallbackIcon: LucideIcons.megaphone,
                    accentColor: const Color(0xFFF59E0B),
                    onImagePicked: (p) => setState(() => _avatarLocalPath = p),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TextField(
                      controller: _nameController,
                      textCapitalization: TextCapitalization.sentences,
                      maxLength: 100,
                      onChanged: (val) {
                        if (!_handleEditedManually) {
                          _handleController.text =
                              ChatLinkConfig.slugifyHandle(val);
                          _isHandleAvailable = false;
                        }
                        setState(() {});
                      },
                      style: TextStyle(color: colors.textPrimary, fontSize: 16),
                      cursorColor: colors.questBlue,
                      decoration: InputDecoration(
                        hintText: 'Channel name',
                        hintStyle: TextStyle(color: colors.textMuted),
                        counterStyle:
                            TextStyle(color: colors.textMuted, fontSize: 11),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                ],
              ),
              const FlatHairlineDivider(),
              const SizedBox(height: 6),
              TextField(
                controller: _descController,
                textCapitalization: TextCapitalization.sentences,
                maxLines: 4,
                minLines: 2,
                style: TextStyle(color: colors.textPrimary, fontSize: 14.5),
                cursorColor: colors.questBlue,
                decoration: InputDecoration(
                  hintText: 'Description (optional)',
                  hintStyle: TextStyle(color: colors.textMuted),
                  border: InputBorder.none,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Text(
            'You can provide an optional description for your channel.',
            style: TextStyle(color: colors.textMuted, fontSize: 12.5),
          ),
        ),
      ],
    );
  }

  Widget _buildTypeAndLinkStep(BuildContext context) {
    final colors = context.colors;
    return ListView(
      padding: const EdgeInsets.only(bottom: 100),
      children: [
        const FlatSectionHeader('Channel Type'),
        FlatSection(
          dividerIndent: 52,
          children: [
            _radioRow(
              context,
              selected: _isPublic,
              title: 'Public Channel',
              subtitle:
                  'Public channels can be found via search and anyone can join.',
              onTap: () => setState(() => _isPublic = true),
            ),
            _radioRow(
              context,
              selected: !_isPublic,
              title: 'Private Channel',
              subtitle: 'Private channels can only be joined via an invite link.',
              onTap: () => setState(() => _isPublic = false),
            ),
          ],
        ),
        const FlatSectionBand(),
        if (_isPublic)
          Container(
            color: colors.surface,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: HandleAvailabilityField(
              controller: _handleController,
              suggestions: ChatLinkConfig.suggestHandles(_nameController.text),
              onUserEdited: () => _handleEditedManually = true,
              onCheckAvailability: (h) =>
                  ref.read(chatProvider.notifier).checkHandleAvailability(h),
              onStatusChanged: ({required isAvailable, required isChecking}) {
                if (!mounted) return;
                setState(() {
                  _isHandleAvailable = isAvailable;
                  _isCheckingHandle = isChecking;
                });
              },
            ),
          )
        else
          const PrivateInviteLinkCard(),
        const FlatSectionBand(),
        FlatSection(
          children: [
            SwitchListTile.adaptive(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              activeThumbColor: colors.questBlue,
              secondary: Icon(LucideIcons.shield, color: colors.questBlue, size: 20),
              title: Text(
                'Restrict Saving Content',
                style: TextStyle(color: colors.textPrimary, fontSize: 15),
              ),
              subtitle: Text(
                'Prevent forwarding messages and saving media',
                style: TextStyle(color: colors.textMuted, fontSize: 12.5),
              ),
              value: _restrictSaving,
              onChanged: (v) {
                HapticFeedback.selectionClick();
                setState(() => _restrictSaving = v);
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _radioRow(
    BuildContext context, {
    required bool selected,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final colors = context.colors;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Icon(
        selected ? LucideIcons.circleDot : LucideIcons.circle,
        color: selected ? colors.questBlue : colors.textMuted,
        size: 20,
      ),
      title: Text(
        title,
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(color: colors.textMuted, fontSize: 12.5),
      ),
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
    );
  }
}
