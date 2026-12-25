import 'package:quest/core/storage/quest_storage_directories.dart';
import 'package:url_launcher/url_launcher.dart';

/// Detects legacy bare Klipy/Tenor/Giphy URLs stored as plain text messages.
bool detectLegacyMediaUrl(String text, {required bool isSticker}) {
  final trimmed = text.trim();
  if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
    return false;
  }
  if (trimmed.contains(' ')) return false;
  final lower = trimmed.toLowerCase();
  final isKlipyOrTenor = lower.contains('klipy.com') ||
      lower.contains('tenor.com') ||
      lower.contains('giphy.com');
  if (isSticker) return isKlipyOrTenor && lower.endsWith('.webp');
  return lower.endsWith('.gif') || (isKlipyOrTenor && !lower.endsWith('.webp'));
}

/// Opens a chat file attachment in-app for images/videos or via the OS
/// native app chooser (`LaunchMode.externalApplication`) for documents.
void openChatFileAttachment({
  required String fileName,
  required String fileUrl,
  required void Function(String url, QuestMediaCategory category) onOpenImage,
  required void Function() onOpenVideo,
}) {
  if (fileUrl.isEmpty) return;
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.jpg') ||
      lower.endsWith('.jpeg') ||
      lower.endsWith('.png') ||
      lower.endsWith('.webp') ||
      lower.endsWith('.gif') ||
      lower.endsWith('.heic')) {
    onOpenImage(fileUrl, QuestMediaCategory.documents);
    return;
  }
  if (lower.endsWith('.mp4') ||
      lower.endsWith('.mov') ||
      lower.endsWith('.webm') ||
      lower.endsWith('.mkv')) {
    onOpenVideo();
    return;
  }
  final uri = Uri.tryParse(fileUrl);
  if (uri != null) {
    launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
