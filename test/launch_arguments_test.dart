import 'package:flutter_test/flutter_test.dart';
import 'package:jhentai/src/utils/launch_arguments.dart';

void main() {
  const String link = 'https://e-hentai.org/g/1234567/abcdef1234/';

  test('the gallery link is read in each of its three forms', () {
    expect(galleryLinkInLaunchArguments(<String>['-g', link]), link);
    expect(galleryLinkInLaunchArguments(<String>['--gallery', link]), link);
    expect(galleryLinkInLaunchArguments(<String>['--gallery=$link']), link);
  });

  test('flags the engine adds in debug mode do not get in the way', () {
    expect(galleryLinkInLaunchArguments(<String>['--enable-dart-profiling', '-g', ' $link ', '--observatory-port=0']), link);
  });

  test('without a link the app starts as usual', () {
    expect(galleryLinkInLaunchArguments(<String>[]), isNull);
    expect(galleryLinkInLaunchArguments(<String>['--enable-dart-profiling']), isNull);
    expect(galleryLinkInLaunchArguments(<String>['-g']), isNull);
    expect(galleryLinkInLaunchArguments(<String>['--gallery=']), isNull);
  });
}
