final _version =
    RegExp(r'^(\d{1,6})\.(\d{1,6})\.(\d{1,6})(-[\w.-]+)?(?:\+[\w.-]+)?$');

bool updateRequired(String installed, String minimum) {
  final current = _version.firstMatch(installed);
  final required = _version.firstMatch(minimum);
  if (current == null || required == null) {
    throw const FormatException('Invalid app version');
  }
  for (var part = 1; part <= 3; part++) {
    final local = int.parse(current[part]!);
    final remote = int.parse(required[part]!);
    if (local != remote) return local < remote;
  }
  return current[4] != null && required[4] == null;
}
