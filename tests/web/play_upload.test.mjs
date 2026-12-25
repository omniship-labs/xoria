// Google Play uploads (tools/ci/play_upload.py, run by google-play.yml): the
// signed token request, one edit per upload, and the fallback to a draft
// release while the app is still a draft in Play Console.
// Run: node --test tests/web/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, writeFileSync, readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const TOOLS = new URL('../../tools/ci/', import.meta.url).pathname;

// Runs Python with play_upload imported as p and returns what it prints as JSON.
function py(body, env = {}) {
  const code = `import sys, json; sys.path.insert(0, ${JSON.stringify(TOOLS)}); import play_upload as p\n${body}`;
  const out = execFileSync('python3', ['-I', '-c', code], { env: { ...process.env, ...env } });
  return JSON.parse(out.toString());
}

// A fake Google: records each call and answers like the Play Developer API.
// draftApp makes the first commit fail the way Google does for a draft app.
const FAKE = `
calls = []
def fake(draft_app, used=False):
    state = {"failed": False}
    def request(method, url, token="", data=None, content_type="application/json", timeout=600):
        calls.append({"method": method, "url": url, "token": token, "type": content_type,
                      "body": data.decode() if data and content_type != "application/octet-stream" else len(data or b"")})
        if url.endswith("/token"):
            return {"access_token": "tok"}
        if url.endswith("/edits"):
            return {"id": "edit%d" % sum(1 for c in calls if c["url"].endswith("/edits"))}
        if "/bundles" in url:
            if used:
                raise p.PlayError(403, '{"error": {"message": "Version code 600400 has already been used."}}')
            return {"versionCode": 4242}
        if url.endswith(":commit") and draft_app and not state["failed"]:
            state["failed"] = True
            raise p.PlayError(400, '{"error": {"message": "Only releases with status draft may be created on draft app."}}')
        return {}
    return request
ACCOUNT = {"client_email": "ci@xoria.iam.gserviceaccount.com", "private_key": "KEY", "private_key_id": "k1"}
sign = lambda key, data: b"sig:" + key.encode()
`;

test('the token request is a JWT for the androidpublisher scope', () => {
  const r = py(`${FAKE}
jwt = p.make_jwt(ACCOUNT, 1000, sign)
import base64
parts = jwt.split(".")
dec = lambda s: base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))
print(json.dumps({"header": json.loads(dec(parts[0])), "claims": json.loads(dec(parts[1])), "sig": dec(parts[2]).decode()}))`);
  assert.deepEqual(r.header, { alg: 'RS256', typ: 'JWT', kid: 'k1' });
  assert.equal(r.claims.iss, 'ci@xoria.iam.gserviceaccount.com');
  assert.equal(r.claims.scope, 'https://www.googleapis.com/auth/androidpublisher');
  assert.equal(r.claims.aud, 'https://oauth2.googleapis.com/token');
  assert.equal(r.claims.exp - r.claims.iat, 3600);
  assert.equal(r.sig, 'sig:KEY');
});

test('openssl signs with RS256 so the signature verifies with the public key', () => {
  const dir = mkdtempSync(join(tmpdir(), 'play-'));
  const key = join(dir, 'key.pem');
  const pub = join(dir, 'pub.pem');
  execFileSync('openssl', ['genpkey', '-algorithm', 'RSA', '-pkeyopt', 'rsa_keygen_bits:2048', '-out', key], { stdio: 'ignore' });
  execFileSync('openssl', ['pkey', '-in', key, '-pubout', '-out', pub], { stdio: 'ignore' });
  const sig = join(dir, 'sig.bin');
  const msg = join(dir, 'msg.txt');
  writeFileSync(msg, 'header.claims');
  py(`import base64
s = p.openssl_sign(open(${JSON.stringify(key)}).read(), b"header.claims")
open(${JSON.stringify(sig)}, "wb").write(s)
print("{}")`);
  const ok = execFileSync('openssl', ['dgst', '-sha256', '-verify', pub, '-signature', sig, msg]).toString();
  assert.match(ok, /Verified OK/);
});

