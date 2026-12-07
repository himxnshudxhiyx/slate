// Lists in plain text, the way Apple Notes does them — a port of the Mac
// app's ListContinuation.swift. Return continues a list (1. → 2., i. → ii.,
// - → -); Return on an empty item ends it, except on a first item, which is
// how a list starts. Lengths are UTF-16, as JS strings count them.
const Lists = (() => {
  const numerals = [[10, 'x'], [9, 'ix'], [5, 'v'], [4, 'iv'], [1, 'i']];

  function toRoman(n) {
    let out = '';
    for (const [value, symbol] of numerals) while (n >= value) { out += symbol; n -= value; }
    return out;
  }

  /** Only well-formed numerals: "iiii" isn't four, so it isn't a list. */
  function fromRoman(s) {
    if (!/^[ivx]+$/.test(s)) return null;
    let total = 0, rest = s;
    for (const [value, symbol] of numerals) {
      while (rest.startsWith(symbol)) { total += value; rest = rest.slice(symbol.length); }
    }
    return rest === '' && toRoman(total) === s ? total : null;
  }

  function markerFor(style, n) {
    switch (style) {
      case 'numbered': return `${n}.`;
      case 'roman': return `${toRoman(n)}.`;
      case 'bulleted': return '•';
      default: return '-';
    }
  }

  /** The list marker at the start of a line, or null. */
  function marker(line) {
    const indent = line.match(/^[ \t]*/)[0];
    let rest = line.slice(indent.length);
    let style, next, first = false;
    const c = rest[0];
    if (c && '-*•'.includes(c)) {
      style = c === '-' ? 'dashed' : 'bulleted';
      next = c;
      rest = rest.slice(1);
      if (rest[0] !== ' ') return null;          // a bare "-" is just a dash
    } else {
      const token = rest.match(/^[0-9ivxIVX]*/)[0];
      const sep = rest[token.length];
      if (!token || token.length > 6 || (sep !== '.' && sep !== ')')) return null;
      const lower = token.toLowerCase();
      if (/^\d+$/.test(token)) {
        const n = Number(token);
        style = 'numbered'; next = `${n + 1}${sep}`; first = n === 1;
      } else if ((token === lower || token === token.toUpperCase()) && fromRoman(lower)) {
        const n = fromRoman(lower), roman = toRoman(n + 1);
        style = 'roman'; next = (token === lower ? roman : roman.toUpperCase()) + sep; first = n === 1;
      } else {
        return null;
      }
      rest = rest.slice(token.length + 1);
      if (rest && rest[0] !== ' ') return null;   // "1.5 GB" is prose
    }
    const content = rest[0] === ' ' ? rest.slice(1) : rest;
    return { indent, style, next, first, length: line.length - content.length, content };
  }

  /** What Return does at the end of `line`: { end } or { prefix }, plus markerLength. */
  function onReturn(line) {
    const m = marker(line);
    if (!m) return null;
    if (!m.content.trim() && !m.first) return { end: true, markerLength: m.length };
    return { prefix: `${m.indent}${m.next} `, markerLength: m.length };
  }

  /** Per line, how much of its start to replace and with what, to make `lines`
   *  a `style` list — or take the markers off if they already all are one. */
  function apply(style, lines) {
    const blank = l => !l.trim();
    const items = lines.filter(l => !blank(l));
    if (!items.length && lines.length === 1) {
      const indent = lines[0].match(/^[ \t]*/)[0];
      return [{ replace: lines[0].length, with: `${indent}${markerFor(style, 1)} ` }];
    }
    const removing = items.length > 0 && items.every(l => marker(l)?.style === style);
    let n = 0;
    return lines.map(line => {
      if (blank(line)) return { replace: 0, with: '' };
      const m = marker(line);
      const indent = m ? m.indent : line.match(/^[ \t]*/)[0];
      const replace = m ? m.length : indent.length;
      if (removing) return { replace, with: indent };
      n += 1;
      return { replace, with: `${indent}${markerFor(style, n)} ` };
    });
  }

  return { marker, onReturn, apply, toRoman, fromRoman };
})();

if (typeof module === 'object') module.exports = Lists;
