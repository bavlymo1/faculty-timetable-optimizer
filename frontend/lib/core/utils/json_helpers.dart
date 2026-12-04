import 'package:flutter/foundation.dart';

typedef JsonMap = Map<String, dynamic>;

abstract final class JsonParse {
  static JsonMap requireMap(Object? value, [String path = 'root']) {
    if (value is! Map) {
      throw FormatException('Expected object at "$path".');
    }
    final result = <String, dynamic>{};
    for (final entry in value.entries) {
      final key = entry.key;
      if (key is! String) {
        throw FormatException('Expected string key at "$path".');
      }
      result[key] = entry.value;
    }
    return result;
  }

  static List<dynamic> requireList(Object? value, String path) {
    if (value is! List) {
      throw FormatException('Expected array at "$path".');
    }
    return value;
  }

  static Object? requireField(JsonMap map, String key, String path) {
    if (!map.containsKey(key)) {
      throw FormatException('Missing required field "$path.$key".');
    }
    return map[key];
  }

  static String requireString(Object? value, String path) {
    if (value is! String) {
      throw FormatException('Expected string at "$path".');
    }
    return value;
  }

  static List<String> requireStringList(Object? value, String path) {
    final list = requireList(value, path);
    return <String>[
      for (var i = 0; i < list.length; i++) requireString(list[i], '$path[$i]'),
    ];
  }

  static int requireInt(Object? value, String path) {
    if (value is! int) {
      throw FormatException('Expected integer at "$path".');
    }
    return value;
  }

  static double requireDouble(Object? value, String path) {
    if (value is! num) {
      throw FormatException('Expected number at "$path".');
    }
    return value.toDouble();
  }

  static bool requireBool(Object? value, String path) {
    if (value is! bool) {
      throw FormatException('Expected boolean at "$path".');
    }
    return value;
  }

  static DateTime requireDateTime(Object? value, String path) {
    final raw = requireString(value, path);
    try {
      return DateTime.parse(raw);
    } on FormatException {
      throw FormatException('Expected ISO-8601 date-time at "$path".');
    }
  }

  static DateTime? nullableDateTime(Object? value, String path) {
    if (value == null) return null;
    return requireDateTime(value, path);
  }

  static T? nullableObject<T>(
    Object? value,
    String path,
    T Function(JsonMap map, String path) fromJson,
  ) {
    if (value == null) return null;
    return fromJson(requireMap(value, path), path);
  }

  static List<T> requireObjectList<T>(
    Object? value,
    String path,
    T Function(JsonMap map, String path) fromJson,
  ) {
    final list = requireList(value, path);
    return <T>[
      for (var i = 0; i < list.length; i++)
        fromJson(requireMap(list[i], '$path[$i]'), '$path[$i]'),
    ];
  }

  static bool nestedIntMapEquals(
    Map<String, Map<String, int>> a,
    Map<String, Map<String, int>> b,
  ) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      final otherRow = b[entry.key];
      if (otherRow == null || !mapEquals(entry.value, otherRow)) {
        return false;
      }
    }
    return true;
  }
}
