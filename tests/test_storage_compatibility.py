from __future__ import annotations

import json
from pathlib import Path
import tempfile
import unittest

from chat_notepad.models import NotepadData, QuickCommandData, UiState, WindowRecord
from chat_notepad.storage import (
    load_notepad,
    load_quick_commands,
    read_json,
    save_notepad,
    save_quick_commands,
)


class NotepadCompatibilityTests(unittest.TestCase):
    def test_current_json_round_trip_keeps_the_power_shell_contract(self) -> None:
        source = {
            "session": "session-123",
            "title": "Compatibility",
            "goal": "Keep the JSON contract",
            "steps": [
                {"id": "a1b2c3", "text": "Parent", "status": "doing", "parent": "", "level": 3},
                {"id": "d4e5f6", "text": "Child", "status": "todo", "parent": "a1b2c3", "level": 2},
            ],
            "notes": "第一行\nSecond line",
            "updated": "2026-12-09T10:11:12",
        }

        data = NotepadData.from_mapping(source)
        encoded = data.to_dict(updated=source["updated"])

        self.assertEqual(encoded, source)
        self.assertEqual(set(encoded), {"session", "title", "goal", "steps", "notes", "updated"})

    def test_reader_normalizes_legacy_and_malformed_task_values(self) -> None:
        data = NotepadData.from_mapping(
            {
                "goal": "legacy file",
                "steps": [
                    {"id": "parent", "text": "Parent", "status": "doing", "level": 4},
                    {"id": "child", "text": "Child", "status": "unknown", "parent": "parent", "level": 9},
                    {"id": "orphan", "text": "Orphan", "parent": "later"},
                    {"id": "parent", "text": "Duplicate id", "parent": "parent"},
                    {"id": "empty", "text": "   "},
                    None,
                ],
            }
        )

        self.assertEqual([task.text for task in data.steps], ["Parent", "Child", "Orphan", "Duplicate id"])
        self.assertEqual(data.steps[0].level, 4)
        self.assertEqual(data.steps[1].status, "todo")
        self.assertEqual(data.steps[1].level, 4)
        self.assertEqual(data.steps[1].parent, "parent")
        self.assertEqual(data.steps[2].parent, "")
        self.assertEqual(data.steps[3].parent, "")
        self.assertNotEqual(data.steps[3].id, "parent")
        self.assertEqual(len({task.id for task in data.steps}), len(data.steps))

    def test_status_and_parent_matching_follow_power_shell_case_rules(self) -> None:
        data = NotepadData.from_mapping(
            {
                "steps": [
                    {"id": "Parent", "text": "Parent", "status": "DOING"},
                    {"id": "child", "text": "Child", "status": "Done", "parent": "parent"},
                    {"id": "PARENT", "text": "Duplicate"},
                ]
            }
        )

        self.assertEqual(data.steps[0].status, "doing")
        self.assertEqual(data.steps[1].status, "done")
        self.assertEqual(data.steps[1].parent, "parent")
        self.assertNotEqual(data.steps[2].id.casefold(), "parent")

    def test_bad_or_empty_json_reads_as_empty_data(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "notepad.json"
            self.assertEqual(load_notepad(path), NotepadData())
            path.write_text("{broken", encoding="utf-8")
            self.assertEqual(load_notepad(path), NotepadData())
            self.assertIsNone(read_json(path))

    def test_save_writes_unicode_json_without_a_bom_and_updates_timestamp(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "sessions" / "session.json"
            data = NotepadData(goal="保持中文", notes="一二三")
            save_notepad(path, data)

            raw = path.read_bytes()
            self.assertFalse(raw.startswith(b"\xef\xbb\xbf"))
            persisted = json.loads(raw.decode("utf-8"))
            self.assertRegex(persisted["updated"], r"^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d$")
            self.assertEqual(load_notepad(path), data)

    def test_agent_context_round_trip_is_optional_and_backward_compatible(self) -> None:
        legacy = NotepadData.from_mapping({"goal": "legacy"})
        self.assertNotIn("binding", legacy.to_dict())

        enriched = NotepadData.from_mapping({
            "binding": {
                "host": "dsh", "conversationId": "thread-1", "agentId": "agent-1",
                "workspace": "D:/repo", "status": "bound",
            },
            "conversation": {"title": "Task", "currentRequest": "Implement", "lastTurnId": "turn-2"},
            "runtime": {"status": "tool", "activity": "Running tests", "tool": "exec", "updated": "now"},
        })

        encoded = enriched.to_dict()
        self.assertEqual(encoded["binding"]["conversationId"], "thread-1")
        self.assertEqual(encoded["conversation"]["currentRequest"], "Implement")
        self.assertEqual(encoded["runtime"]["tool"], "exec")


class AuxiliaryFormatCompatibilityTests(unittest.TestCase):
    def test_quick_command_defaults_and_field_names_match_existing_store(self) -> None:
        data = QuickCommandData.from_mapping(
            {
                "version": "1",
                "items": [
                    {"id": "abc123", "text": "echo hello", "uses": "2"},
                    {"id": "def456", "label": "  ", "text": "多行\n命令", "uses": "bad"},
                    {"text": ""},
                ],
            }
        )

        self.assertEqual(data.version, 1)
        self.assertEqual(len(data.items), 2)
        self.assertEqual(data.items[0].uses, 2)
        self.assertEqual(data.items[1].label, "多行\n命令")
        self.assertEqual(data.items[1].uses, 0)
        self.assertEqual(
            set(data.to_dict()["items"][0]),
            {"id", "label", "text", "uses", "lastUsed"},
        )

    def test_quick_command_save_load_and_atomic_replace(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "quickcommands.json"
            original = QuickCommandData.from_mapping(
                {"version": 1, "items": [{"id": "aabbcc", "label": "tag", "text": "cmd", "uses": 3}]}
            )
            save_quick_commands(path, original)
            replacement = QuickCommandData.from_mapping(
                {"version": 1, "items": [{"id": "ddeeff", "label": "new", "text": "新命令"}]}
            )
            save_quick_commands(path, replacement)

            self.assertEqual(load_quick_commands(path), replacement)
            self.assertEqual(list(Path(directory).glob("*.tmp")), [])

    def test_window_record_and_two_field_legacy_ui_state(self) -> None:
        record = WindowRecord.from_mapping(
            {"session": "s", "short": "a1b2c3d4", "data": "D:/data.json", "pid": "42", "title": "T", "ts": "now"}
        )
        self.assertEqual(record.pid, 42)
        self.assertEqual(record.to_dict()["short"], "a1b2c3d4")

        old = UiState.parse("120,240")
        self.assertEqual(old, UiState(x=120, y=240))
        current = UiState.parse("10,20,480,680,1,1.2")
        self.assertTrue(current.collapsed)
        self.assertEqual(current.serialize(), "10,20,480,680,1,1.2")


if __name__ == "__main__":
    unittest.main()
