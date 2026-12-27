/// Reading and validating the map file. Nothing here knows about routes.
library;

import 'dart:convert';
import 'dart:io';

/// The map could not be read, is malformed, or a requested region is unknown.
class MapError implements Exception {
  MapError(this.message);
  final String message;

  @override
  String toString() => message;
}

/// An undirected graph of regions. Index `i` refers to `codes[i]`.
class RegionMap {
  RegionMap(this.codes, this.neighbours);

  final List<String> codes;
  final List<Set<int>> neighbours;

  int indexOf(String code) {
    final index = codes.indexOf(code);
    if (index < 0) throw MapError('unknown region "$code"');
    return index;
  }

  /// The map containing only [wanted], keeping the borders between them.
  RegionMap restrictedTo(Iterable<String> wanted) {
    final kept = {for (final code in wanted) indexOf(code)}.toList()..sort();
    final renumbered = {for (var i = 0; i < kept.length; i++) kept[i]: i};
    return RegionMap(
      [for (final old in kept) codes[old]],
      [
        for (final old in kept)
          {for (final other in neighbours[old]) ?renumbered[other]},
      ],
    );
  }
}

/// Reads the map stored in the file at [path].
RegionMap loadMap(String path) {
  final String text;
  try {
    text = File(path).readAsStringSync();
  } on FileSystemException catch (e) {
    throw MapError('cannot read "$path": ${e.osError?.message ?? e.message}');
  }
  return parseMap(text);
}

/// Parses and validates the contents of a map file.
RegionMap parseMap(String text) {
  final Object? root;
  try {
    root = jsonDecode(text);
  } on FormatException catch (e) {
    throw MapError('invalid JSON: ${e.message}');
  }
  if (root case {'states': final Map<String, dynamic> states}) {
    final codes = states.keys.toList();
    final index = {for (var i = 0; i < codes.length; i++) codes[i]: i};
    final neighbours = List.generate(codes.length, (_) => <int>{});

    for (var i = 0; i < codes.length; i++) {
      final code = codes[i];
      if (states[code]
          case {'name': String(), 'borders': final List<dynamic> borders}) {
        for (final border in borders) {
          final other = index[border];
          if (other == null) {
            throw MapError('"$code" borders unknown region "$border"');
          }
          if (other == i) throw MapError('"$code" borders itself');
          if (!neighbours[i].add(other)) {
            throw MapError('"$code" lists "$border" twice');
          }
        }
      } else {
        throw MapError('"$code" needs a string "name" and a list "borders"');
      }
    }

    for (var i = 0; i < codes.length; i++) {
      for (final j in neighbours[i]) {
        if (!neighbours[j].contains(i)) {
          throw MapError(
              '"${codes[i]}" borders "${codes[j]}" but not the reverse');
        }
      }
    }
    return RegionMap(codes, neighbours);
  }
  throw MapError('expected an object with a "states" object');
}
