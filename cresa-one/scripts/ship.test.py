#!/usr/bin/env python3
"""Offline regression tests for the ship wrapper and metadata/OG helpers."""
import base64
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

SCRIPTS = Path(__file__).resolve().parent
MOCK = r"""
import json, os, sys
from pathlib import Path
from urllib.parse import urlsplit
root = Path(os.environ["SHIP_TEST_ROOT"])
state = json.loads((root / "state.json").read_text())
args = sys.argv[1:]
event = {}
def persist():
    (root / "state.json").write_text(json.dumps(state))
    with (root / "events.jsonl").open("a") as out:
        out.write(json.dumps(event) + "\n")
def flag(name, default=""):
    return args[args.index(name) + 1] if name in args else default
if Path(sys.argv[0]).name == "publish.py":
    if "--check-slug" in args:
        event = {"kind":"check-slug"}
        persist()
        print('{"available":true}')
        sys.exit(0)
    if "--rename-to" in args:
        state["slug"] = flag("--rename-to")
        event = {"kind":"rename"}
        persist()
        sys.exit(0)
    target = Path(args[0])
    files = [p.relative_to(target).as_posix() for p in target.rglob("*") if p.is_file()]
    event = {"kind":"upload","mode":state["mode"],"files":files,"args":args[1:]}
    # The first finalize of a public Site auto-lists it, like the real API.
    if not state.get("published") and state.get("auto_list") and state["mode"] == "anyone_with_link":
        state["listed"] = True
    state["exists"] = True
    state["published"] = True
    state["html"] = (target / "index.html").read_text()
    state["title"] = flag("--title")
    state["description"] = flag("--description")
    state["tags"] = json.loads(flag("--tags", json.dumps(state.get("tags", []))))
    if state.get("ignore_tags"): state["tags"] = ["stale"]
    persist()
    sys.exit(0)

method = flag("--request", flag("-X", "GET"))
url = next(a for a in args if a.startswith("https://"))
path = urlsplit(url).path
output = flag("--output", flag("-o"))
write = flag("--write-out", flag("-w"))
raw = flag("--data-binary", "{}")
body = json.loads(Path(raw[1:]).read_text()) if raw.startswith("@") else json.loads(raw)
assert not any("csk_" in a for a in args), "key leaked through curl argv"
event = {"kind":"api","method":method,"path":path}
status, result = 200, {}
if state.get("fail_path") == path and state.get("fail_method", method) == method:
    status, result = state.get("fail_status", 503), {"error":"fixture_failure"}
elif urlsplit(url).hostname != "cresa.one":
    result = state.get("html", "")
elif path == "/api/v1/profile/sites":
    if method == "POST": state["listed"] = True
    result = {"sites":[{"slug":state.get("slug","demo-site")}] if state.get("listed") else []}
elif path.startswith("/api/v1/profile/sites/"):
    if state.get("listed"):
        if not state.get("ignore_unlist"): state["listed"] = False
    else:
        status = 404
elif path == "/api/v1/publish":
    state["exists"] = True
    state["reserved"] = True
    result = {"slug":body["slug"],"status":"pending","isLive":False}
elif path.endswith("/access"):
    if method == "PATCH" and not state.get("ignore_access"):
        state["mode"] = body["mode"]
    result = {"access":{"mode":state["mode"]}}
elif path.endswith("/metadata"):
    if "password" in body and not state.get("ignore_access"): state["mode"] = "password"
    if "viewer" in body: state.pop("viewer_og",None)
    result = {"passwordProtected":True}
elif path.startswith("/api/v1/publish/"):
    if not state["exists"]:
        status, result = 404, {"error":"not_found"}
    else:
        result = {
            "slug":state.get("slug","demo-site"),"status":"published" if state.get("published") else "pending",
            "siteUrl":"https://demo-site.cresa.one/","expiresAt":state.get("expiry"),
            "viewer":{"title":state.get("title"),"description":state.get("description"),"ogImagePath":state.get("viewer_og")},
            "tags":state.get("tags",[]),"manifest":[]
        }
else:
    raise AssertionError("unhandled request: " + method + " " + path)
persist()
text = result if isinstance(result, str) else json.dumps(result)
if output: Path(output).write_text(text)
else: print(text)
if write: print(write.replace("%{http_code}", str(status)).replace("%{content_type}", "text/html"), end="")
"""


class ShipTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.bundle = self.root / "bundle"
        shutil.copytree(SCRIPTS.parent, self.bundle, ignore=shutil.ignore_patterns("__pycache__"))
        self.site = self.root / "site"
        self.site.mkdir()
        self.source = '<!doctype html><html><head><meta charset="utf-8"><title>Old</title></head><body>Secret body</body></html>'
        (self.site / "index.html").write_text(self.source)
        self.bin = self.root / "bin"
        self.bin.mkdir()
        for path in [self.bin / "curl", self.bundle / "scripts/publish.py"]:
            path.write_text("#!" + sys.executable + "\n" + MOCK)
            path.chmod(0o755)
        (self.bundle / "scripts/publish.sh").write_text('#!/bin/bash\nexec python3 "$(dirname "$0")/publish.py" "$@"\n')
        self.state = {"exists":False,"mode":"anyone_with_link","listed":False}
        self.env = {**os.environ, "PATH":str(self.bin)+os.pathsep+os.environ["PATH"],
                    "SHIP_TEST_ROOT":str(self.root), "CRESAONE_API_KEY":"csk_offline_fixture",
                    "CRESAONE_SITE_PASSWORD":"fixture-password"}
        self.env.pop("CRESAONE_DRIVE_TOKEN", None)
        self.registry = self.root / "home/anonymous-sites.json"
        self.env["CRESAONE_ANON_REGISTRY"] = str(self.registry)

    def write_registry(self, **sites):
        self.registry.parent.mkdir(parents=True, exist_ok=True)
        self.registry.write_text(json.dumps({"version": 1, "sites": sites}))

    def run_ship(self, *extra, expected=0):
        (self.root / "state.json").write_text(json.dumps(self.state))
        result = subprocess.run(["bash", str(self.bundle / "scripts/ship.sh"), str(self.site),
            "--slug","demo-site","--title","Demo","--description","A safe description for the offline regression fixture.",
            "--no-og","--out",str(self.root / "output"),*extra],
            cwd=self.root, env=self.env, text=True, capture_output=True)
        self.assertEqual(result.returncode, expected, result.stderr)
        self.assertNotIn("csk_offline_fixture", result.stdout + result.stderr)
        self.state = json.loads((self.root / "state.json").read_text())
        self.events = [json.loads(line) for line in (self.root / "events.jsonl").read_text().splitlines()] if (self.root / "events.jsonl").exists() else []
        return result

    def test_system_and_path_bash_dry_run_writes_all_deliverables(self):
        card = self.root / "card.png"
        import struct
        import zlib
        def chunk(name, data):
            return struct.pack(">I", len(data)) + name + data + struct.pack(">I", zlib.crc32(name + data))
        card.write_bytes(bytes.fromhex("89504e470d0a1a0a")
                         + chunk(b"IHDR", struct.pack(">IIBBBBB", 1200, 630, 8, 0, 0, 0, 0))
                         + chunk(b"IDAT", zlib.compress(bytes(1201 * 630))) + chunk(b"IEND", b""))
        for index, shell in enumerate(sorted({"/bin/bash", shutil.which("bash") or "/bin/bash"})):
            if not Path(shell).exists():
                continue
            with self.subTest(shell=shell):
                for name in ("ship", "publish", "drive", "site-health"):
                    script = SCRIPTS / (name + ".sh")
                    subprocess.run([shell, "-n", script], check=True)
                    subprocess.run([shell, script, "--help"], capture_output=True, check=True, env=self.env)
                out = self.root / f"dry-{index}"
                result = subprocess.run([shell, SCRIPTS / "ship.sh", self.site, "--dry-run",
                    "--slug", "demo-site", "--title", "Demo", "--description",
                    "A safe description for the offline regression fixture.", "--og", card,
                    "--out", out], capture_output=True, text=True, env=self.env, cwd=self.root)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertTrue(json.loads((out / "ship-report.json").read_text())["dryRun"])
                self.assertIn("Secret body", (out / "index.html").read_text())
                self.assertEqual((out / "og.png").read_bytes(), card.read_bytes())

    def test_publish_is_told_to_require_auth(self):
        self.run_ship()
        upload = next(e for e in self.events if e["kind"] == "upload")
        self.assertIn("--require-auth", upload["args"])

    def test_warns_about_live_anonymous_copy_of_same_page(self):
        stripped = subprocess.run(["sed", "/<!-- cresa-one:meta:start -->/,/<!-- cresa-one:meta:end -->/d",
                                   str(self.site / "index.html")], capture_output=True, check=True).stdout
        import hashlib
        self.write_registry(**{
            "rapid-oasis-l5g0": {"siteUrl": "https://rapid-oasis-l5g0.cresa.one", "claimToken": "tok",
                                 "expiresAt": "2999-01-01T00:00:00.000Z", "title": "Something else",
                                 "pageFingerprint": hashlib.sha256(stripped).hexdigest()},
            "old-copy-a1b2": {"siteUrl": "https://old-copy-a1b2.cresa.one", "claimToken": "tok",
                              "expiresAt": "2000-01-01T00:00:00.000Z", "title": "Demo"},
            "demo-site": {"siteUrl": "https://demo-site.cresa.one", "claimToken": "tok", "title": "Demo"},
        })
        result = self.run_ship()
        report = json.loads(result.stdout)
        self.assertEqual([c["slug"] for c in report["anonymousCopies"]], ["rapid-oasis-l5g0"])
        self.assertEqual(report["anonymousCopies"][0]["matchedBy"], ["page content"])
        self.assertIn("account-less copy of this page is live at https://rapid-oasis-l5g0.cresa.one", result.stderr)
        self.assertIn("Share only the account Site at https://demo-site.cresa.one/", result.stderr)
        self.assertIn("publish.sh --claim rapid-oasis-l5g0", result.stderr)
        self.assertIn("ship_result.anonymous_copies=https://rapid-oasis-l5g0.cresa.one", result.stderr)
        self.assertNotIn("tok", result.stdout + result.stderr, "claim secrets must not be printed")

    def test_title_match_without_token_says_let_it_expire(self):
        self.write_registry(**{"bright-anchor-a1b2": {"siteUrl": "https://bright-anchor-a1b2.cresa.one",
                                                       "expiresAt": "2999-01-01T00:00:00.000Z", "title": "demo"}})
        result = self.run_ship("--dry-run")
        self.assertEqual(json.loads(result.stdout)["anonymousCopies"][0]["matchedBy"], ["title"])
        self.assertIn("no saved claim token; let it expire", result.stderr)

    def test_no_registry_means_no_warning(self):
        result = self.run_ship()
        self.assertEqual(json.loads(result.stdout)["anonymousCopies"], [])
        self.assertNotIn("account-less copy", result.stderr)

    EMAIL_PAGE = ('<!doctype html><html><head><meta charset="utf-8"><title>Contact</title>'
                  '<script>var s="js@example.com";</script><style>/* css@example.com */</style></head><body>'
                  '<p>Write to ops@example.com or <a href="mailto:Sales@Example.co.uk?subject=Hi">sales</a>.</p>'
                  "<a href='MAILTO:x@example.org'>x</a><input value=\"form@example.com\">"
                  '<!-- note@example.com --><p>done&#64;example.com</p></body></html>')

    def test_email_safe_encodes_text_and_mailto_only(self):
        (self.site / "index.html").write_text(self.EMAIL_PAGE)
        (self.site / "team").mkdir()
        (self.site / "team/index.html").write_text("<p>team@example.com</p>")
        (self.site / "plain.html").write_text("<p>No addresses here.</p>")
        result = self.run_ship("--dry-run")
        report = json.loads(result.stdout)
        self.assertEqual(report["emailSafe"], {"enabled": True, "encoded": 4, "files": ["index.html", "team/index.html"]})
        out = (self.root / "output/index.html").read_text()
        self.assertIn("ops&#64;example.com", out)
        self.assertIn('href="&#109;ailto:Sales&#64;Example.co.uk?subject=Hi"', out)
        self.assertIn("href='&#109;ailto:x&#64;example.org'", out)
        for kept in ['var s="js@example.com"', "/* css@example.com */", 'value="form@example.com"',
                     "<!-- note@example.com -->", "done&#64;example.com"]:
            self.assertIn(kept, out)
        self.assertNotIn("&amp;#64;", out)
        self.assertEqual((self.root / "output/team/index.html").read_text(), "<p>team&#64;example.com</p>")
        self.assertFalse((self.root / "output/plain.html").exists())
        self.assertEqual((self.site / "team/index.html").read_text(), "<p>team@example.com</p>", "source is never edited")
        self.assertIn("email-safe: encoded 4 address(es)", result.stderr)

    def test_email_safe_is_idempotent(self):
        (self.site / "index.html").write_text(self.EMAIL_PAGE)
        self.run_ship("--dry-run")
        once = (self.root / "output/index.html").read_text()
        (self.site / "index.html").write_text(once)
        report = json.loads(self.run_ship("--dry-run").stdout)
        self.assertEqual(report["emailSafe"]["encoded"], 0)
        self.assertEqual((self.root / "output/index.html").read_text(), once)

    def test_no_email_safe_leaves_addresses(self):
        (self.site / "index.html").write_text(self.EMAIL_PAGE)
        result = self.run_ship("--no-email-safe")
        report = json.loads(result.stdout)
        self.assertEqual(report["emailSafe"], {"enabled": False, "encoded": 0, "files": []})
        self.assertIn("Write to ops@example.com", (self.root / "output/index.html").read_text())
        self.assertIn("ship_result.email_safe=0", result.stderr)

    def test_dry_run_is_offline_even_with_key_and_rename(self):
        result = self.run_ship("--dry-run","--rename-from","old-site")
        self.assertTrue(json.loads(result.stdout)["dryRun"])
        self.assertEqual(self.events, [])
        self.assertEqual((self.site / "index.html").read_text(), self.source)

    def test_new_password_site_gated_before_upload(self):
        self.run_ship("--access","password")
        upload = next(e for e in self.events if e["kind"] == "upload")
        self.assertEqual(upload["mode"], "password")
        self.assertNotIn("--create",upload["args"])
        self.assertIn("--no-verify",upload["args"])
        self.assertTrue(self.state["reserved"])

    def test_new_restricted_site_gated_before_upload(self):
        self.run_ship("--access","restricted","--allow-emails","viewer@example.com")
        self.assertEqual(next(e for e in self.events if e["kind"]=="upload")["mode"], "restricted")

    def test_failed_access_prevents_upload(self):
        self.state.update(fail_path="/api/v1/publish/demo-site/access",fail_method="PATCH")
        self.run_ship("--access","restricted","--allow-emails","viewer@example.com",expected=1)
        self.assertFalse(any(e["kind"]=="upload" for e in self.events))

    def test_unpersisted_access_prevents_upload(self):
        self.state["ignore_access"] = True
        self.run_ship("--access","password",expected=1)
        self.assertFalse(any(e["kind"]=="upload" for e in self.events))

    def test_failed_owner_lookup_does_not_create(self):
        self.state.update(fail_path="/api/v1/publish/demo-site",fail_method="GET")
        self.run_ship(expected=1)
        self.assertFalse(any(e["kind"] in {"upload","check-slug"} for e in self.events))

    def test_profile_delete_failure_prevents_upload(self):
        self.state.update(exists=True,listed=True,fail_path="/api/v1/profile/sites/demo-site",fail_method="DELETE")
        self.run_ship(expected=1)
        self.assertFalse(any(e["kind"]=="upload" for e in self.events))

    def test_new_public_site_is_unlisted_after_first_finalize_auto_lists_it(self):
        self.state.update(auto_list=True)
        result = self.run_ship("--unlist")
        report = json.loads(result.stdout)
        self.assertEqual(report["failures"], [])
        self.assertFalse(report["listedOnProfile"])
        self.assertFalse(self.state["listed"])

    def test_false_unlist_is_reported_as_failure(self):
        self.state.update(exists=True,listed=True,ignore_unlist=True)
        result = self.run_ship(expected=2)
        self.assertIn("Site remains listed on profile", json.loads(result.stdout)["failures"])

    def test_explicit_empty_tags_clear_old_tags(self):
        self.state.update(exists=True,tags=["old"])
        result = self.run_ship("--tags","[]")
        self.assertEqual(json.loads(result.stdout)["tags"], [])

    def test_explicit_tags_follow_api_normalization(self):
        report = json.loads(self.run_ship("--tags",'[" Client Work ","R&D","client work",""]').stdout)
        self.assertEqual(report["tags"], ["client work","r&d"])

    def test_no_og_clears_existing_viewer_image(self):
        self.state.update(exists=True,viewer_og="/og.png")
        (self.site/"og.png").write_bytes(b"not used with --no-og")
        self.run_ship()
        self.assertNotIn("viewer_og",self.state)
        self.assertNotIn("og.png",next(e for e in self.events if e["kind"]=="upload")["files"])

    def test_tag_mismatch_is_failure(self):
        self.state.update(exists=True,ignore_tags=True)
        result = self.run_ship("--tags",'["new"]',expected=2)
        self.assertIn("Site tags not stored",json.loads(result.stdout)["failures"])

    def test_expiry_is_preserved_in_report(self):
        self.state.update(exists=True,expiry="2030-01-01T00:00:00.000Z")
        report = json.loads(self.run_ship().stdout)
        self.assertEqual(report["persistence"], "expires_at")
        self.assertEqual(report["expiresAt"], self.state["expiry"])

    def test_source_credentials_never_enter_upload(self):
        (self.site/"cresaone_credentials.txt").write_text("csk_do_not_upload")
        (self.site/".env").write_text("fixture")
        (self.site/".git").mkdir()
        (self.site/".git/config").write_text("fixture")
        self.run_ship()
        files = next(e for e in self.events if e["kind"]=="upload")["files"]
        self.assertEqual(files, ["index.html"])

    def test_site_data_manifest_ships_and_local_state_stays(self):
        (self.site/".cresaone").mkdir()
        (self.site/".cresaone/data.json").write_text('{"version":1,"collections":{}}')
        (self.site/".cresaone/state.json").write_text('{"publishes":{"demo-site":{"claimToken":"secret"}}}')
        (self.site/"nested/.cresaone").mkdir(parents=True)
        (self.site/"nested/.cresaone/data.json").write_text("{}")
        self.run_ship()
        files = next(e for e in self.events if e["kind"]=="upload")["files"]
        self.assertIn(".cresaone/data.json", files)
        self.assertNotIn(".cresaone/state.json", files)
        self.assertFalse([f for f in files if f.startswith("nested/")])

    def test_cresaone_folder_without_manifest_stays_local(self):
        (self.site/".cresaone").mkdir()
        (self.site/".cresaone/state.json").write_text('{"publishes":{}}')
        self.run_ship()
        files = next(e for e in self.events if e["kind"]=="upload")["files"]
        self.assertEqual(files, ["index.html"])

    def test_invalid_tags_fail_before_network(self):
        self.run_ship("--tags",'[1]',expected=1)
        self.assertEqual(self.events, [])

    def test_symlinks_fail_before_network(self):
        (self.site/"linked.html").symlink_to(self.site/"index.html")
        self.run_ship(expected=1)
        self.assertEqual(self.events, [])

    def test_base64_credentials_are_decoded(self):
        self.env["CRESAONE_API_KEY"] = base64.b64encode(b"csk_offline_fixture").decode()
        self.run_ship()

    def test_existing_protected_site_keeps_access(self):
        self.state.update(exists=True,mode="restricted")
        self.run_ship()
        upload = next(e for e in self.events if e["kind"]=="upload")
        self.assertEqual(upload["mode"],"restricted")
        self.assertIn("--no-verify",upload["args"])

    def test_existing_lead_capture_site_keeps_access(self):
        self.state.update(exists=True,mode="lead")
        report = json.loads(self.run_ship().stdout)
        upload = next(e for e in self.events if e["kind"]=="upload")
        self.assertEqual(upload["mode"],"lead")
        self.assertIn("--no-verify",upload["args"])
        self.assertFalse(any(e.get("method")=="PATCH" and e["path"].endswith("/access") for e in self.events))
        self.assertEqual(report["access"],"lead")

    def test_lead_capture_site_cannot_be_listed(self):
        self.state.update(exists=True,mode="lead")
        self.run_ship("--list",expected=1)
        self.assertFalse(any(e["kind"]=="upload" for e in self.events))

    def test_help_succeeds(self):
        result = subprocess.run(["bash",str(self.bundle/"scripts/ship.sh"),"--help"],capture_output=True,text=True)
        self.assertEqual(result.returncode,0)


