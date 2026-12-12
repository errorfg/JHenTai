/// Command line arguments of this run, set in main() before runApp. Only
/// desktop platforms pass any.
List<String> launchArguments = <String>[];

/// The link after `-g` / `--gallery` in [arguments] (`-g <link>`,
/// `--gallery <link>` or `--gallery=<link>`), or null when there is none.
///
/// Everything else is ignored rather than rejected: in debug mode Flutter
/// adds engine flags of its own to the list.
String? galleryLinkInLaunchArguments(List<String> arguments) {
  for (int i = 0; i < arguments.length; i++) {
    final String argument = arguments[i];
    String? link;
    if (argument == '-g' || argument == '--gallery') {
      link = i + 1 < arguments.length ? arguments[i + 1] : null;
    } else if (argument.startsWith('--gallery=')) {
      link = argument.substring('--gallery='.length);
    } else {
      continue;
    }
    link = link?.trim();
    return link == null || link.isEmpty ? null : link;
  }
  return null;
}
