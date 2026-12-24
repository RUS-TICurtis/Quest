import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/core/widgets/flat_section.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/data/chat_repository_interface.dart';
import 'package:quest/features/interaction/messaging/domain/chat_link_config.dart';
import 'package:quest/features/interaction/messaging/domain/chat_permissions.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/creation/contact_picker_step.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/creation/container_avatar_picker.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/creation/container_governance_section.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/creation/handle_availability_field.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/creation/private_invite_link_card.dart';

/// 2-Step Group Creation Wizard (flat, edge-to-edge native messaging layout).
class CreateGroupScreen extends ConsumerStatefulWidget {
  const CreateGroupScreen({super.key});

  @override
  ConsumerState<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends ConsumerState<CreateGroupScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descController = TextEditingController();
  final TextEditingController _handleController = TextEditingController();

  int _currentStep = 0;
  final Set<String> _selectedUserIds = {};
  final List<Map<String, dynamic>> _selectedUsers = [];
  List<Map<String, dynamic>> _availableUsers = [];
  bool _isLoadingUsers = true;
  bool _isCreating = false;

  String? _avatarLocalPath;
  bool _isPublic = false;
  bool _isHandleAvailable = false;
  bool _isCheckingHandle = false;
  bool _handleEditedManually = false;
  bool _isForumTopics = false;
  bool _requireApproval = false;
  bool _restrictSaving = false;
  int? _autoDeleteSeconds;
  int _defaultMemberPermissions = ChatPermission.defaultMemberMask;

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _handleController.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    setState(() => _isLoadingUsers = true);
    try {
      final currentUserId = Supabase.instance.client.auth.currentUser?.id;
      final res = await Supabase.instance.client
          .from('profiles')
          .select('id, name, username, avatar_url, bio')
          .neq('id', currentUserId ?? '')
          .order('name', ascending: true)
          .limit(100);
      if (mounted) {
        setState(() {
          _availableUsers = List<Map<String, dynamic>>.from(res);
          _isLoadingUsers = false;
        });
      }
    } catch (e) {
      debugPrint('[CreateGroupScreen] Error loading users: $e');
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

  bool get _canCreate =>
      _nameController.text.trim().isNotEmpty &&
      (!_isPublic || (_isHandleAvailable && !_isCheckingHandle)) &&
      !_isCreating;

  Future<void> _handleCreate() async {
    if (!_canCreate) return;
    HapticFeedback.mediumImpact();
    setState(() => _isCreating = true);
    try {
      final config = ContainerCreationConfig(
        type: _isForumTopics ? ContainerType.forum : ContainerType.group,
        title: _nameController.text.trim(),
        description: _descController.text.trim(),
        avatarLocalPath: _avatarLocalPath,
        isPublic: _isPublic,
        handle: _isPublic
            ? ChatLinkConfig.normalizeHandle(_handleController.text)
            : null,
        defaultMemberPermissions: _defaultMemberPermissions,
        autoDeleteSeconds: _autoDeleteSeconds,
        requireAdminApproval: _requireApproval,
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
                      ? 'Sign in to create a group.'
                      : errLower.contains('handle is already taken')
                          ? 'That handle is already taken. Choose another.'
                          : "Couldn't create group. Try again.",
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
            if (_currentStep == 1) {
              setState(() => _currentStep = 0);
            } else {
              context.pop();
            }
          },
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _currentStep == 0 ? 'New Group' : 'Group Settings',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              _selectedUserIds.isEmpty
                  ? 'Add participants'
                  : '${_selectedUserIds.length} selected',
              style: TextStyle(color: colors.textMuted, fontSize: 12),
            ),
          ],
        ),
      ),
      body: _currentStep == 0
          ? ContactPickerStep(
              users: _availableUsers,
              selectedUserIds: _selectedUserIds,
              selectedUsers: _selectedUsers,
              isLoading: _isLoadingUsers,
              onToggleUser: _toggleUser,
            )
          : _buildMetadataStep(context),
      floatingActionButton: _currentStep == 0
          ? (_selectedUserIds.isEmpty
              ? null
              : FloatingActionButton(
                  elevation: 0,
                  backgroundColor: colors.questBlue,
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    setState(() => _currentStep = 1);
                  },
                  child: const Icon(LucideIcons.arrowRight, color: Colors.white),
                ))
          : FloatingActionButton(
              elevation: 0,
              backgroundColor: _canCreate ? colors.questBlue : colors.border,
              onPressed: _canCreate ? _handleCreate : null,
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
            ),
      ),
    );
  }

  Widget _buildMetadataStep(BuildContext context) {
    final colors = context.colors;
    return ListView(
      padding: const EdgeInsets.only(bottom: 100),
      children: [
        // Identity block (full-bleed)
        Container(
          color: colors.surface,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(
            children: [
              Row(
                children: [
                  ContainerAvatarPicker(
                    localImagePath: _avatarLocalPath,
                    onImagePicked: (p) => setState(() => _avatarLocalPath = p),
                  ),
                  const SizedBox(width: 14),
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
                        hintText: 'Group name',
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
                maxLines: 3,
                minLines: 1,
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
        const FlatSectionBand(),
        // Visibility section (full-bleed)
        FlatSection(
          showDividers: true,
          dividerIndent: 16,
          children: [
            SwitchListTile.adaptive(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              activeThumbColor: colors.questBlue,
              secondary: Icon(LucideIcons.globe, color: colors.questBlue, size: 20),
              title: Text(
                'Public Group',
                style: TextStyle(color: colors.textPrimary, fontSize: 15),
              ),
              subtitle: Text(
                'Claim a permanent ${ChatLinkConfig.containerDomainPrefix} link',
                style: TextStyle(color: colors.textMuted, fontSize: 12.5),
              ),
              value: _isPublic,
              onChanged: (v) {
                HapticFeedback.selectionClick();
                setState(() => _isPublic = v);
              },
            ),
            if (_isPublic)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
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
          ],
        ),
        const FlatSectionBand(),
        ContainerGovernanceSection(
          showForumTopicsToggle: true,
          isForumTopics: _isForumTopics,
          onForumTopicsChanged: (v) => setState(() => _isForumTopics = v),
          requireAdminApproval: _requireApproval,
          onRequireApprovalChanged: (v) => setState(() => _requireApproval = v),
          restrictSavingContent: _restrictSaving,
          onRestrictSavingChanged: (v) => setState(() => _restrictSaving = v),
          autoDeleteSeconds: _autoDeleteSeconds,
          onAutoDeleteChanged: (v) => setState(() => _autoDeleteSeconds = v),
          defaultMemberPermissions: _defaultMemberPermissions,
          onPermissionsChanged: (m) =>
              setState(() => _defaultMemberPermissions = m),
        ),
        const FlatSectionBand(),
        FlatSectionHeader('Participants: ${_selectedUsers.length}'),
        Container(
          color: colors.surface,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
          child: Wrap(
            spacing: 16,
            runSpacing: 14,
            children: _selectedUsers.map((u) {
              final name = u['name'] as String? ?? 'User';
              return SizedBox(
                width: 58,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppAvatar(
                      name: name,
                      avatarUrl: u['avatar_url'] as String?,
                      radius: 24,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      name.split(' ').first,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.textSecondary, fontSize: 11.5),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}
