"""python tools/notes/test_page.py"""
import unittest

from page import page

LOBBY = {
    "place": "hideout", "version": 3, "lost": 0,
    "lines": [
        "23:58:00 | owner | trip | is on this server",
        "23:59:10 | owner | trip | presses START",
        "23:59:40 | owner | trip | leaves for the raid",
        "23:59:50 | owner | trip | leaves for the raid, try 2",
    ],
}
RAID = {
    "place": "raid", "version": 3, "lost": 2,
    "lines": [
        "23:59:58 | owner | trip | is on this server",
        "00:00:20 | owner | raid | goes in, 2 things: bandage, knife",
        "00:01:00 | server | error | a | b is nil | 7 times, last 00:03:00",
        "00:01:10 | owner | wrong | at Station Square (1, 2, 3), 34:00 left, looks 90 degrees",
        "00:01:12 | owner | missing | rbxassetid://123456789012345",
    ],
}


class Page(unittest.TestCase):
    def test_all(self):
        text = page({"2027-01-02 23-58-00 hideout ab12": LOBBY, "2027-01-02 23-59-57 raid cd34": RAID}, 1)
        self.assertIn("2 servers, 1 people (owner). Marked with the key: 1. Different errors: 1", text)
        self.assertIn("| 00:59:10 | owner | 30 s | 18 s | 22 s | 2 |", text)  # past midnight, second try
        self.assertIn("**01:01:10, owner:** at Station Square", text)
        self.assertIn("- 10 s before: server, error: a | b is nil", text)
        self.assertIn("| error | raid, server | 7 | server | 01:01:00 | `a / b is nil` |", text)
        self.assertIn("2 lines had no room", text)

    def test_empty(self):
        self.assertIn("Nobody pressed the key.", page({}))


unittest.main()
