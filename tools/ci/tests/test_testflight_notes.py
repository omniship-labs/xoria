"""Tests for tools/ci/testflight_notes.py. Run: python3 -m unittest discover -s tools/ci/tests"""

import base64
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
import urllib.error

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import testflight_notes as tn  # noqa: E402


class FakeResponse(io.BytesIO):
    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False


class FakeApi:
    """Answers like App Store Connect: the build appears after `appear_after` lookups."""

    def __init__(self, appear_after=0, localizations=None, state="VALID", conflict=0):
        self.calls = []
        self.lookups = 0
        self.appear_after = appear_after
        self.localizations = localizations if localizations is not None else []
        self.state = state
        self.conflict = conflict

    def __call__(self, req, timeout=None):
        body = json.loads(req.data) if req.data else None
        path = req.full_url.replace(tn.API, "")
        self.calls.append((req.get_method(), path, body))
        assert req.headers["Authorization"] == "Bearer tok"
        if path.startswith("/v1/apps?"):
            return FakeResponse(json.dumps({"data": [{"id": "app1", "attributes": {"bundleId": "dev.x"}}]}).encode())
        if path.startswith("/v1/builds?"):
            self.lookups += 1
            found = self.lookups > self.appear_after
            data = [{"id": "b1", "attributes": {"processingState": self.state}}] if found else []
            return FakeResponse(json.dumps({"data": data}).encode())
        if path.endswith("/betaBuildLocalizations"):
            if self.conflict:
                self.conflict -= 1
                raise urllib.error.HTTPError(req.full_url, 409, "busy", {}, io.BytesIO(b"processing"))
            return FakeResponse(json.dumps({"data": self.localizations}).encode())
        return FakeResponse(b"{}")


class Clock:
    def __init__(self):
        self.now = 0

    def __call__(self):
        return self.now

    def sleep(self, s):
        self.now += s


class RunTests(unittest.TestCase):
    def run_with(self, api, wait=600, text="What's new\n\n- A."):
        clock = Clock()
        message = tn.run(tn.Client("tok", api), "dev.x", "506885", "IOS", text, wait,
                         poll=30, sleep=clock.sleep, clock=clock)
        return message, clock

    def test_creates_en_us_when_the_build_has_none(self):
        api = FakeApi()
        message, _ = self.run_with(api)
        method, path, body = api.calls[-1]
        self.assertEqual((method, path), ("POST", "/v1/betaBuildLocalizations"))
        self.assertEqual(body["data"]["attributes"], {"locale": "en-US", "whatsNew": "What's new\n\n- A."})
        self.assertEqual(body["data"]["relationships"]["build"]["data"]["id"], "b1")
        self.assertIn("506885 (IOS) in en-US", message)
        lookup = [p for m, p, _ in api.calls if p.startswith("/v1/builds?")][0]
        self.assertIn("filter%5Bversion%5D=506885", lookup)
        self.assertIn("filter%5BpreReleaseVersion.platform%5D=IOS", lookup)

    def test_updates_existing_languages(self):
        api = FakeApi(localizations=[{"id": "l1", "attributes": {"locale": "en-US"}},
                                     {"id": "l2", "attributes": {"locale": "en-GB"}}])
        message, _ = self.run_with(api)
        patches = [(p, b) for m, p, b in api.calls if m == "PATCH"]
        self.assertEqual([p for p, _ in patches], ["/v1/betaBuildLocalizations/l1", "/v1/betaBuildLocalizations/l2"])
        self.assertEqual(patches[0][1]["data"]["attributes"], {"whatsNew": "What's new\n\n- A."})
        self.assertIn("en-US, en-GB", message)
        self.assertFalse(any(m == "POST" for m, _, _ in api.calls))

    def test_waits_for_the_build(self):
        api = FakeApi(appear_after=3)
        _, clock = self.run_with(api)
        self.assertEqual(clock.now, 90)

    def test_retries_while_processing(self):
        api = FakeApi(conflict=2)
        _, clock = self.run_with(api)
        self.assertEqual(clock.now, 60)

    def test_gives_up_after_the_wait(self):
        with self.assertRaises(TimeoutError):
            self.run_with(FakeApi(appear_after=100), wait=120)

    def test_invalid_build(self):
        with self.assertRaises(RuntimeError):
            self.run_with(FakeApi(state="INVALID"))

    def test_trims_to_the_limit(self):
        api = FakeApi()
        self.run_with(api, text="x" * 5000)
        self.assertEqual(len(api.calls[-1][2]["data"]["attributes"]["whatsNew"]), tn.LIMIT)

    def test_unknown_app(self):
        def api(req, timeout=None):
            return FakeResponse(b'{"data": []}')
        with self.assertRaises(LookupError):
            tn.run(tn.Client("tok", api), "dev.x", "1", "IOS", "t", 0)


