import '../lib/loader.dart';
import 'support.dart';

/// Passes if [body] throws a [MapError] mentioning [fragment].
void rejects(void Function() body, String fragment) {
  try {
    body();
  } on MapError catch (e) {
    check(e.message.contains(fragment), 'wrong message: ${e.message}');
    return;
  }
  check(false, 'no MapError');
}

void loaderTests() {
  test('supplied data has 49 regions', () {
    final map = loadMap('states.json');
    equals(map.codes.length, 49);
    equals(map.neighbours[map.indexOf('wdc')].map((i) => map.codes[i]).toSet(),
        {'md', 'va'});
  });

  const bad = {
    'not json': 'invalid JSON',
    '[]': '"states" object',
    '{"states": []}': '"states" object',
    '{"states": {"a": {"borders": []}}}': 'string "name"',
    '{"states": {"a": {"name": "A", "borders": "b"}}}': 'list "borders"',
    '{"states": {"a": {"name": "A", "borders": ["z"]}}}': 'unknown region',
    '{"states": {"a": {"name": "A", "borders": [1]}}}': 'unknown region',
    '{"states": {"a": {"name": "A", "borders": ["a"]}}}': 'borders itself',
    '{"states": {"a": {"name": "A", "borders": ["b", "b"]},'
        '"b": {"name": "B", "borders": ["a"]}}}': 'twice',
    '{"states": {"a": {"name": "A", "borders": ["b"]},'
        '"b": {"name": "B", "borders": []}}}': 'not the reverse',
  };
  bad.forEach((text, fragment) {
    test('rejects $text', () => rejects(() => parseMap(text), fragment));
  });

  test('missing file', () => rejects(() => loadMap('nope.json'), 'cannot read'));

  test('restriction keeps only borders between chosen regions', () {
    final map = loadMap('states.json').restrictedTo(['va', 'wdc', 'md', 'va']);
    equals(map.codes.toList()..sort(), ['md', 'va', 'wdc']);
    equals(map.neighbours.map((s) => s.length).toList(), [2, 2, 2]);
  });

  test('restriction rejects unknown regions',
      () => rejects(() => loadMap('states.json').restrictedTo(['xx']), 'xx'));
}
