'use strict';
// Slate for Windows. Notes are kept in memory and written to disk (by the
// Rust side) shortly after each change. Outside Tauri — opened in a plain
// browser for a quick look — it falls back to localStorage.

const tauri = window.__TAURI__;
const invoke = tauri?.core.invoke;
const appWindow = tauri?.window.getCurrentWindow();

const BUILT_IN = [['all', 'All notes'], ['meetings', 'Meetings'], ['personal', 'Personal']];
const COLORS = [['terracotta', 'Terracotta'], ['sage', 'Sage'], ['red', 'Red'], ['blue', 'Blue'], ['purple', 'Purple']];
const HIGHLIGHTS = [['yellow', 'Yellow'], ['peach', 'Peach'], ['mint', 'Mint'], ['sky', 'Sky'], ['pink', 'Pink']];
const LIST_KINDS = [['numbered', '1. Numbered'], ['roman', 'i. Roman'], ['bulleted', '• Bulleted'], ['dashed', '– Dashed']];

const svg = d => `<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">${d}</svg>`;
const ICON = {
  search: svg('<circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/>'),
  compose: svg('<path d="M12 4H6a2 2 0 0 0-2 2v12a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-6"/><path d="M18.4 2.6a2 2 0 0 1 3 3L12 15l-4 1 1-4Z"/>'),
  system: svg('<circle cx="12" cy="12" r="9"/><path d="M12 3v18a9 9 0 0 0 0-18Z" fill="currentColor"/>'),
  sun: svg('<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/>'),
  moon: svg('<path d="M20 14.5A8 8 0 0 1 9.5 4 8 8 0 1 0 20 14.5Z"/>'),
  chevron: svg('<path d="m6 9 6 6 6-6"/>'),
  back: svg('<path d="m15 18-6-6 6-6"/>'),
  pin: svg('<path d="M12 17v5M9 3h6l-1 7 4 4H6l4-4Z"/>'),
  trash: svg('<path d="M3 6h18M8 6V4h8v2M19 6l-1 14H6L5 6"/>'),
  copy: svg('<rect x="8" y="8" width="13" height="13" rx="2"/><path d="M16 8V5a2 2 0 0 0-2-2H5a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h3"/>'),
  list: svg('<path d="M9 6h12M9 12h12M9 18h12"/><circle cx="4" cy="6" r="1" fill="currentColor"/><circle cx="4" cy="12" r="1" fill="currentColor"/><circle cx="4" cy="18" r="1" fill="currentColor"/>'),
  brush: svg('<path d="m14 4 6 6-9 9H5v-6Z"/><path d="m12 6 6 6"/>'),
  marker: svg('<path d="m9 11-6 6v3h9l3-3"/><path d="m22 12-4.6 4.6a2 2 0 0 1-2.8 0l-5.2-5.2a2 2 0 0 1 0-2.8L14 4"/>'),
};

const S = { notes: [], custom: [], folder: 'all', current: null };
const $ = id => document.getElementById(id);
const app = $('app');

function el(tag, props = {}, ...kids) {
  const node = Object.assign(document.createElement(tag), props);
  node.append(...kids.flat().filter(k => k != null && k !== false));
  return node;
}
const iconEl = name => el('span', { innerHTML: ICON[name], style: 'display:grid' });

// MARK: - Notes

const folders = () => [...BUILT_IN, ...S.custom];
const folderName = id => folders().find(f => f[0] === id)?.[1] ?? 'Notes';
const current = () => S.notes.find(n => n.id === S.current) ?? null;
const isEmpty = n => !n.title.trim() && !n.text.trim();

function displayTitle(n) {
  const t = n.title.trim();
  if (t) return t;
  const first = n.text.split('\n').map(s => s.trim()).find(Boolean);
  return first ? first.slice(0, 60) : 'New note';
}

/** The first line with words in it; an untitled note's first line is its title already. */
function snippet(n) {
  const lines = n.text.split('\n').map(s => s.trim()).filter(s => s && s !== '-');
  if (!n.title.trim()) lines.shift();
  const first = lines[0];
  if (!first) return 'No additional text';
  return first.startsWith('- ') ? first.slice(2) : first;
}

