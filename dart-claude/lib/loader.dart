/// Reads and validates the map file, and narrows it to the regions of interest.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// The map could not be read, or does not describe a valid map.
class MapException implements Exception {
  MapException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// An undirected graph of regions. Regions are numbered from 0.
///
/// Holds only lists and strings, so it can be sent to another isolate.
class RegionMap {
  RegionMap._(this.codes, this.names, this.borders);

  final List<String> codes;
  final List<String> names;

  /// `borders[i]` lists the neighbours of region `i`.
  final List<Int32List> borders;

  int get length => codes.length;

  int indexOf(String code) {
    final index = codes.indexOf(code);
    if (index < 0) throw MapException('unknown region "$code"');
    return index;
  }

  /// The map containing only [wanted] and the borders between them.
  RegionMap restrictedTo(List<String> wanted) {
    final newIndex = <int, int>{};
    for (final code in wanted) {
      final old = indexOf(code);
      if (newIndex.containsKey(old)) {
        throw MapException('region "$code" is listed twice');
      }
      newIndex[old] = newIndex.length;
    }
    return RegionMap._(
      [for (final old in newIndex.keys) codes[old]],
      [for (final old in newIndex.keys) names[old]],
      [
        for (final old in newIndex.keys)
          Int32List.fromList([
            for (final next in borders[old]) ?newIndex[next],
          ]),
      ],
    );
  }
}

RegionMap loadMap(String path) {
  final String text;
  try {
    text = File(path).readAsStringSync();
  } on FileSystemException catch (e) {
    throw MapException('cannot read $path: ${e.osError?.message ?? e.message}');
  }
  return parseMap(text);
}

RegionMap parseMap(String text) {
  final Object? document;
  try {
    document = jsonDecode(text);
  } on FormatException catch (e) {
    throw MapException('not valid JSON: ${e.message}');
  }
  if (document is! Map || document['states'] is! Map) {
    throw MapException('expected an object with a "states" object');
  }
  final states = (document['states'] as Map).cast<String, Object?>();

  final index = <String, int>{};
  for (final code in states.keys) {
    if (code.isEmpty) throw MapException('empty region code');
    index[code] = index.length;
  }

  final names = <String>[];
  final neighbours = <Set<int>>[];
  for (final MapEntry(key: code, value: region) in states.entries) {
    if (region case {'name': final String name, 'borders': final List others}) {
      names.add(name);
      final found = <int>{};
      for (final other in others) {
        final next = index[other];
        if (next == null) {
          throw MapException('"$code" borders unknown region "$other"');
        }
        if (other == code) throw MapException('"$code" borders itself');
        if (!found.add(next)) {
          throw MapException('"$code" lists "$other" twice');
        }
      }
      neighbours.add(found);
    } else {
      throw MapException('"$code" needs a "name" string and a "borders" list');
    }
  }

  final codes = states.keys.toList();
  for (var i = 0; i < codes.length; i++) {
    for (final j in neighbours[i]) {
      if (!neighbours[j].contains(i)) {
        throw MapException(
          '"${codes[i]}" borders "${codes[j]}" but not the reverse',
        );
      }
    }
  }
  return RegionMap._(codes, names, [
    for (final set in neighbours) Int32List.fromList(set.toList()),
  ]);
}
