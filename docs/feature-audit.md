# Pelora feature audit and bug bash

The audit started from [2319cf7](https://github.com/ac14choudhary/Pelora/commit/2319cf7b33f6f251e9ca527407649f0faba78333). It covers the features listed in the [product inventory](../README.md#feature-status), plus failures during saves, edits, recovery and exports. The tests used generated screen and camera tracks, color patches, text, silent samples and tones. No personal films or live inputs were used.

## Results

| Check | Result | Scope |
| --- | --- | --- |
| Swift package | 128 passed | Timeline math, zooms, captions, tracking, project files, export settings, motion, cursor behavior and viewport scaling |
| Editor and media harness | 223 passed | Generated films, editing and file operations, recognition, audio, decoded exports and preview comparisons |
| Recorder checks | Passed | Empty, one-frame and short recordings, 60 fps fine detail, interrupted first take, sidecars, failed save and retry, corrupt movie and isolated discard |
| Native hover checks | Passed | Header and inspector at 980 × 640 and 1260 × 760 points |
| Signed macOS Release build | Passed | Apple Development identity, code signature, packaged brushes and shaders |

Test counts describe individual checks. They include multiple sizes and settings for a given feature.

## Findings and fixes

| Workflow | What could go wrong | Change and verification |
| --- | --- | --- |
| Dashboard, recent films and file opening | Opening another film replaced pending edits. Reopening the active film could discard undo history. | Validate the incoming film, save pending changes before switching, and keep the current film on failure. Tested successful and failed switches and opening the same film. |
| Save, quit and project packages | Quit could abandon edits. Invalid clip references and repeated IDs could produce an unusable editor. | Save pending edits on normal quit and finish an active recording before exiting. Validate timeline references, media paths and export settings. Checked package round trips, duplicate IDs, redirected paths and failed writes. Actual system quit while recording remains a live check. |
| Direct video import and tracks | Repeated source names could overwrite extracted tracks. Reusing audio from the same folder could delete the source. | Preserve separate copies, avoid overwriting existing folders and leave the source intact. Tested repeated names, batch rollback, portrait imports and reused audio. |
| Source, microphone and camera choices | Disconnected selections could fall back to another input or broaden app audio capture. | Preserve the selection and require an available source. Check display bounds, scope, and start failures. Reviewed configuration and built the live paths. |
| Recording controls, notes, cursor and pause | A button released during pause could remain pressed. Recorder hotkeys and notes interactions could be included in the edit. | Clear paused releases, filter recorder shortcuts and notes, and restore the prior desktop icon setting. Reviewed event routing. Live controls require macOS integration checks. |
| Finish, discard, restart and recovery | A marker was removed before the film saved. First recordings had no manifest. Discard finalized media without removing the take. | Commit the manifest first, recover available sidecars, deduplicate retries, and limit discard to the active recording folder. Synthetic recovery and isolation checks passed. |
| Timeline, clip controls and typing | Reordering, trimming and transcript cuts shifted flags and layouts. Split clips could lose smoothing. Typing speed changes could affect the wrong copy of a take. | Map retained source spans to their new timeline positions, inherit clip settings and restrict typing edits to the selection. Tested reverse trims, repeated footage, speed edits, clip boundaries and undo. |
| Crop, framing and camera | Left and Top could have no effect at full width. Overlapping layouts could edit a different camera from the one on screen. Split mirroring and delayed masks could disagree with the video. | Constrain crop geometry and layout times, edit the visible layout and apply consistent camera source times and mirroring. Tested short layouts, overlap, split views and delayed face covers. |
| Zooms, pointer and overlays | Automatic zooms could override manual focus. The loupe, click sounds and copied image could disagree with the edit. | Prefer manual focus, align loupe sampling, map clicks per retained occurrence and copy through the same compositor as export. Checked zoom paste, cursor styles and effects, manual zooms and an imported backdrop. |
| Backgrounds, looks and preview | Changed rendering could regress motion, seek or output sizing. | Checked all 27 motion presets for motion, seek and speed, plus multiple brush orientations, look persistence, safe-area guides, 1× and 2× previews and export frames. |
| Audio and music | The music row still offered Add after a track was present. Saved audio could be replaced by a same-name file. | Added reversible Replace and Remove actions. Checked meter behavior, recorded level and start offset, separate microphone and Mac audio, mute, cleanup and audio in exported files. |
| Captions and shortcuts | Subtitle order, times and repeated material could disagree with the timeline. Hidden shortcut labels had no restore action. | Export subtitles in film order, retain single-frame edits, preserve captions on empty recognition and make shortcuts reversible. Tested caption boundaries, text undo, cleanup and shortcut visibility. |
| Text and face privacy | A failed recognition startup could block the scan. Scanning a cut could erase face covers elsewhere in the take. Overlapping text or faces could lose coverage. | Retry the same frame with fast local recognition if the accurate engine fails. Report fallback use, preserve covers on failure, and scan face tracks asynchronously across the take. Checked cancellation, missing media, overlap, a forced recognition failure and generated email and phrase detection. |
| Controls, keyboard and history | Undo could roll back unrelated edits. Arrow keys could seek while a slider had focus. Adding a cover left the controls hidden. | Group title and caption changes, checkpoint color changes, give focused sliders their keys and reveal Privacy after adding a cover. Checked history and native tooltips. |
| Export formats and output safety | Temporary filenames could collide with existing files. A failed export could replace an earlier export or repeat an old frame. GIF rates and timing were misleading. | Stage output separately, publish after success and stop on a missing frame. Keep compressed video while adding mixed audio. GIF uses its effective frame rate and cumulative timing. ProRes uses its profile. Checked failed and successful replacement, frame counts, duration, audio, alpha and all four ProRes profiles. |

## Limits of the audit

- The test runs did not grant or reset permissions, capture a real display, turn on a camera or microphone, connect an iPhone or iPad, invoke global hotkeys or change Finder settings. Display, window, area, USB, device disconnects, the macOS picker, live recording restart and multi-display behavior still need live verification.
- Synthetic tests exercise the audio and video processing paths. Actual speech recognition, camera cutout quality, live face detection, and text recognition accuracy on arbitrary footage depend on the source. Review covers before sharing. The accurate recognizer failed intermittently on this Mac. Its fallback can miss text.
- The suite does not simulate a full drive, a power loss during an operating-system write, or a long recording session. The interrupted-take tests use real playable test movies and markers.
- Share links and per-pixel pointer motion blur remain outside the implemented feature set. The app keeps films local.

## Reproduce

Run from the repository root on macOS with Xcode, FFmpeg and FFprobe. The editor harness uses a private test pasteboard. Use a fresh output directory for the generated files.

```sh
swift test
zsh Tools/verify-pipeline.sh --recording "$(mktemp -d)"
zsh Tools/verify-pipeline.sh --tooltips "$(mktemp -d)"
PELORA_FFMPEG="$(command -v ffmpeg)" PELORA_FFPROBE="$(command -v ffprobe)" \
  zsh Tools/verify-pipeline.sh "$(mktemp -d)"
```

The [measured interface changes](spacing/README.md#v17--export-and-audio-controls) include the earlier GIF settings and the updated GIF, ProRes and music controls.
