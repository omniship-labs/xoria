// The lands' pictures in the app builds (tools/ci/pack_pictures.py, run by
// build-xoria.yml): packed for the graphics chip there, small in the website.
// Run: node --test tests/web/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';

const root = new URL('../../', import.meta.url).pathname;
const SCRIPT = join(root, 'tools/ci/pack_pictures.py');
const LOSSY = 1;
const BASIS = 3;

const run = (...args) => {
  const done = spawnSync('python3', ['-I', SCRIPT, ...args], { encoding: 'utf8' });
  return { code: done.status, out: done.stdout + done.stderr };
};

const settings = (texture, mipmaps) => `[remap]

importer="texture"
path="res://${texture}"

[params]

compress/mode=1
compress/lossy_quality=0.8
compress/uastc_level=0
compress/rdo_quality_loss=0.0
mipmaps/generate=${mipmaps}
`;

function write(path, data) {
  mkdirSync(dirname(path), { recursive: true });
  writeFileSync(path, data);
}

// The first 40 bytes of Godot's imported picture; the last four say how the
// pixels are kept.
function texture(kind) {
  const head = Buffer.alloc(40);
  head.write('GST2');
  head.writeUInt32LE(kind, 36);
  return head;
}

function project(pictures) {
  const dir = mkdtempSync(join(tmpdir(), 'pack-'));
  for (const { name, width = 1024, height = 512, mipmaps = true } of pictures) {
    const png = Buffer.alloc(24);
    png.writeUInt32BE(width, 16);
    png.writeUInt32BE(height, 20);
    const ctex = `.godot/imported/${name.replaceAll('/', '_')}.ctex`;
    write(join(dir, 'assets/art', name), png);
    write(join(dir, 'assets/art', `${name}.import`), settings(ctex, mipmaps));
    write(join(dir, ctex), texture(LOSSY));
  }
  return {
    dir,
    settings: (name) => readFileSync(join(dir, 'assets/art', `${name}.import`), 'utf8'),
    ctex: (name) => join(dir, `.godot/imported/${name.replaceAll('/', '_')}.ctex`),
  };
}

test('a land picture is set to be packed, and its old copy goes', () => {
  const p = project([{ name: 'pine_wood/bark.png' }]);
  const result = run(p.dir);
  assert.equal(result.code, 0, result.out);
  assert.match(p.settings('pine_wood/bark.png'), /^compress\/mode=4$/m);
  assert.match(p.settings('pine_wood/bark.png'), /^compress\/lossy_quality=0\.8$/m, 'the rest stays');
  assert.ok(!existsSync(p.ctex('pine_wood/bark.png')), 'so Godot has to import it again');
});

test('portraits, flat pictures and sides that make no whole blocks are left alone', () => {
  const others = [
    { name: 'players/mirrow.png' },
    { name: 'water/patterns.png', mipmaps: false },
    { name: 'pine_wood/odd.png', width: 1023 },
  ];
  const p = project([{ name: 'pine_wood/bark.png' }, ...others]);
  assert.equal(run(p.dir).code, 0);
  for (const { name } of others) {
    assert.match(p.settings(name), /^compress\/mode=1$/m, name);
    assert.ok(existsSync(p.ctex(name)), name);
  }
});

test('the check fails while a picture is not packed, and names it', () => {
  const p = project([{ name: 'pine_wood/bark.png' }, { name: 'pine_wood/fern.png' }]);
  writeFileSync(p.ctex('pine_wood/bark.png'), texture(BASIS));
  const before = run('--check', p.dir);
  assert.notEqual(before.code, 0);
  assert.ok(before.out.includes('fern.png') && !before.out.includes('bark.png'), before.out);
  writeFileSync(p.ctex('pine_wood/fern.png'), texture(BASIS));
  assert.equal(run('--check', p.dir).code, 0);
});

test('a project with nothing to pack fails, so a moved folder is noticed', () => {
  assert.notEqual(run(project([]).dir).code, 0);
});

test('the website is exported before the pictures are packed, every app after', () => {
  const build = readFileSync(join(root, '.github/workflows/build-xoria.yml'), 'utf8');
  const at = (text) => {
    const found = build.indexOf(text);
    assert.notEqual(found, -1, text);
    return found;
  };
  const pack = at('python3 tools/ci/pack_pictures.py .');
  const check = at('python3 tools/ci/pack_pictures.py --check .');
  assert.ok(at('export_one Web ') < pack && at('../../xoria-web.zip .)') < pack);
  assert.ok(pack < build.indexOf('godot --headless --import', pack));
  assert.ok(build.indexOf('godot --headless --import', pack) < check);
  for (const app of ['export_one macOS build', 'export_one Windows', 'export_one Linux', 'export_one Android',
    '--export-release "Android Play"', 'export_one "macOS App Store"', '--export-release iOS']) {
    assert.ok(check < at(app), app);
  }
});

test('the repository keeps the small pictures', () => {
  const settingsOf = readFileSync(join(root, 'assets/art/pine_wood/pine_wood_bark.png.import'), 'utf8');
  assert.match(settingsOf, /^compress\/mode=1$/m);
});