class MetadataTests(unittest.TestCase):
    def inject(self, source, *extra):
        with tempfile.TemporaryDirectory() as tmp:
            page = Path(tmp)/"index.html"
            page.write_text(source)
            result = subprocess.run([sys.executable,str(SCRIPTS/"inject-meta.py"),"--html",str(page),
                "--url","https://demo-site.cresa.one/","--title","Demo & Test",
                "--description",'Safe </script><script>alert("x")</script> description',
                *extra],capture_output=True,text=True)
            self.assertEqual(result.returncode,0,result.stderr)
            return page.read_text()

    def test_repeated_injection_is_identical(self):
        source = '<html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Old</title></head><body>Body</body></html>'
        first = self.inject(source,"--theme-color","#111111")
        self.assertEqual(self.inject(first,"--theme-color","#111111"), first)

    def test_unquoted_and_spaced_attributes_are_replaced(self):
        page = self.inject('<head><meta name = description content="old"><meta property=og:title content="old"><link rel = canonical href="/old"></head>')
        self.assertNotIn('content="old"',page)
        self.assertNotIn('href="/old"',page)
        self.assertEqual(page.count('property="og:title"'),1)

    def test_script_and_comments_are_preserved(self):
        script = """<script>const demo = '<meta name="description" content="example"><title>sample</title>';</script>"""
        comment = '<!-- <meta name="description" content="example"> -->'
        page = self.inject("<head>"+script+comment+"</head>")
        self.assertIn(script,page)
        self.assertIn(comment,page)

    def test_existing_appearance_tags_stay(self):
        source = '<head><link rel=icon href="/favicon.ico"><meta name = theme-color content="#abcdef"></head>'
        page = self.inject(source,"--theme-color","#111111")
        self.assertIn('href="/favicon.ico"',page)
        self.assertIn('content="#abcdef"',page)
        self.assertNotIn('data:image/svg+xml',page)

    def test_private_to_public_removes_private_directives(self):
        page = self.inject(self.inject("<head></head>"),"--privacy","public")
        self.assertNotIn("no-referrer",page)
        self.assertNotIn("noindex",page)

    def test_json_ld_does_not_break_out(self):
        page = self.inject("<head></head>")
        self.assertNotIn('<script>alert("x")</script>',page)
        self.assertIn("Safe &lt;/script&gt;",page)


class CardTests(unittest.TestCase):
    def setUp(self):
        spec = importlib.util.spec_from_file_location("og_card", SCRIPTS/"og-card.py")
        self.card = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.card)

    def test_css_colors(self):
        self.assertEqual(self.card.parse_tokens("ink=oklch(0.95 0.01 110)")["ink"], "oklch(0.95 0.01 110)")

    def test_rejects_style_injection(self):
        with self.assertRaises(SystemExit): self.card.parse_tokens("ink=red}</style>")
        with self.assertRaises(SystemExit): self.card.parse_tokens("ink=url(https://example.com)")

    def test_substitutions_are_not_recursive(self):
        from argparse import Namespace
        args=Namespace(tokens="",art=None,font_file=None,name="{{HEADLINE}}",headline="<b>Example</b>",headline_muted="",footer="example.com")
        page=self.card.fill_template(args)
        self.assertIn('{{HEADLINE}}</div>',page)
        self.assertIn('&lt;b&gt;Example&lt;/b&gt;',page)


if __name__ == "__main__":
    unittest.main()
