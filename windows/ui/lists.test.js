// node windows/ui/lists.test.js — same cases as the Mac app's list tests.
const assert = require('assert');
const L = require('./lists.js');

assert.deepStrictEqual(L.onReturn('1. milk'), { prefix: '2. ', markerLength: 3 });
assert.deepStrictEqual(L.onReturn('iv) x'), { prefix: 'v) ', markerLength: 4 });
assert.deepStrictEqual(L.onReturn('IX. x'), { prefix: 'X. ', markerLength: 4 });
assert.deepStrictEqual(L.onReturn('  - a'), { prefix: '  - ', markerLength: 4 });
assert.deepStrictEqual(L.onReturn('1. '), { prefix: '2. ', markerLength: 3 });   // a first item starts a list
assert.deepStrictEqual(L.onReturn('3. '), { end: true, markerLength: 3 });
assert.strictEqual(L.onReturn('1.5 GB'), null);
assert.strictEqual(L.onReturn('-dash'), null);
assert.strictEqual(L.onReturn('iiii. no'), null);
assert.strictEqual(L.onReturn('hello'), null);

assert.deepStrictEqual(L.apply('numbered', ['a', '', 'b']),
  [{ replace: 0, with: '1. ' }, { replace: 0, with: '' }, { replace: 0, with: '2. ' }]);
assert.deepStrictEqual(L.apply('numbered', ['1. a', '2. b']),
  [{ replace: 3, with: '' }, { replace: 3, with: '' }]);                          // toggles off
assert.deepStrictEqual(L.apply('roman', ['- a']), [{ replace: 2, with: 'i. ' }]);
assert.deepStrictEqual(L.apply('bulleted', ['']), [{ replace: 0, with: '• ' }]);
assert.strictEqual(L.toRoman(39), 'xxxix');
assert.strictEqual(L.fromRoman('xiv'), 14);

console.log('lists: all passed');
