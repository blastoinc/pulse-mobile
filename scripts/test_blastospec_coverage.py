"""Tests for blastospec_coverage.py. Run: python3 scripts/test_blastospec_coverage.py"""
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
import blastospec_coverage as coverage

REPO = Path(__file__).resolve().parent.parent
SCRIPT = REPO / "scripts" / "blastospec_coverage.py"


def found(source):
    return {(method + " " + path).strip() for method, path in coverage.blasto_routes(source)}


class BlastoRoutes(unittest.TestCase):
    def test_absolute_routes(self):
        cases = {
            '@GET("/reports")': "GET /reports",
            '@post("/api/reports")': "POST /api/reports",
            'if (action === "PUT /api/reports") {}': "PUT /api/reports",
            'if (action === "GET /device") {}': "GET /device",
            'if (path == "/api/reports") {}': "/api/reports",
            'if (path === "/reports") {}': "/reports",
            'if (url.pathname === "/reports") {}': "/reports",
            'return `/icons/${name}.svg` === path;': "/icons/${name}.svg",
            'const paths = ["/api/reports"];': "/api/reports",
        }
        for source, route in cases.items():
            with self.subTest(source):
                self.assertIn(route, found(source))

    def test_match_arms(self):
        source = 'match (path) { "/api/a" => one(), "/b" | "/c" => two(), _ => none() }'
        self.assertEqual(found(source), {"/api/a", "/b", "/c"})

    def test_prefixes(self):
        source = '''
            if (path.startsWith("/api/v1/files/")) {}
            if (action.startsWith("POST /api/totp/")) {}
            const file = action.stripPrefix("GET packages/");
            if (value.startsWith("https://") || value.startsWith("bearer ")) {}
        '''
        self.assertEqual(found(source), {"/api/v1/files/*", "POST /api/totp/*", "GET packages/*"})

    def test_relative_tables(self):
        self.assertEqual(found('if (key === "POST audit/:id/undo") {}'), {"POST audit/:id/undo"})
        self.assertEqual(found('if (rest === "invites/redeem" || rest === "") {}'), {"invites/redeem"})
        self.assertEqual(found('const row = record(rest.stripPrefix("billing/"), "products deals", "none");'), {"products", "deals"})
        self.assertEqual(found('const part = record(rest, "tenants", "extend status");'), {"tenants", "{}/extend", "{}/status"})

    def test_comments_and_assertions_are_not_routes(self):
        source = '''
            /// Answers "GET /api/comment".
            /* path === "/api/block" */
            const link = "https://example.test"; if (path === "/api/real") {}
test(command("route.resolve", ["GET", "/api/absent; still a string"]) ===
    "missing /api/absent");
test(route("GET /api/absent") === "missing");
if (path === "/api/after") {}
        '''
        self.assertEqual(found(source), {"/api/real", "/api/after"})

    def test_code_routes_skips_commented_out_routes(self):
        source = '''
            // if (path === "/api/retired") {}
            // "GET /api/retired-action"
            /* if (url.pathname === "/api/retired-block") {}
               "POST /api/retired-block-action" */
            if (path === "/api/live") {} // path === "/api/retired-trailing"
            if (action === "GET /api/live/:id") {}
        '''
        with tempfile.TemporaryDirectory() as directory:
            Path(directory, "routes.blasto").write_text(source, encoding="utf-8")
            self.assertEqual(coverage.code_routes(Path(directory)), {"/api/live": "routes.blasto", "GET /api/live/{}": "routes.blasto"})


class DartRoutes(unittest.TestCase):
    def found(self, source):
        return {(method + " " + path).strip() for method, path in coverage.dart_routes(source)}

    def test_client_calls(self):
        cases = {
            "_call('health');": {"GET /api/health"},
            '_call("health");': {"GET /api/health"},
            "_call('auth/logout', 'POST');": {"POST /api/auth/logout"},
            "_send('worksheets/$id/export', 'GET', null);": {"GET /api/worksheets/$id/export"},
            "_call(\n  'settings', data == null ? 'GET' : 'PATCH', data);": {"/api/settings"},
            "_call('runs/$id${stress ? \"/stress-test\" : \"\"}', stress ? 'POST' : 'GET');": {"/api/runs/$id", "/api/runs/$id/stress-test"},
            "final action = a ? 'setup' : b ? 'register' : 'login'; _call('auth/$action', 'POST', {});":
                {"POST /api/auth/setup", "POST /api/auth/register", "POST /api/auth/login"},
            "const path = '/api/auth/sso/login';": {"/api/auth/sso/login"},
            "// _call('retired');\n/* '/api/retired' */": set(),
        }
        for source, routes in cases.items():
            with self.subTest(source):
                self.assertEqual(self.found(source), routes)

    def test_wrappers_add_their_base(self):
        source = '''
            Future<Item> _item(String path, String method, [Json? data]) async =>
                Item.fromJson(object((await _call('items$path', method, data))['item']));
            Future<Item> create(Json data) => _item('', 'POST', data);
            Future<Item> update(String id, Json data) => _item('/$id', 'PATCH', data);
        '''
        self.assertEqual(self.found(source), {"POST /api/items", "PATCH /api/items/$id"})

    def test_repository_client_is_scanned(self):
        routes = coverage.code_routes(REPO)
        for route in ["GET /api/health", "POST /api/auth/register", "PATCH /api/opportunities/{}", "/api/research/runs/{}/stress-test", "GET /api/worksheets/{}/export"]:
            with self.subTest(route):
                self.assertEqual(routes.get(route), "lib/server.dart")
        self.assertEqual(routes.get("/api/auth/session"), "lib/core_sso.dart")


