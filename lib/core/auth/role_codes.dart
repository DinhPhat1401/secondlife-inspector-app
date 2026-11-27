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
