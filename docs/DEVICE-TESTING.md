# Physical iPhone acceptance checks

Run these on the intended iPhone 16 after an unsigned CI build succeeds and signing is configured on the Mac. Simulator and desktop inference tests cannot establish these behaviors.

- Airplane Mode: cold-launch the installed app; dictate Thai, English, and at least 30 real mixed-language samples. Verify no model download or network dependency. Compare names and numbers with the desktop OpenThai output.
- Record, stop, cancel while recording, cancel during recognition, and start again. Silence should produce no invented note. A cancelled result must not appear later.
- Record longer than 28 seconds and verify the joins. Confirm a five-minute recording stops and processes the captured speech.
- Translate in both directions, edit a transcript, and ensure its old translation is invalidated. Test a long note and cancellation during translation.
- Save and edit a note. Force-quit and relaunch; verify persistence. Delete selected notes and Undo. Deny a permission and confirm an actionable error without data loss.
- Enable the keyboard, deny Full Access, and verify ordinary keys and the globe key still work while dictation explains setup.
- Start a one-minute session in the app, switch to Notes or Messages, select Wispr Note, Dictate, Stop, and verify exactly one insertion and one saved record.
- Leave an unsaved draft in the main workspace before keyboard dictation. Verify that the draft is retained in Records before the keyboard's new transcript replaces the workspace.
- Complete two recordings in the same session. Confirm the microphone indicator remains visible and no text is generated between recordings.
- Hide/reopen the keyboard during processing or switch text fields. Confirm the result waits for explicit Insert instead of automatic insertion in a new field.
- Let the session expire while idle and while recording. Idle audio must stop. A recording at expiry should finish and make its result available; start a fresh session for another recording.
- End a session while recording and processing. The old job must not insert text later. Test a call, Bluetooth route change, low-memory warning, lock/unlock, and app termination; recover through a fresh session.
- Verify password and phone fields use the system keyboard. Apps may explicitly reject all custom keyboards.
- Measure first-run load time, 10-second and 60-second transcription latency, translation latency, memory high-water mark, and temperature after ten consecutive recordings. CPU baseline performance must be assessed before adding optional foreground acceleration.