function editedLabel(ms) {
  const d = new Date(ms), now = new Date();
  const day = x => new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime();
  const days = Math.round((day(now) - day(d)) / 864e5);
  if (days === 0) return d.toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' });
  if (days === 1) return 'Yesterday';
  if (days < 6) return d.toLocaleDateString([], { weekday: 'short' });
  return d.toLocaleDateString([], { day: 'numeric', month: 'short' });
}

function matches(n, q) {
  q = q.toLowerCase();
  return !q || n.title.toLowerCase().includes(q) || n.text.toLowerCase().includes(q);
}

/** This folder, filtered by the search, pinned first, then newest. */
function shown() {
  const q = $('search').value.trim();
  return S.notes
    .filter(n => (S.folder === 'all' || n.folder === S.folder) && matches(n, q))
    .sort((a, b) => (b.pinned - a.pinned) || (b.updated - a.updated));
}

// MARK: - Saving

let saveTimer = null;

function save() {
  clearTimeout(saveTimer);
  saveTimer = null;
  flushEditor();
  const data = JSON.stringify({ version: 1, notes: S.notes, folders: S.custom });
  if (!invoke) { localStorage.setItem('slate', data); return Promise.resolve(); }
  return invoke('save', { data }).catch(e => toast(`Couldn't save: ${e}`));
}

function persist() {
  clearTimeout(saveTimer);
  saveTimer = setTimeout(save, 400);
}

async function load() {
  const raw = invoke ? await invoke('load') : localStorage.getItem('slate');
  if (!raw) return;
  const data = JSON.parse(raw);
  S.notes = data.notes ?? [];
  S.custom = data.folders ?? [];
}

// MARK: - Actions

function select(id) {
  flushEditor();
  const old = current();
  // Like the Mac app: a note you leave without writing anything isn't kept.
  if (old && old.id !== id && isEmpty(old)) S.notes = S.notes.filter(n => n !== old);
  S.current = id;
  setEditorOpen(true);
  renderEditor();
  renderList();
}

function newNote() {
  const now = Date.now();
  const n = { id: crypto.randomUUID(), title: '', html: '', text: '', pinned: false,
              folder: S.folder === 'all' ? 'personal' : S.folder, created: now, updated: now };
  S.notes.push(n);
  select(n.id);
  E.title?.focus();
  persist();
}

function remove(n) {
  if (n.id === S.current) {
    S.current = shown().find(o => o !== n)?.id ?? null;
    setEditorOpen(false);
    S.notes = S.notes.filter(o => o !== n);
    renderEditor();
  } else {
    S.notes = S.notes.filter(o => o !== n);
  }
  renderList();
  persist();
  toast('Note deleted');
}

function togglePin(n) {
  n.pinned = !n.pinned;
  renderList();
  if (n.id === S.current) renderPin();
  persist();
}

function addFolder() {
  const names = folders().map(f => f[1]);
  let k = 1;
  const name = i => (i > 1 ? `New folder ${i}` : 'New folder');
  while (names.includes(name(k))) k += 1;
  const id = `f${Date.now()}`;
  S.custom.push([id, name(k)]);
  S.folder = id;
  closeMenus();
  renderList();
  persist();
  toast('Folder created');
}

function setEditorOpen(open) { app.classList.toggle('editor-open', open); }

let toastTimer;
function toast(text) {
  $('toastText').textContent = text;
  $('toast').classList.add('show');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => $('toast').classList.remove('show'), 3200);
}

// MARK: - Theme

const dark = matchMedia('(prefers-color-scheme: dark)');
const THEMES = [['system', 'System', 'system'], ['light', 'Light', 'sun'], ['dark', 'Dark', 'moon']];

function applyTheme() {
  const pref = localStorage.getItem('theme') || 'system';
  document.documentElement.dataset.theme = pref === 'dark' || (pref === 'system' && dark.matches) ? 'dark' : 'light';
  appWindow?.setTheme(pref === 'system' ? null : pref).catch(() => {});
  const i = THEMES.findIndex(t => t[0] === pref);
  $('theme').querySelectorAll('button').forEach((b, j) => b.setAttribute('aria-checked', String(i === j)));
  $('theme').querySelector('.thumb').style.transform = `translateX(${i * 34}px)`;
}

