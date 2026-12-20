import 'package:arclauncher/providers/video_folder_rotation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const channel = MethodChannel('me.efesser.flauncher/method');
  const home = (folder: 'home', category: 'Nature', seconds: 10, shuffle: true);
  const saver = (folder: 'saver', category: 'Space', seconds: 10, shuffle: true);

  testWidgets('Home and screensaver shuffle on staggered ten-second timers', (tester) async {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'listFolderVideos') throw MissingPluginException(call.method);
      final folder = call.arguments as String;
      return [
        for (final category in ['Nature', 'Space'])
          for (final name in ['a', 'b', 'c'])
            {'category': category, 'name': name, 'uri': '$folder/$category/$name'},
      ];
    });
    final homeRotation = VideoFolderRotation();
    final saverRotation = VideoFolderRotation();
    addTearDown(() {
      homeRotation.dispose();
      saverRotation.dispose();
      messenger.setMockMethodCallHandler(channel, null);
    });

    homeRotation.configure(home);
    await tester.pump();
    final firstHome = homeRotation.current!;
    expect(firstHome, startsWith('home/Nature/'));

    await tester.pump(const Duration(seconds: 4));
    saverRotation.configure(saver);
    await tester.pump();
    final firstSaver = saverRotation.current!;
    expect(firstSaver, startsWith('saver/Space/'));

    await tester.pump(const Duration(seconds: 5));
    expect(homeRotation.current, firstHome);
    expect(saverRotation.current, firstSaver);

    await tester.pump(const Duration(seconds: 1));
    final secondHome = homeRotation.current!;
    expect(secondHome, isNot(firstHome));
    expect(saverRotation.current, firstSaver);

    await tester.pump(const Duration(seconds: 4));
    final secondSaver = saverRotation.current!;
    expect(secondSaver, isNot(firstSaver));
    expect(homeRotation.current, secondHome);

    await tester.pump(const Duration(seconds: 6));
    final thirdHome = homeRotation.current!;
    expect({firstHome, secondHome, thirdHome}, hasLength(3));
    expect(saverRotation.current, secondSaver);

    saverRotation.configure((folder: 'saver', category: 'Space', seconds: 0, shuffle: true));
    await tester.pump(const Duration(seconds: 10));
    expect(homeRotation.current, isNot(thirdHome));
    expect(saverRotation.current, secondSaver);

    homeRotation.configure(null);
    saverRotation.configure(null);
  });
}
