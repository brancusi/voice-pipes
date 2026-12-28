// Exercise the built files a browser or an agent will fetch. No network or server required.
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';

const dist = fileURLToPath(new URL('../dist/', import.meta.url));
const read = (name) => readFileSync(join(dist, name), 'utf8');
const version = readFileSync(new URL('../../VERSION', import.meta.url), 'utf8').trim();
const site = 'https://voicepipes.app';
const guide = read('install.md');
const redirects = read('_redirects');
const home = read('index.html');

assert.match(guide, /^# Install Voice Pipes/);
assert.match(guide, /https:\/\/voicepipes\.app\/install\.sh/);
assert.match(guide, /vp setup --check --json/);
assert.match(guide, /ready: false/);
assert.match(guide, /choose_shortcut/);
for (const file of ['setup.html', 'docs/install.html', 'install.md']) {
  const text = read(file);
  assert.match(text, /Option–Space/);
  assert.match(text, /Change…/);
  assert.match(text, /Continue/);
  assert.match(text, /Dictation worked\./);
}
assert.match(read('_headers'), /^\/install\.md\n +Content-Type: text\/markdown/m);
assert.doesNotMatch(redirects, /^\/install\.md\s/m);
assert.match(redirects, /^\/install\.sh https:\/\/github\.com\/brancusi\/voice-tools-releases\/releases\/latest\/download\/install\.sh 302$/m);
assert.match(home, /href="\/install\.md"/);
assert.match(home, /\/releases\/latest\/download\/Voice-Pipes\.dmg/);
assert.ok(home.includes(version), 'Home page must match the app changelog');
assert.ok(read('llms.txt').includes(site + '/install.md'));
const prompt = home.match(/<code\b[^>]*>(Install Voice Pipes on this Mac [^<]+)<\/code>/)?.[1];
assert.ok(prompt?.includes(site + '/install.md'), 'The prompt should be readable without JavaScript');
for (const file of ['setup.html', 'docs.html', 'docs/agents.html', 'docs/install.html']) {
  assert.ok(read(file).includes(prompt), file + ' must match the homepage agent prompt');
}

const files = new Set(readdirSync(dist, { recursive: true }));
let links = 0;
function checkLink(path, from) {
  const url = new URL(path, new URL('/' + from.replace(/\.html$/, ''), site));
  if (url.origin !== site || url.pathname === '/install.sh') return;
  const raw = decodeURIComponent(url.pathname.slice(1)) || 'index.html';
  const target = files.has(raw + '.html') ? raw + '.html' : raw;
  assert.ok(files.has(target), from + ' has a broken link to ' + path);
  if (url.hash && target.endsWith('.html')) {
    assert.ok(read(target).includes('id="' + decodeURIComponent(url.hash.slice(1)) + '"'), from + ' has a broken anchor ' + path);
  }
  links++;
}
for (const file of files) {
  if (file.endsWith('.html')) {
    const html = read(file);
    for (const [, path] of html.matchAll(/<(?:a|img|link)\b[^>]*?\s(?:href|src)="([^"]+)"/g)) checkLink(path, file);
    if (file === 'docs.html' || file.startsWith('docs/')) {
      for (const [, declared] of html.matchAll(/matches Voice Pipes (?:<strong>)?(\d+\.\d+\.\d+)/gi)) {
        assert.equal(declared, version, file + ' describes a different release');
      }
    }
  } else if (file === 'llms.txt' || file === 'install.md') {
    for (const [path] of read(file).matchAll(/https:\/\/voicepipes\.app(?:\/[\w./#-]*)?/g)) checkLink(path, file);
  }
}
console.log('Verified installation routes, agent prompt and ' + links + ' local links for Voice Pipes ' + version + '.');