/** The old theme crossfades into the new. */
function chooseTheme(pref) {
  if (pref) localStorage.setItem('theme', pref);
  document.startViewTransition ? document.startViewTransition(applyTheme) : applyTheme();
}

function renderThemeSwitch() {
  $('theme').replaceChildren(el('span', { className: 'thumb' }), ...THEMES.map(([key, title, icon]) => {
    const b = el('button', { title, role: 'radio', onclick: () => chooseTheme(key) }, iconEl(icon));
    b.setAttribute('aria-label', title);
    return b;
  }));
}

// MARK: - List

const rowEls = new Map();
let listTimer;
const renderListSoon = () => { clearTimeout(listTimer); listTimer = setTimeout(renderList, 150); };

/** Rows are kept and moved, not rebuilt, so moves can animate (FLIP). */
function renderList() {
  flushEditor();
  const list = shown();
  const before = new Map([...rowEls].map(([id, r]) => [id, r.getBoundingClientRect().top]));
  const q = $('search').value.trim();

  $('folderName').textContent = folderName(S.folder);
  $('count').textContent = `${list.length} ${list.length === 1 ? 'note' : 'notes'}`;
  app.classList.toggle('searching', !!$('search').value);

  const kids = [];
  list.forEach((n, i) => {
    if (i === 0 || n.pinned !== list[i - 1].pinned) kids.push(el('div', { className: 'label', textContent: n.pinned ? 'Pinned' : 'Notes' }));
    let row = rowEls.get(n.id);
    if (!row) {
      row = el('button', { className: 'row press', onclick: () => select(n.id) });
      row.addEventListener('contextmenu', e => { e.preventDefault(); rowMenu(e, n); });
      rowEls.set(n.id, row);
    }
    row.replaceChildren(el('div', { className: 't', textContent: displayTitle(n) }),
      el('div', { className: 'm' }, el('b', { textContent: editedLabel(n.updated) }), el('span', { textContent: snippet(n) })));
    row.classList.toggle('on', n.id === S.current);
    kids.push(row);
  });
  if (!list.length) kids.push(el('div', { className: 'none', textContent: q ? `No matches for “${q}”.` : 'No notes in this folder yet.' }));
  for (const id of rowEls.keys()) if (!list.some(n => n.id === id)) rowEls.delete(id);
  $('rows').replaceChildren(...kids);

  for (const [id, row] of rowEls) {
    const was = before.get(id);
    if (was == null) {
      row.animate([{ opacity: 0, transform: 'translateY(-6px)' }, { opacity: 1, transform: 'none' }], { duration: 220, easing: 'ease-out' });
    } else {
      const dy = was - row.getBoundingClientRect().top;
      if (dy) row.animate([{ transform: `translateY(${dy}px)` }, { transform: 'none' }], { duration: 300, easing: 'cubic-bezier(.2,.8,.2,1)' });
    }
  }
}

// MARK: - Menus

function openMenu(menu, x, y, items) {
  closeMenus();
  menu.replaceChildren(...items);
  menu.style.left = `${Math.max(8, Math.min(x, innerWidth - 220))}px`;
  menu.style.top = `${Math.max(8, Math.min(y, innerHeight - menu.offsetHeight - 8))}px`;
  requestAnimationFrame(() => menu.classList.add('open'));
}

function closeMenus() {
  document.querySelectorAll('.menu.open').forEach(m => m.classList.remove('open'));
  app.classList.remove('folder-open');
}

/** Toolbar menus mustn't take focus from the note, or the selection goes with it. */
const keepFocus = b => { b.addEventListener('mousedown', e => e.preventDefault()); return b; };
const item = (label, onclick, extra = {}) =>
  keepFocus(el('button', { className: 'press', onclick: () => { closeMenus(); onclick(); }, ...extra }, label));

