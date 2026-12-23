#!/usr/bin/env python3
"""Structural smoke tests for the reusable build workflow."""

from __future__ import annotations

import unittest
from pathlib import Path


REPOSITORY_ROOT = Path(__file__).resolve().parents[3]


class WorkflowSmokeTests(unittest.TestCase):
    def setUp(self) -> None:
        self.build_reusable = (
            REPOSITORY_ROOT / ".github" / "workflows" / "build_reusable.yml"
        ).read_text(encoding="utf-8")

    def test_built_product_is_named_sakina(self) -> None:
        self.assertIn("APP_NAME: Sakina", self.build_reusable)
        self.assertIn('"Release/$APP_NAME.app"', self.build_reusable)
        self.assertIn('"Release/$PROJECT_NAME.dmg"', self.build_reusable)
        self.assertIn('name: ${{ env.PROJECT_NAME }}.dmg', self.build_reusable)
        self.assertNotIn("Release/$PROJECT_NAME.app", self.build_reusable)
        self.assertNotIn("Release/$APP_NAME.dmg", self.build_reusable)


if __name__ == "__main__":
    unittest.main()
