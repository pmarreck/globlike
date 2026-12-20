import fs from 'node:fs'
import assert from 'node:assert/strict'
const [out,,tmp,guide] = process.argv.slice(2)
const read = path => fs.readFileSync(path,'utf8')
const html = s => s.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;')
const json = data => JSON.stringify(data).replaceAll('<','\\u003c')
const repo = 'https://github.com/pmarreck/globlike'
const base = 'https://pmarreck.github.io/globlike/'
const url = base+'README.html'
const readme = read('README.md')
const first = {
  name:'Photo archive', pattern:readme.split('```text\n')[1].split('\n')[0],
  paths:'album/photo-2026.jpg\nphoto-1984.jpg\nscan/photo-24.jpg\nbackup/nyc/photo-2025.JPG',
  hint:'**/ reaches any folder depth, including the root. The regex checks exactly four digits. Turn on Ignore case to include .JPG.'
}
const more = [
  {name:'Build inputs',pattern:'src/**/*.@(js|ts)',paths:'src/index.ts\nsrc/ui/menu.js\nsrc/logo.svg\ntest/mock.ts',
   hint:'Use @(js|ts) to accept either extension. The src/ prefix keeps tests outside the source tree out of the build.'},
  {name:'Log rotation',pattern:'logs/*-%r{[0-9]+}.gz',paths:'logs/api-1.gz\nlogs/web-107.gz\nlogs/web-old.gz\nlogs/tmp/db-1.gz',
   hint:'The star stays inside a single folder. The regex accepts a rotation number of any length.'},
  {name:'Translations',pattern:'locale/??/messages.json',paths:'locale/fr/messages.json\nlocale/日本/messages.json\nlocale/en-US/messages.json\nlocale/a/messages.json',
   hint:'Each ? consumes one Unicode character. Two question marks check the length of a folder name, regardless of its byte count.'}
]
const engine = fs.readFileSync(tmp+'/engine.wasm')
const module = new WebAssembly.Module(engine)
assert.deepEqual(WebAssembly.Module.imports(module),[])
function check({pattern,paths},fold=false) {
  const m = new WebAssembly.Instance(module).exports
  const data = Buffer.from(pattern+'\n'+paths)
  new Uint8Array(m.memory.buffer,m.buffer(),data.length).set(data)
  const n = m.classify(data.length,fold)
  const bytes = Buffer.from(m.memory.buffer,m.results(),n || paths.split('\n').length)
  return n ? bytes.toString() : [...bytes]
}
for (const e of [first,...more]) assert.deepEqual(check(e),[1,1,0,0])
assert.deepEqual(check(first,true),[1,1,0,1])
assert.match(check({...first,pattern:'%r{'}),/unclosed/)
const title = 'globlike · Path matching for Zig and C'
const description = 'Match paths with ordinary globs, extended globs, and inline regex in one portable library. Try your own paths in the browser.'
const alt = 'globlike pattern for photo filenames with four digits'
const preview = base+'preview.png'
const icon = 'data:image/png;base64,'+fs.readFileSync(out+'/icon.png').toString('base64')
const licenses = ['LICENSE','PCRE2-LICENSE.md',tmp+'/zig.txt',guide+'/licenses.txt'].map(read).join('\n')
const command = read('docs/c-api.md').split('```sh\n')[1].split('```')[0].trim()
const link = (file,name) => `<a href="${repo}/blob/yolo/${file}">${name} ↗</a>`
fs.writeFileSync(out+'/README.html',`<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>${title}</title><meta name="description" content="${description}">
<link rel="canonical" href="${url}"><link rel="icon" href="${icon}"><link rel="apple-touch-icon" href="icon.png">
<meta property="og:type" content="website"><meta property="og:url" content="${url}">
<meta property="og:image:width" content="1200"><meta property="og:image:height" content="630">
<meta name="twitter:card" content="summary_large_image">
${Object.entries({title,description,image:preview,'image:alt':alt}).map(([k,v])=>`<meta property="og:${k}" content="${v}"><meta name="twitter:${k}" content="${v}">`).join('\n')}
<script type="application/json" id="frontmatter">${json({schema:1,kind:'guide',title,sources:[repo+'/blob/yolo/README.md',repo+'/blob/yolo/docs/c-api.md']})}</script>
<style>${read('web/style.css')}</style></head>
<body><header><a class="brand" href="#top"><img src="${icon}" alt="">globlike</a>
<nav><a href="#play">Playground</a><a href="#syntax">Syntax</a><a href="#c">C API</a><a href="${repo}">GitHub ↗</a></nav></header>
<main id="top">
<section class="hero"><div><small>Path matching &nbsp; / &nbsp; Zig + C</small>
<h1>Keep the glob.<br>Add <em>regex.</em></h1>
<p>Pick out a year, a build number, or a file extension. Write the path as a familiar glob and use regex just where you need it.</p></div>
<figure><figcaption>Inside a pattern</figcaption>
<code>${html(first.pattern).replace(/%r\{.*\}/,'<mark>$&</mark>')}</code>
<div class="tip">↑ &nbsp; Exactly four digits</div>
<div class="sample">✓ &nbsp; ${html(first.paths.split('\n')[0])}</div>
<div>× &nbsp; album/photo-final.jpg</div></figure></section>
<section id="play"><div class="heading"><h2>Try a pattern</h2><span>Runs locally · Zig + PCRE2 via WebAssembly</span></div>
<div id="demo"><p>Enable JavaScript to edit these examples.</p>
${[first,...more].map(e=>`<h3>${e.name}</h3><code>${html(e.pattern)}</code><p>Matches ${html(e.paths.split('\n')[0])}. Skips ${html(e.paths.split('\n')[2])}.</p>`).join('')}</div>
<details><summary>Playground help</summary><p>Edit either field to run again. Each line is a separate path, including empty lines. Use forward slashes on every platform. Reset restores the selected example. The demo accepts 512 paths, 16 KiB of combined UTF-8 input and three seconds per run. It reads no files.</p></details></section>
<section class="lower"><article id="syntax"><small>Pattern reference</small><h2>Read it left to right</h2>
<dl>${[['*','Any number of characters within a path segment.'],['**/','Zero or more directories.'],['?','One Unicode character other than a slash.'],['[abc]','One character from the set.'],['@(js|ts)','Exactly one of the alternatives.'],['%r{…}','An inline PCRE2 expression. The DFA engine supports a subset of PCRE2.'],['regex:','Switch the entire pattern to regex search.']].map(([a,b])=>`<dt><code>${a}</code></dt><dd>${b}</dd>`).join('')}</dl>
${link('README.md#matching','Full syntax and Zig API')}</article>
<article id="c"><small>C ABI v1</small><h2>Compile once, match many</h2>
<p>Pass UTF-8 bytes and lengths to <code>globlike_compile_v1</code>. Reuse the handle with <code>globlike_match_v1</code> for each path, then call <code>globlike_free_v1</code>. A miss has its own status, separate from errors.</p>
<p>From a checkout on x86-64 Linux with Nix, build the static musl example. Your application and the archives must target the same libc.</p>
<pre><code>${html(command)}</code></pre>
<details><summary>Read the complete C example</summary><pre><code>${html(read('examples/match.c'))}</code></pre></details>
${link('include/globlike.h','Header')} &nbsp; ${link('docs/c-api.md','Build and link guide')}</article></section></main>
<footer><details><summary>Licenses</summary><pre>${html(licenses)}</pre></details><a href="#top">Back to top ↑</a></footer>
<script type="application/json" id="examples">${json({first,more})}</script>
<script type="text/plain" id="worker">${read('web/worker.js')}</script>
<script type="text/plain" id="engine">${engine.toString('base64')}</script>
<script>${read(guide+'/elm.min.js')}</script><script>${read('web/adapter.js')}</script></body></html>`)
