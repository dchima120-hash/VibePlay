import 'package:flutter_test/flutter_test.dart';
import 'package:vibe_play/video_library.dart';

void main() {
  group('videoFolderForPath', () {
    test('classifies common device folders', () {
      expect(
        videoFolderForPath('Movies/WhatsApp/WhatsApp Video/'),
        'WhatsApp',
      );
      expect(videoFolderForPath('Pictures/Instagram/'), 'Instagram');
      expect(videoFolderForPath('Movies/Facebook/'), 'Facebook');
      expect(videoFolderForPath('Download/'), 'Downloads');
      expect(videoFolderForPath('DCIM/Camera/'), 'Camera');
      expect(videoFolderForPath('Movies/Personal/'), 'Other');
    });

    test('handles Windows separators and missing metadata', () {
      expect(videoFolderForPath(r'DCIM\Camera\'), 'Camera');
      final video = VideoFile.fromMap({
        'id': 42,
        'uri': 'content://media/external/video/media/42',
        'displayName': 'clip.mp4',
      });
      expect(video.title, 'clip');
      expect(video.folder, 'Other');
      expect(video.durationMilliseconds, 0);
    });
  });
}
