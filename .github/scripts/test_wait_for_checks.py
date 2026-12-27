"""Verify that distribution requires every test job to succeed."""

import unittest

from wait_for_checks import ready


class DistributionGateTest(unittest.TestCase):
    def setUp(self):
        self.jobs = [
            dict(name=name, status="completed", conclusion="success")
            for name in ("integration_test", "checks-0", "checks-1")
        ]

    def test_build_does_not_wait_for_itself(self):
        self.assertTrue(ready(self.jobs + [dict(name="build", status="in_progress")]))

    def test_missing_or_pending_job_blocks_upload(self):
        for job in self.jobs:
            others = [other for other in self.jobs if other != job]
            self.assertFalse(ready(others))
            self.assertFalse(ready(others + [dict(job, status="queued")]))

    def test_unsuccessful_job_stops_build(self):
        for conclusion in ("failure", "skipped", "cancelled", "timed_out", None):
            with self.assertRaises(SystemExit):
                ready([dict(self.jobs[0], conclusion=conclusion), *self.jobs[1:]])