function folderMenu() {
  const r = $('folderBtn').getBoundingClientRect();
  openMenu($('folderMenu'), r.left, r.bottom + 6, [
    ...folders().map(([id, name]) => el('button', {
      className: `press${id === S.folder ? ' on' : ''}`,
      onclick: () => { S.folder = id; closeMenus(); renderList(); },
    }, el('span', { textContent: name }), el('span', { className: 'n', textContent: String(id === 'all' ? S.notes.length : S.notes.filter(n => n.folder === id).length) }))),
    el('hr'),
    el('button', { className: 'press add', textContent: '+  New folder', onclick: addFolder }),
  ]);
  app.classList.add('folder-open');
}

/** Right-click (or a long press on a touch screen): pin or delete. */
function rowMenu(e, n) {
  openMenu($('popover'), e.clientX, e.clientY, [
    item(n.pinned ? 'Unpin' : 'Pin', () => togglePin(n)),
    el('hr'),
    item('Delete', () => remove(n), { className: 'press danger' }),
  ]);
}

// MARK: - Editor

const E = {};   // the open note's elements, and whether the body has unsaved typing

function renderPin() {
  const n = current();
  E.pin.classList.toggle('pinned', n.pinned);
  E.pin.title = n.pinned ? 'Unpin' : 'Pin';
}

function renderEditor() {
  const n = current();
  Object.keys(E).forEach(k => delete E[k]);
  if (!n) {
    $('editor').replaceChildren(el('div', { className: 'empty' },
      el('h2', { textContent: 'Nothing open' }),
      el('p', { textContent: 'Pick a note from the list or start a new one.' }),
      el('button', { className: 'primary', textContent: 'New note', onclick: newNote })));
    return;
  }

  const tool = (content, title, run, cls = 'tool') =>
    keepFocus(el('button', { className: `${cls} press`, title, onclick: run }, typeof content === 'string' && ICON[content] ? iconEl(content) : content));

  E.edited = el('span', { className: 'edited', textContent: `Edited ${editedLabel(n.updated)}` });
  E.pin = tool('pin', 'Pin', () => togglePin(n), 'tool big');
  const bar = el('div', { className: 'bar' },
    el('button', { className: 'back press', onclick: () => setEditorOpen(false) }, iconEl('back'), 'Notes'),
    E.edited, el('div', { className: 'grow' }),
    tool('list', 'List', e => popup(e, LIST_KINDS.map(([k, label]) => item(label, () => applyList(k))))),
    tool(el('b', { textContent: 'B' }), 'Bold (Ctrl+B)', () => exec('bold')),
    tool(el('i', { textContent: 'I', style: 'font-family:serif' }), 'Italic (Ctrl+I)', () => exec('italic')),
    tool(el('u', { textContent: 'U' }), 'Underline (Ctrl+U)', () => exec('underline')),
    tool(el('s', { textContent: 'S' }), 'Strikethrough (Ctrl+Shift+X)', () => exec('strikeThrough')),
    tool('brush', 'Text colour', e => popup(e, [
      item('Default', () => color(0)), el('hr'),
      ...COLORS.map(([k, name], i) => item([el('span', { className: 'swatch', style: `background:var(--c-${k})` }), name], () => color(i + 1))),
    ])),
    tool('marker', 'Highlight', e => popup(e, [
      ...HIGHLIGHTS.map(([k, name], i) => item([el('span', { className: 'swatch', style: `background:var(--h-${k})` }), name], () => highlight(i + 1))),
      el('hr'), item('No highlight', () => highlight(0)),
    ])),
    el('span', { className: 'sep' }),
    tool('copy', 'Copy note', () => navigator.clipboard.writeText(shareText(n)).then(() => toast('Copied to clipboard')), 'tool big'),
    E.pin,
    tool('trash', 'Delete note', () => remove(n), 'tool big'));
  renderPin();

  E.title = el('input', { className: 'title', value: n.title, placeholder: 'Title', spellcheck: true });
  E.title.addEventListener('input', () => { n.title = E.title.value; touched(n); });
  E.title.addEventListener('keydown', e => { if (e.key === 'Enter') { e.preventDefault(); E.body.focus(); } });

  E.body = el('div', { className: 'body', contentEditable: 'true', spellcheck: true });
  E.body.innerHTML = n.html || '<div><br></div>';
  E.body.classList.toggle('blank', !n.text);
  E.body.addEventListener('input', () => {
    normalize(E.body);
    E.dirty = true;
    E.body.classList.toggle('blank', !E.body.textContent);
    touched(n);
  });
  E.body.addEventListener('keydown', onBodyKey);
  E.body.addEventListener('paste', e => {          // plain text, so a note keeps its own look
    e.preventDefault();
    document.execCommand('insertText', false, e.clipboardData.getData('text/plain'));
  });
  E.note = n;

  $('editor').replaceChildren(el('div', { className: 'note' }, bar, el('div', { className: 'page' }, E.title, E.body)));
}

