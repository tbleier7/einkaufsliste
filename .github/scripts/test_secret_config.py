import unittest
from unittest.mock import patch

import secret_distribution as distribution

from write_build_config import build_defines


class BuildTests(unittest.TestCase):
    def test_build_only_receives_app_values(self):
        app = dict(SUPABASE_URL="url", SUPABASE_ANON_KEY="anon",
                   APP_EMAIL="login", APP_PASSWORD="password")
        for mode, environment in (("test", "dev"), ("release", "prd")):
            source = dict(app, SUPABASE_ACCESS_TOKEN="private", KEY_PASSWORD="private")
            self.assertEqual(build_defines(source, mode), dict(app, APP_ENV=environment))

    def test_consumers_have_disjoint_privileges(self):
        from secret_distribution import github_keys, source_keys
        self.assertEqual(set(github_keys("dev")), {
            "SUPABASE_URL", "SUPABASE_ANON_KEY", "APP_EMAIL", "APP_PASSWORD",
            "GOOGLE_SERVICES_JSON_BASE64"})
        self.assertEqual(set(github_keys("prd")) - set(github_keys("dev")), {
            "KEYSTORE_BASE64", "KEYSTORE_PASSWORD", "KEY_ALIAS", "KEY_PASSWORD",
            "FIREBASE_APP_ID", "FIREBASE_SERVICE_ACCOUNT_KEY"})
        self.assertNotIn("SUPABASE_ACCESS_TOKEN", source_keys("prd"))
        self.assertIn("SUPABASE_ACCESS_TOKEN", source_keys("dev"))

    def test_account_collision_blocks_writes(self):
        same = {"APP_EMAIL": "test@example.invalid"}
        with patch.object(distribution, "read_config", return_value=same), \
                patch.object(distribution, "sync_github") as github, \
                patch.object(distribution, "edge_request") as edge:
            with self.assertRaisesRegex(RuntimeError, "accounts"):
                distribution.run("sync")
            github.assert_not_called()
            edge.assert_not_called()

    def test_github_values_go_only_to_stdin(self):
        values = {key: "private" for key in distribution.source_keys("dev")}
        with patch.object(distribution, "command") as command:
            distribution.sync_github("dev", values)
        self.assertEqual(command.call_count, 5)
        for call in command.call_args_list:
            self.assertNotIn("private", call.args)
            self.assertNotIn("SUPABASE_ACCESS_TOKEN", call.args)
            self.assertEqual(call.kwargs["data"], b"private")

    def test_only_changed_edge_settings_are_sent(self):
        import hashlib
        prd = dict.fromkeys(distribution.source_keys("prd"), "a")
        digest = hashlib.sha256(b"a").hexdigest()
        current = dict.fromkeys(distribution.EDGE, digest)
        current["OTHER"] = digest
        with patch.object(distribution, "edge_request", return_value=current):
            dev = {"SUPABASE_ACCESS_TOKEN": "private"}
            self.assertEqual(distribution.edge_changes(dev, prd), [])
            prd["MARKET_SORT_AI_MODEL"] = "b"
            self.assertEqual(distribution.edge_changes(dev, prd),
                             [{"name": "MARKET_SORT_AI_MODEL", "value": "b"}])

    def test_no_privileged_key_can_be_added_to_a_github_group(self):
        with patch.dict(distribution.GROUPS, android=["SUPABASE_ACCESS_TOKEN"]):
            with self.assertRaisesRegex(RuntimeError, "privileged"):
                distribution.github_keys("dev")
