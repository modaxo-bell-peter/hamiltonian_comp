import '../lib/loader.dart';
import 'support.dart';

void loaderTests() {
  test('loads the supplied data', () {
    final map = loadMap('states.json');
    checkEquals(map.length, 49);
    checkEquals(map.names[map.indexOf('wdc')], 'District of Columbia');
    checkEquals(
      {for (final i in map.borders[map.indexOf('wdc')]) map.codes[i]},
      {'md', 'va'},
    );
  });

  test('rejects invalid files', () {
    const bad = {
      'nonsense': 'not valid JSON',
      '[]': '"states"',
      '{"states": []}': '"states"',
      '{"states": {"a": 1}}': 'needs a "name"',
      '{"states": {"a": {"name": "A"}}}': 'needs a "name"',
      '{"states": {"a": {"name": "A", "borders": ["z"]}}}': 'unknown region',
      '{"states": {"a": {"name": "A", "borders": ["a"]}}}': 'borders itself',
      '{"states": {"a": {"name": "A", "borders": ["b", "b"]},'
              '"b": {"name": "B", "borders": ["a"]}}}':
          'twice',
      '{"states": {"a": {"name": "A", "borders": ["b"]},'
              '"b": {"name": "B", "borders": []}}}':
          'not the reverse',
    };
    for (final MapEntry(key: text, value: error) in bad.entries) {
      checkThrows<MapException>(() => parseMap(text), error);
    }
    checkThrows<MapException>(() => loadMap('missing.json'), 'cannot read');
  });

  test('restricts to the regions of interest', () {
    final map = parseMap(
      mapJson(['a-b', 'b-c', 'c-a']),
    ).restrictedTo(['c', 'a']);
    checkEquals(map.codes, ['c', 'a']);
    checkEquals(map.borders, [
      [1],
      [0],
    ]);
    checkThrows<MapException>(() => map.restrictedTo(['b']), 'unknown region');
    checkThrows<MapException>(() => map.restrictedTo(['a', 'a']), 'twice');
  });
}