class TokenTests(unittest.TestCase):
    def test_der_to_raw(self):
        r = b"\x00" + b"\x81" * 32  # leading zero for a high bit
        s = b"\x01" * 31             # short integer is padded
        der = b"\x30" + bytes([4 + len(r) + len(s)]) + b"\x02" + bytes([len(r)]) + r + b"\x02" + bytes([len(s)]) + s
        raw = tn.der_to_raw(der)
        self.assertEqual(raw, b"\x81" * 32 + b"\x00" + b"\x01" * 31)
        with self.assertRaises(ValueError):
            tn.der_to_raw(b"\x31\x00")

    def test_token_claims(self):
        token = tn.make_token("KID", "ISS", "unused", now=1000,
                              sign=lambda data: b"\x30\x06\x02\x01\x01\x02\x01\x02")
        header, payload, sig = token.split(".")
        pad = lambda s: s + "=" * (-len(s) % 4)  # noqa: E731
        self.assertEqual(json.loads(base64.urlsafe_b64decode(pad(header))), {"alg": "ES256", "kid": "KID", "typ": "JWT"})
        self.assertEqual(json.loads(base64.urlsafe_b64decode(pad(payload))),
                         {"iss": "ISS", "iat": 1000, "exp": 2200, "aud": "appstoreconnect-v1"})
        self.assertEqual(len(base64.urlsafe_b64decode(pad(sig))), 64)

    @unittest.skipUnless(shutil.which("openssl"), "needs openssl")
    def test_signature_verifies_with_openssl(self):
        with tempfile.TemporaryDirectory() as d:
            key, p8, pub = (os.path.join(d, n) for n in ("k.pem", "k.p8", "pub.pem"))
            run = lambda *a: subprocess.run(a, check=True, capture_output=True)  # noqa: E731
            run("openssl", "ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", key)
            run("openssl", "pkcs8", "-topk8", "-nocrypt", "-in", key, "-out", p8)
            run("openssl", "ec", "-in", key, "-pubout", "-out", pub)
            header, payload, sig = tn.make_token("K", "I", p8).split(".")
            raw = base64.urlsafe_b64decode(sig + "=" * (-len(sig) % 4))

            def integer(b):
                b = b.lstrip(b"\x00") or b"\x00"
                if b[0] & 0x80:
                    b = b"\x00" + b
                return b"\x02" + bytes([len(b)]) + b
            body = integer(raw[:32]) + integer(raw[32:])
            with open(os.path.join(d, "sig"), "wb") as f:
                f.write(b"\x30" + bytes([len(body)]) + body)
            with open(os.path.join(d, "in"), "wb") as f:
                f.write(f"{header}.{payload}".encode())
            result = subprocess.run(["openssl", "dgst", "-sha256", "-verify", pub, "-signature",
                                     os.path.join(d, "sig"), os.path.join(d, "in")], capture_output=True)
            self.assertEqual(result.returncode, 0, result.stderr)


class MainTests(unittest.TestCase):
    def test_failure_is_a_warning_unless_strict(self):
        env = {k: v for k, v in os.environ.items() if not k.startswith("ASC_")}
        args = [sys.executable, tn.__file__, "--bundle-id", "x", "--build-number", "1",
                "--platform", "IOS", "--notes-file", "/no/such/file"]
        loose = subprocess.run(args, capture_output=True, text=True, env=env)
        self.assertEqual(loose.returncode, 0)
        self.assertIn("::warning::", loose.stdout)
        strict = subprocess.run(args + ["--strict"], capture_output=True, text=True, env=env)
        self.assertEqual(strict.returncode, 1)
        self.assertIn("::error::", strict.stdout)


if __name__ == "__main__":
    unittest.main()