test('an upload is one edit: bundle, track release for testers, commit', () => {
  const r = py(`${FAKE}
code, status = p.upload(b"x" * 10, "internal", ACCOUNT, "0.1.0 (4242)", "New lands", fake(False), 1000, sign)
print(json.dumps({"code": code, "status": status, "calls": calls}))`);
  assert.equal(r.code, 4242);
  assert.equal(r.status, 'completed');
  const urls = r.calls.map((c) => `${c.method} ${c.url.replace(/^https:\/\/[^/]+/, '')}`);
  assert.deepEqual(urls, [
    'POST /token',
    'POST /androidpublisher/v3/applications/dev.omniship.xoria/edits',
    'POST /upload/androidpublisher/v3/applications/dev.omniship.xoria/edits/edit1/bundles?uploadType=media',
    'PUT /androidpublisher/v3/applications/dev.omniship.xoria/edits/edit1/tracks/internal',
    'POST /androidpublisher/v3/applications/dev.omniship.xoria/edits/edit1:commit',
  ]);
  assert.equal(r.calls[2].type, 'application/octet-stream');
  assert.equal(r.calls[2].body, 10);
  assert.ok(r.calls.slice(1).every((c) => c.token === 'tok'));
  const track = JSON.parse(r.calls[3].body);
  assert.deepEqual(track, {
    track: 'internal',
    releases: [{ versionCodes: ['4242'], status: 'completed', name: '0.1.0 (4242)',
      releaseNotes: [{ language: 'en-US', text: 'New lands' }] }],
  });
});

test('a draft app gets the bundle again as a draft release in a fresh edit', () => {
  const r = py(`${FAKE}
code, status = p.upload(b"x", "internal", ACCOUNT, "", "", fake(True), 1000, sign)
print(json.dumps({"code": code, "status": status, "calls": calls}))`);
  assert.equal(r.status, 'draft');
  const tracks = r.calls.filter((c) => c.method === 'PUT').map((c) => JSON.parse(c.body).releases[0].status);
  assert.deepEqual(tracks, ['completed', 'draft']);
  assert.ok(r.calls.some((c) => c.url.includes('/edits/edit2/bundles')), 'second edit uploads the bundle again');
  assert.ok(r.calls.at(-1).url.endsWith('edit2:commit'));
});

test('any other Play error stops the upload without a second try', () => {
  const r = py(`${FAKE}
def denied(method, url, token="", data=None, content_type="", timeout=600):
    calls.append(url)
    if url.endswith("/token"):
        return {"access_token": "tok"}
    raise p.PlayError(403, "The caller does not have permission")
try:
    p.upload(b"x", "internal", ACCOUNT, request=denied, now=1000, sign=sign)
    print(json.dumps({"raised": False}))
except p.PlayError as e:
    print(json.dumps({"raised": True, "status": e.status, "calls": len(calls)}))`);
  assert.deepEqual(r, { raised: true, status: 403, calls: 2 });
});

test('a key without its parts or an unknown track is refused with a clear message', () => {
  const r = py(`
out = {}
for raw in ['not json', '{"client_email": "a@b"}']:
    try:
        p.load_account(raw)
    except SystemExit as e:
        out[raw] = str(e)
try:
    p.upload(b"x", "nightly", {"client_email": "a", "private_key": "b"})
except SystemExit as e:
    out["track"] = str(e)
print(json.dumps(out))`);
  assert.match(r['not json'], /is not JSON/);
  assert.match(r['{"client_email": "a@b"}'], /has no private_key/);
  assert.match(r.track, /unknown track 'nightly'/);
});

test('release names and notes are cut to what Google Play accepts', () => {
  const r = py(`print(json.dumps(p.track_release(7, "completed", "n" * 80, "w" * 900)))`);
  assert.equal(r.name.length, 50);
  assert.equal(r.releaseNotes[0].text.length, 500);
  assert.deepEqual(r.versionCodes, ['7']);
});

test('the script reads the key only from its environment variable', () => {
  const src = readFileSync(join(TOOLS, 'play_upload.py'), 'utf8');
  assert.ok(src.includes('os.environ.get("PLAY_SERVICE_ACCOUNT_JSON"'));
  assert.ok(!/print\([^)]*private_key/.test(src), 'never prints the key');
});

test('a commit uploaded before is skipped, not a failure', () => {
  const r = py(`${FAKE}
code, status = p.upload(b"aab", "internal", ACCOUNT, request=fake(False, used=True), now=1000, sign=sign)
print(json.dumps({"code": code, "status": status, "commits": sum(1 for c in calls if c["url"].endswith(":commit"))}))`);
  assert.equal(r.status, 'already');
  assert.equal(r.code, null);
  assert.equal(r.commits, 0, 'nothing is committed');
});

test('other upload errors still fail the job', () => {
  const r = py(`${FAKE}
def bad(method, url, token="", data=None, content_type="", timeout=600):
    if url.endswith("/token"):
        return {"access_token": "tok"}
    if url.endswith("/edits"):
        return {"id": "e1"}
    raise p.PlayError(403, '{"error": {"message": "The caller does not have permission"}}')
try:
    p.upload(b"aab", "internal", ACCOUNT, request=bad, now=1000, sign=sign)
    print(json.dumps({"raised": False}))
except p.PlayError:
    print(json.dumps({"raised": True}))`);
  assert.equal(r.raised, true);
});