/** Typing marks the note changed; the list and disk catch up a moment later. */
function touched(n) {
  n.updated = Date.now();
  if (E.edited) E.edited.textContent = `Edited ${editedLabel(n.updated)}`;
  renderListSoon();
  persist();
}

/** Copies the body's HTML and text into the note — deferred from each keystroke. */
function flushEditor() {
  if (!E.dirty || !E.note) return;
  E.note.html = E.body.innerHTML;
  E.note.text = [...E.body.childNodes].map(node => node.textContent).join('\n');
  E.dirty = false;
}

const shareText = n => { flushEditor(); return [n.title.trim(), n.text.trim()].filter(Boolean).join('\n\n'); };

function popup(e, items) {
  const r = e.currentTarget.getBoundingClientRect();
  openMenu($('popover'), r.left, r.bottom + 6, items);
}

function exec(command, value = null) {
  if (document.activeElement !== E.body) return;
  document.execCommand('styleWithCSS', false, false);
  document.execCommand(command, false, value);
}

// Colours go in as stand-in values that style.css maps to the palette, so
// a colour picked in light mode still reads in dark mode.
const color = i => exec('foreColor', `#0101${String(i).padStart(2, '0')}`);
const highlight = i => exec('hiliteColor', `rgb(2, 2, ${i})`);

// MARK: - Lines and lists

/** Each line of the body is a top-level <div>. Typing into an empty body
 *  makes a bare text node; wrap it, keeping the caret where it was. */
function normalize(body) {
  if ([...body.childNodes].every(n => n.nodeName === 'DIV')) return;
  const sel = getSelection(), node = sel.anchorNode, offset = sel.anchorOffset;
  let run = null;
  for (const child of [...body.childNodes]) {
    if (child.nodeName === 'DIV') { run = null; continue; }
    if (!run) { run = document.createElement('div'); body.insertBefore(run, child); }
    run.append(child);
  }
  if (node && body.contains(node)) sel.collapse(node, offset);
}

function lineAt(node) {
  while (node && node.parentNode !== E.body) node = node.parentNode;
  return node?.nodeName === 'DIV' ? node : null;
}

/** A range over characters [start, end) of a line's text. */
function rangeIn(line, start, end) {
  const range = document.createRange();
  range.setStart(line, 0);
  range.setEnd(line, 0);
  const walk = document.createTreeWalker(line, NodeFilter.SHOW_TEXT);
  let at = 0, node, startSet = false;
  while ((node = walk.nextNode())) {
    const len = node.data.length;
    if (!startSet && start <= at + len) { range.setStart(node, start - at); startSet = true; }
    if (end <= at + len) { range.setEnd(node, end - at); return range; }
    at += len;
  }
  return range;
}

function selectRange(range) {
  const sel = getSelection();
  sel.removeAllRanges();
  sel.addRange(range);
}

/** Return continues a list, or ends it on an empty item. */
function onBodyKey(e) {
  if (e.key !== 'Enter' || e.shiftKey || e.isComposing) return;
  const sel = getSelection();
  if (!sel.isCollapsed) return;
  const line = lineAt(sel.anchorNode);
  if (!line) return;
  const upTo = document.createRange();
  upTo.setStart(line, 0);
  upTo.setEnd(sel.anchorNode, sel.anchorOffset);
  const text = line.textContent;
  const r = Lists.onReturn(text);
  if (!r || upTo.toString().length < r.markerLength) return;

  e.preventDefault();
  if (r.end) {
    selectRange(rangeIn(line, 0, text.length));
    document.execCommand('delete');
  } else {
    document.execCommand('insertParagraph');
    document.execCommand('insertText', false, r.prefix);
  }
}

