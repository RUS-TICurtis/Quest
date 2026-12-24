part of '../share_experience_screen.dart';

extension _ShareExperienceBodyPart on _ShareExperienceScreenState {
  Widget _buildShareBody(BuildContext context) {
    return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Media Summary Thumbnail Card
            ShareMediaThumbnailCard(
              payload: _effectivePayload,
              onEdit: () {
                HapticFeedback.lightImpact();
                context.pop();
              },
            ),
            const SizedBox(height: 16),

            // 2. Active Quest Proof Banner
            GestureDetector(
              onTap: _showQuestPicker,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: _selectedQuest != null
                      ? AppColors.gold.withValues(alpha: 0.12)
                      : context.colors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _selectedQuest != null
                        ? AppColors.gold
                        : context.colors.border,
                    width: 1,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.gold.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        LucideIcons.award,
                        color: AppColors.gold,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _selectedQuest != null
                                ? 'Linked to: ${_selectedQuest!.title}'
                                : 'Link to Active Quest (Proof-of-Action)',
                            style: TextStyle(
                              color: context.colors.textPrimary,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _selectedQuest != null
                                ? 'Verified participant reward: +${_selectedQuest!.xp} XP'
                                : 'Earn XP towards your season level upon verification',
                            style: TextStyle(
                              color: _selectedQuest != null
                                  ? AppColors.gold
                                  : context.colors.textMuted,
                              fontSize: 11,
                              fontWeight: _selectedQuest != null
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      LucideIcons.chevronRight,
                      size: 14,
                      color: context.colors.textMuted,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // 3. Caption input
            TextField(
              textCapitalization: TextCapitalization.sentences,
              controller: _captionController,
              maxLines: 3,
              style: TextStyle(color: context.colors.textPrimary),
              decoration: InputDecoration(
                hintText: _isTextMode
                    ? 'Add further context or notes…'
                    : 'Describe your real-world experience…',
                hintStyle: TextStyle(color: context.colors.textMuted),
                filled: true,
                fillColor: context.colors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: context.colors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: context.colors.border),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // 4. Tag People & Tag Community
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: context.colors.questBlue.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(LucideIcons.userPlus, color: context.colors.questBlue),
              ),
              title: Text(
                'Tag People',
                style: TextStyle(
                  color: context.colors.textPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              subtitle: Text(
                _taggedUsers.isEmpty
                    ? 'Mention collaborators or explorers'
                    : _taggedUsers.map((u) => '@$u').join(', '),
                style: TextStyle(
                  color: _taggedUsers.isEmpty
                      ? context.colors.textMuted
                      : context.colors.questBlue,
                  fontSize: 12,
                ),
              ),
              trailing: Icon(
                LucideIcons.chevronRight,
                size: 14,
                color: context.colors.textMuted,
              ),
              onTap: _showTagPeoplePicker,
            ),
            Divider(color: context.colors.border.withValues(alpha: 0.4), height: 1),

            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: (_selectedCommunity?.accentColor ?? context.colors.emerald)
                      .withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  _selectedCommunity?.icon ?? LucideIcons.users,
                  color: _selectedCommunity?.accentColor ?? context.colors.emerald,
                ),
              ),
              title: Text(
                'Target Community',
                style: TextStyle(
                  color: context.colors.textPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              subtitle: Text(
                _selectedCommunity != null
                    ? '${_selectedCommunity!.name} • ${_selectedCommunity!.memberCount} members'
                    : 'Tap to select guild / community channel',
                style: TextStyle(
                  color: _selectedCommunity != null
                      ? context.colors.questBlue
                      : context.colors.textMuted,
                  fontSize: 12,
                ),
              ),
              trailing: Icon(
                LucideIcons.chevronRight,
                size: 14,
                color: context.colors.textMuted,
              ),
              onTap: _showCommunityPicker,
            ),

            const SizedBox(height: 24),

            // 5. Publish Destinations Segmented Selector
            Text(
              'Publish Destinations',
              style: TextStyle(
                color: context.colors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),

            PublishDestinationsSelector(
              shareToStory: _shareToStory,
              shareToFeed: _shareToFeed,
              shareToCommunities: _shareToCommunities,
              communityName: _selectedCommunity?.name,
              onToggleStory: () => _updateState(() => _shareToStory = !_shareToStory),
              onToggleFeed: () => _updateState(() => _shareToFeed = !_shareToFeed),
              onToggleCommunities: () {
                _updateState(() => _shareToCommunities = !_shareToCommunities);
                if (_shareToCommunities && _selectedCommunity == null) {
                  _showCommunityPicker();
                }
              },
            ),

            const SizedBox(height: 36),

            // 6. Share Action Button with Inline Progress
            if (_isUploading)
              Column(
                children: [
                  LinearProgressIndicator(
                    backgroundColor: context.colors.surface,
                    valueColor: AlwaysStoppedAnimation<Color>(context.colors.questBlue),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _uploadStatus,
                    style: TextStyle(
                      color: context.colors.textMuted,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.colors.questBlue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: _isUploading
                    ? null
                    : () => _publishExperience(context),
                child: Text(
                  _selectedQuest != null
                      ? 'Publish & Verify Quest (+${_selectedQuest!.xp} XP)'
                      : 'Share Experience Now',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
    );
  }
}