class Enforcement(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.write("CLAUDE.md", "Read spec/service.blastospec.")
        self.write("AGENTS.md", "Read spec/service.blastospec.")
        self.write(coverage.SETTINGS_FILE, (REPO / coverage.SETTINGS_FILE).read_text(encoding="utf-8"))
        self.spec("/api/listed")

    def write(self, name, text):
        file = self.root / name
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(text, encoding="utf-8")

    def spec(self, *paths):
        self.write("spec/service.blastospec", json.dumps({"endpoints": [{"method": "GET", "path": p} for p in paths]}))

    def check(self, **variables):
        env = {k: v for k, v in os.environ.items() if not k.startswith("BLASTOSPEC_") and k != "GITHUB_ACTIONS"}
        done = subprocess.run([sys.executable, str(SCRIPT), "--root", str(self.root)], env={**env, **variables}, capture_output=True, text=True)
        return done.returncode, done.stdout

    def test_repository_requires_coverage_and_spec(self):
        level = json.loads((REPO / coverage.SETTINGS_FILE).read_text(encoding="utf-8"))
        self.assertEqual((level["coverage_check"], level["require_spec"]), ("required", "required"))

    def test_listed_route_passes(self):
        self.write("blasto/routes.blasto", 'if (action === "GET /api/listed") {}')
        # The workflow passes unset repository variables as empty strings.
        self.assertEqual(self.check(BLASTOSPEC_COVERAGE_CHECK="", BLASTOSPEC_REQUIRE_SPEC="")[0], 0)

    def test_unlisted_routes_fail(self):
        for source in ['if (action === "GET /api/extra") {}', 'if (action === "GET /extra") {}', 'if (path.startsWith("/api/extra/")) {}',
                       'const part = record(rest, "extra", "none");']:
            with self.subTest(source):
                self.write("blasto/routes.blasto", source)
                code, output = self.check()
                self.assertEqual(code, 1, output)
                self.assertIn("extra", output)
                self.assertIn("(blasto/routes.blasto) is not listed", output)

    def test_unlisted_dart_calls_fail(self):
        for source in ["_call('extra');", "_call('listed/$extra', 'POST');", "const path = '/api/extra';"]:
            with self.subTest(source):
                self.write("lib/server.dart", source)
                code, output = self.check()
                self.assertEqual(code, 1, output)
                self.assertIn("(lib/server.dart) is not listed", output)
        self.write("lib/server.dart", "_call('listed');")
        self.assertEqual(self.check()[0], 0)

    def test_unlisted_command_fails(self):
        self.write("blasto/help.blasto", "const help = `\n  blasto extra\n`;")
        code, output = self.check()
        self.assertEqual(code, 1, output)
        self.assertIn("CLI command 'blasto extra'", output)

    def test_relative_route_needs_an_entry_under_a_mount(self):
        self.write("blasto/routes.blasto", 'if (path.startsWith("/api/admin/trust/")) {}')
        self.write("blasto/trust.blasto", 'if (key === "GET usage") {}')
        # The same path on a consumed service is not an entry for this one.
        self.spec("/api/admin/trust/audit", "/api/trust/usage")
        self.assertEqual(self.check()[0], 1)
        self.spec("/api/admin/trust/usage")
        self.assertEqual(self.check()[0], 0)

    def test_missing_spec_or_pointer_fails(self):
        self.write("AGENTS.md", "No pointer.")
        self.assertEqual(self.check()[0], 1)
        self.write("AGENTS.md", "Read spec/service.blastospec.")
        (self.root / "spec/service.blastospec").unlink()
        self.assertEqual(self.check()[0], 1)


if __name__ == "__main__":
    unittest.main()
