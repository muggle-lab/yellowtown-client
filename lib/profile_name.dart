import 'package:flutter/material.dart';

String? profileName(Map<String, dynamic>? metadata) {
  for (final key in ['nickname', 'preferred_username', 'full_name', 'name']) {
    final value = metadata?[key];
    if (value is String && value.trim().isNotEmpty) return value.trim();
  }
  return null;
}

String reviewAuthorName(String? name) {
  if (name == null || name.trim().isEmpty || name == '익명 보호자') {
    return '익명 보호자';
  }
  final characters = name.trim().characters;
  final first = characters.first;
  if (first.runes.length > 24) return '*';
  final remaining = characters.skip(1).take(24 - first.runes.length).length;
  return first + ('*' * remaining);
}
