import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:quest/features/interaction/create/data/models/media_overlay_item.dart';

/// The type of media being created and shared.
enum CreateMediaType { image, video, text }

/// Strongly-typed submission payload passed from the capture phase
/// ([CreateScreen]) to the review and publishing phase ([ShareExperienceScreen]).
class CreateSubmissionPayload {
  /// The underlying media type (photo, video clip, or styled text status).
  final CreateMediaType mediaType;

  /// Absolute file path to the captured or picked media (null for text mode).
  final String? mediaPath;

  /// Optional burned-in PNG path (mobile/desktop) when a photo has overlays.
  /// Preserves [mediaPath] so tapping Back restores editable overlays cleanly.
  final String? burnedMediaPath;

  /// Optional burned-in PNG bytes (used directly on Web or as upload fallback).
  final Uint8List? burnedMediaBytes;

  /// Text content entered during text creation mode.
  final String? textContent;

  /// Aesthetic background color or gradient token for text status cards.
  final Color? textBackgroundColor;

  /// Optional active Quest ID to associate with this post for XP reward verification.
  final String? linkedQuestId;

  /// Human-readable title of the linked Quest.
  final String? linkedQuestTitle;

  /// Capture aspect ratio (e.g., 0.8 for 4:5, 0.5625 for 9:16, 1.0 for 1:1, null for full)
  final double? aspectRatio;

  /// Human-readable aspect ratio label (e.g. '4:5', '9:16', '1:1', 'Full')
  final String? aspectRatioLabel;

  /// Optional text overlay or caption placed directly on the media in edit mode.
  final String? overlayCaption;

  /// Optional WhatsApp-style bottom caption typed separately from on-media overlays.
  final String? bottomCaption;

  /// Aesthetic color for the text overlay.
  final Color? overlayColor;

  /// Emojis or visual stickers placed on the media canvas.
  final List<String> stickers;

  /// Draggable, pinch-resizable, and rotatable caption/sticker overlays.
  final List<MediaOverlayItem> overlayItems;

  /// Whether video audio has been muted by the creator.
  final bool isMuted;

  /// Optional video trim start offset in milliseconds.
  final int? trimStartMs;

  /// Optional video trim end offset in milliseconds.
  final int? trimEndMs;

  /// Whether HD video quality was toggled on during preview/edit.
  final bool isHd;

  /// Optional estimated or pre-compressed video output size in bytes.
  final int? compressedSizeBytes;

  const CreateSubmissionPayload({
    required this.mediaType,
    this.mediaPath,
    this.burnedMediaPath,
    this.burnedMediaBytes,
    this.textContent,
    this.textBackgroundColor,
    this.linkedQuestId,
    this.linkedQuestTitle,
    this.aspectRatio,
    this.aspectRatioLabel,
    this.overlayCaption,
    this.bottomCaption,
    this.overlayColor,
    this.stickers = const [],
    this.overlayItems = const [],
    this.isMuted = false,
    this.trimStartMs,
    this.trimEndMs,
    this.isHd = false,
    this.compressedSizeBytes,
  });

  bool get isText => mediaType == CreateMediaType.text;
  bool get isVideo => mediaType == CreateMediaType.video;
  bool get isImage => mediaType == CreateMediaType.image;

  /// Trimmed duration when both [trimStartMs] and [trimEndMs] are set.
  Duration? get trimmedDuration {
    if (trimStartMs == null || trimEndMs == null) return null;
    final diff = trimEndMs! - trimStartMs!;
    return diff > 0 ? Duration(milliseconds: diff) : null;
  }

  /// Path to upload (prefers burned-in PNG for photos with overlays).
  String? get effectiveUploadPath => burnedMediaPath ?? mediaPath;

  CreateSubmissionPayload copyWith({
    CreateMediaType? mediaType,
    String? mediaPath,
    String? burnedMediaPath,
    Uint8List? burnedMediaBytes,
    bool clearBurnedMedia = false,
    String? textContent,
    Color? textBackgroundColor,
    String? linkedQuestId,
    String? linkedQuestTitle,
    double? aspectRatio,
    String? aspectRatioLabel,
    String? overlayCaption,
    String? bottomCaption,
    Color? overlayColor,
    List<String>? stickers,
    List<MediaOverlayItem>? overlayItems,
    bool? isMuted,
    int? trimStartMs,
    int? trimEndMs,
    bool clearTrim = false,
    bool? isHd,
    int? compressedSizeBytes,
  }) {
    return CreateSubmissionPayload(
      mediaType: mediaType ?? this.mediaType,
      mediaPath: mediaPath ?? this.mediaPath,
      burnedMediaPath:
          clearBurnedMedia ? null : (burnedMediaPath ?? this.burnedMediaPath),
      burnedMediaBytes:
          clearBurnedMedia ? null : (burnedMediaBytes ?? this.burnedMediaBytes),
      textContent: textContent ?? this.textContent,
      textBackgroundColor: textBackgroundColor ?? this.textBackgroundColor,
      linkedQuestId: linkedQuestId ?? this.linkedQuestId,
      linkedQuestTitle: linkedQuestTitle ?? this.linkedQuestTitle,
      aspectRatio: aspectRatio ?? this.aspectRatio,
      aspectRatioLabel: aspectRatioLabel ?? this.aspectRatioLabel,
      overlayCaption: overlayCaption ?? this.overlayCaption,
      bottomCaption: bottomCaption ?? this.bottomCaption,
      overlayColor: overlayColor ?? this.overlayColor,
      stickers: stickers ?? this.stickers,
      overlayItems: overlayItems ?? this.overlayItems,
      isMuted: isMuted ?? this.isMuted,
      trimStartMs: clearTrim ? null : (trimStartMs ?? this.trimStartMs),
      trimEndMs: clearTrim ? null : (trimEndMs ?? this.trimEndMs),
      isHd: isHd ?? this.isHd,
      compressedSizeBytes: compressedSizeBytes ?? this.compressedSizeBytes,
    );
  }
}