/** Puts a list marker on every line the selection touches. */
function applyList(style) {
  E.body.focus();
  if (!E.body.firstChild) E.body.innerHTML = '<div><br></div>';
  const sel = getSelection();
  if (!sel.rangeCount || !E.body.contains(sel.anchorNode)) selectRange(rangeIn(E.body.lastChild, 1e9, 1e9));
  const range = sel.getRangeAt(0);
  const lines = [...E.body.children].filter(l => range.intersectsNode(l));
  if (!lines.length) return;

  const edits = Lists.apply(style, lines.map(l => l.textContent));
  for (let i = lines.length - 1; i >= 0; i--) {
    const { replace, with: w } = edits[i];
    if (!replace && !w) continue;
    selectRange(rangeIn(lines[i], 0, replace));
    document.execCommand(w ? 'insertText' : 'delete', false, w);
  }
  const last = lines[lines.length - 1];
  selectRange(rangeIn(last, last.textContent.length, last.textContent.length));
}

// MARK: - Keys

addEventListener('keydown', e => {
  const ctrl = e.ctrlKey || e.metaKey;
  if (e.key === 'Escape') {
    if (document.querySelector('.menu.open')) return closeMenus();
    if (document.activeElement === $('search')) { $('search').value = ''; $('search').blur(); renderList(); }
    return;
  }
  if (!ctrl) return;
  if (e.key.toLowerCase() === 'n' && !e.shiftKey) { e.preventDefault(); newNote(); }
  else if (e.key.toLowerCase() === 'k') { e.preventDefault(); setEditorOpen(false); $('search').focus(); $('search').select(); }
  else if (e.shiftKey && e.code === 'KeyX') { e.preventDefault(); exec('strikeThrough'); }
  else if (e.shiftKey && e.code === 'KeyH') { e.preventDefault(); highlight(1); }
  else if (e.shiftKey && e.code === 'Digit7') { e.preventDefault(); applyList('bulleted'); }
  else if (e.shiftKey && e.code === 'Digit8') { e.preventDefault(); applyList('dashed'); }
  else if (e.shiftKey && e.code === 'Digit9') { e.preventDefault(); applyList('numbered'); }
  else if (['r', 'p', 'f', 'g'].includes(e.key.toLowerCase()) || e.key === 'F5') e.preventDefault();  // no browser reload/print/find
});

// The browser's own right-click menu only where there's text to cut, copy or paste.
addEventListener('contextmenu', e => { if (!e.target.closest('input, [contenteditable]')) e.preventDefault(); });
addEventListener('mousedown', e => {
  if (!e.target.closest('.menu') && !e.target.closest('#folderBtn')) closeMenus();
});
addEventListener('blur', closeMenus);

// MARK: - Start

async function start() {
  $('new').innerHTML = ICON.compose;
  $('new').onclick = newNote;
  document.querySelector('.search-icon').innerHTML = ICON.search;
  document.querySelector('.chev').innerHTML = ICON.chevron;
  $('folderBtn').onclick = () => (app.classList.contains('folder-open') ? closeMenus() : folderMenu());
  $('search').addEventListener('input', renderList);
  $('searchClear').onclick = () => { $('search').value = ''; renderList(); $('search').focus(); };
  renderThemeSwitch();
  applyTheme();
  dark.addEventListener('change', () => chooseTheme());

  try { await load(); } catch (e) { toast(`Couldn't open your notes: ${e}`); }
  S.current = [...S.notes].sort((a, b) => b.updated - a.updated)[0]?.id ?? null;
  renderList();
  renderEditor();

  // Whatever was typed in the last moment is saved before the window closes.
  appWindow?.onCloseRequested(async () => { await save(); });
  addEventListener('beforeunload', () => { if (!invoke) save(); });
}

start();
