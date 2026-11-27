List<String> normalizeRoleCodes(dynamic rawRoles) {
  if (rawRoles is! Iterable) return const [];
  return rawRoles
      .map((role) => role.toString().trim().toUpperCase())
      .where((role) => role.isNotEmpty)
      .map((role) => role.replaceFirst(RegExp(r'^ROLE_'), ''))
      .map((role) => role == 'HUB_INSPECTOR' ? 'INSPECTOR' : role)
      .toSet()
      .toList(growable: false);
}

bool hasInspectorRole(dynamic rawRoles) =>
    normalizeRoleCodes(rawRoles).contains('INSPECTOR');

bool canAccessInspectorApp(dynamic rawRoles) {
  final codes = normalizeRoleCodes(rawRoles);
  return codes.contains('INSPECTOR') || codes.contains('INSPECTION_CENTER');
}
