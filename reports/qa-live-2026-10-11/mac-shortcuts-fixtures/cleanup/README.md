# Mac Shortcuts cleanup — 2026-10-11

Cleanup complete. Deleted only these three explicitly authorized QA workflows through their native library context menu → Delete → exact-name confirmation:

| Name | UUID | Final state |
| --- | --- | --- |
| ReelDim QA Mac App Open Close 20261011 | DB49DEA8-9CA3-42C0-A49F-3D36BB098172 | Absent |
| ReelDim QA Mac Notification 20261011 | E4CFB99B-ADAA-47C1-B53F-AE3C818A8A37 | Absent |
| ReelDim QA Import 20261011 | 3B3603A0-4002-458B-953E-D134DD3B1798 | Absent |

The supported public `shortcuts list --show-identifiers` roster changed from 10 to 7. Parsed assertions verified that the after roster is exactly the before roster minus those three name/UUID pairs, with all three names and UUIDs absent. The seven originals were not opened for editing, modified or deleted. This verifies their preserved name/UUID roster; their private contents were not read.

Evidence: [before roster](before-shortcuts.txt), [after roster](after-shortcuts.txt), [machine comparison](roster-verification.json), [final native library](after-library.png). Exact-name native deletion sheets are archived as [App](app-delete-confirmation.png), [Notification](notification-delete-confirmation.png), and [original import](import-delete-confirmation.png), with corresponding JSON snapshots.

Before quitting, PID 73173 still matched its recorded start time **Sun Oct 11 18:59:35 2026** and executable `/System/Applications/Shortcuts.app/Contents/MacOS/Shortcuts`. `pgrep` and System Events both found exactly this one Shortcuts process. Sent the native Quit keyboard command only after verifying that PID. [Post-quit verification](quit-verification.json) confirms PID 73173 absent and no other/new Shortcuts process running. No process was killed or relaunched.

The never-run built-in brightness workflow (FC9EFFD0-FC5F-4E41-BA4F-890A51996AC1) had already been removed after its export. No owned QA workflow remains live. [ownership.json](ownership.json) records final ownership; it supersedes historical handback notes in the parent reports.

All nine signed exported artifacts remain archived, and their sizes/SHA-256 values were rechecked against the unchanged [fixture manifest](../manifest.json). Decoded fixtures and prior serializer/round-trip evidence are retained. No shortcut was run during cleanup. No production source, private Shortcuts DB, iPhone, simulator, browser, agent or TUI operation occurred. The user's existing TUI is left for the user to close.
