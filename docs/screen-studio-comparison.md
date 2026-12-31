# Screen Studio and Pelora for recorded walkthroughs

This comparison follows the public [Screen Studio release history](https://screen.studio/changelog) from 1.0.10 through 4.2.1 and the [product guide](https://screen.studio/guide). The starting point is [Pelora at 222f34c](https://github.com/ac14choudhary/Pelora/tree/222f34c8c6a7af199d4b30f8332df0f0793fa372). It groups related user-facing changes across builds, omitting repeated fixes, licensing changes and removed features. Versions identify notable releases for each workflow. This is a documentation and code review with synthetic checks in Pelora. It does not compare the two apps running on the same footage.

## What to try first

1. Open a recording with an editable pointer. Try **Canvas → Background → Motion → Aura → Silk** with **12% Margin**. The star adds the current background to the collection menu. Shuffle keeps its speed.
2. Choose **Pointer → Dart → 200%**. Choose **Zoom → Start & end** if you want to follow the main actions while ignoring small pointer movements. Use **Freeze at the end** to omit the last short trip to the Stop control.
3. Click **Sound** on the timeline. Under **Film mix**, leave Microphone at 100% and try Mac and video audio at 30% for a spoken demo. Play again to hear the change. One mixed soundtrack in an imported file cannot be separated into voices and app sounds.
4. Pinch to zoom in on a pause. Use the arrow keys for individual frames. Right-click a clip to reuse its settings. The repeat icon loops the full preview.
5. Enter private terms in **Privacy → Custom phrases**, scan the clip and review it at full resolution. Add manual covers for missed areas. For a vertical cut, use the framing guides to check where captions and the camera land. Quick Export uses the current settings.

## Capture and projects

The [release notes for 2.x through 4.x](https://screen.studio/changelog) and [recording guide](https://screen.studio/guide) describe this part of the workflow.

| Capability and release | Pelora before this update | Added now | Remaining difference or constraint |
| --- | --- | --- | --- |
| Display, window and region capture · 1.x to 2.6 | All three, countdown and movable hidden controls | — | More precise presets for region dimensions and window resizing |
| Recording commands and notes · 2.5, 2.18, 3.0 | Global shortcuts, menu bar, notes, command search | — | Raycast and URL-driven setup, a timed notes prompter and more configurable actions |
| Privacy while recording · 2.12, 4.0 | Recorder exclusion, desktop and notification options | — | Hide the Dock icon during capture and restore it on finish |
| Long takes · 3.2, 4.0, 4.2 | Pause, resume, recovery, recording flags | Flags now account for earlier clips and speed changes, and discarded takes leave no flags | Flag navigation and naming, stronger quit protection |
| Camera and microphone · 3.4, 4.0 | Separate tracks, live preview, input level, selectable devices and resolutions | — | Automatic silent-input handling and a dedicated preflight recording check |
| System and app sound · 2.15, 4.2 | Mac audio and selected-app capture at 192 kb/s AAC | Independent source levels in preview and export | More flexible routing of multiple app sources |
| Phone and tablet · 2.15, 3.2, 3.5, 4.1 | USB device video and a device frame | — | Dedicated device audio, Mirroring integration and a broader frame library |
| Editing existing movies · 2.25–2.26 | Direct, multiple-file import, append and recent films | Drop a Pelora project on the dashboard | Imported movies lack editable pointer events and isolated camera tracks |
| Project storage · 2.22, 3.2, 4.0 | Local packages with copied media, resume position and recovery | — | Version browser, backups with restore UI, Finder previews and easier storage management |
| Looks and defaults · 2.26, 3.2, 4.2 | Local presets, save/import files and remember appearance | Drop a look onto the editor without replacing the film’s audio levels, media or privacy choices | Shared team library, sync and conflict handling |

## Canvas, cursor and focus

See the [background guide](https://screen.studio/guide/background), [cursor guide](https://screen.studio/guide/cursor) and [version history](https://screen.studio/changelog). Pelora’s new motion art is a separate creative addition. The comparison concerns how people select, tune and reuse it.

| Capability and release | Pelora before this update | Added now | Remaining difference or constraint |
| --- | --- | --- | --- |
| Wallpapers and favorites · 2.17, 3.4, 4.0 | Gallery, gradients, solid colors, image import, nine local animations | Six collections, 27 motion options, local favorites and shuffle | Searchable photo services and favorites across static images |
| Canvas · 1.2, 2.8, 2.25, 3.0 | Crop, inset, margin, corners, shadows, blur, aspect ratios and native source matching | — | Crop grid, finer direct manipulation and additional mockups |
| Social previews · 4.0, 4.2 | One generic guide could appear in output | General, Reels, Shorts and TikTok guides stay in the preview only | Approximate safe regions. Check final layout in each destination app |
| Shape, scale and color · 1.3, 2.7, 3.0, 3.5 | Arrow variants, hand, dot, ring, custom colors and recorded type | Six more shapes, six color pairs, 50–400% scale, four quick sizes and reset | Arbitrary user-supplied cursor artwork and seasonal packs |
| Movement · 2.7, 2.14, 2.17, 3.1 | Smoothing, idle fade, tilt, typing fade, clip overrides, hide or loop ending | Freeze final pointer position for up to half a second | Fine editing of recorded paths and separate shake-event suppression |
| Clicks and focus · 3.3, 4.0 | Sound, click effects, spotlight, loupe and short trails | Loupe suppressed during active privacy covers | More control over blur and sound profiles |
| Automatic and manual zoom · 1.0, 2.3, 2.11, 2.12, 3.4, 4.0 | Click/typing detection, fixed, start/end and smooth follow, easing, instant zoom and sharpening | Copy a zoom into an empty span, apply scale across zooms | Direct splitting, snapping overrides and more editable focus points |

## Cutting, audio and camera

Compare [scrubbing](https://screen.studio/guide/scrubber), [playback speed](https://screen.studio/guide/speeding-up-the-video), [camera settings](https://screen.studio/guide/camera) and the [4.1 changes](https://screen.studio/changelog).

| Capability and release | Pelora before this update | Added now | Remaining difference or constraint |
| --- | --- | --- | --- |
| Timeline detail · 2.10, 2.11, 2.25–2.26 | Seek, track visibility and a basic waveform | 1–16× timeline, pinch and shortcuts, full-film seek, source-aware peaks across clips | Scrolling ruler, richer track visibility and multiselection |
| Review · 2.26, 4.1 | Play, pause, stop, seek | Frame stepping at the export rate, preview repeat and keyboard transport | Reverse and variable-rate shuttle, sound while scrubbing or changing levels |
| Editing · 1.4, 2.4, 2.25, 3.4 | Undo, redo, reorder, split, trim, delete | Copy speed, volume and pointer visibility between clips | Reset all cuts and trims, group operations and gap/ripple tools |
| Speed · 2.10, 3.0, 3.6 | 0.5–4×, typing acceleration | Apply to all, keep the source moment, flags and layout cues aligned | More speed choices and verification of voice quality at extreme rates |
| Mixing · 2.13, 2.20, 4.1 | Per-clip volume, shared preview/export mix, music level | Film-wide microphone and Mac/video levels, including mute | Independent source levels per cut, automation and live audition |
| Audio processing · 2.18, 3.4, 3.7, 4.1 | Local filtering and gating, imported music, click audio, raw extraction | — | Loudness matching, richer voice enhancement, music browsing and automatic ducking |
| Face camera · 2.26, 3.0, 4.0, 4.1 | Overlay, stacked, side-by-side and full camera segments, mirror, cutout, four looks, manual delay | — | Automatic lip sync, animated changes, face-aware crop, silence-based visibility and custom LUTs |
| Image quality · 2.16, 4.0, 4.1 | Native source frames, smaller playback previews and Metal rendering | New motion effects run in the same renderer | Explicit playback-quality choices and learned upscaling |


## Captions, privacy, export and delivery

These rows use the [caption guide](https://screen.studio/guide/captions), [guide index](https://screen.studio/guide) and [3.x and 4.x releases](https://screen.studio/changelog).

| Capability and release | Pelora before this update | Added now | Remaining difference or constraint |
| --- | --- | --- | --- |
| Transcription · 2.10, 3.5, 4.0 | On-device Apple Speech, edit and export subtitles, scale and placement | Select recognition language, check local availability, show progress and undo | Word-level highlighting, animated styles, finer segmentation and optional cloud transcription |
| Editing spoken content · 4.0 | Remove filler lines, shorten gaps and cut captions with video | — | Word-level range edits and a preview of proposed removals |
| Shortcut overlays · 2.7, 2.22, 4.0, 4.2 | Keycaps, sizing, placement and hiding individual combinations | — | Single-key controls, event-level editing and configurable Shift notation |
| Masks and annotations · 3.1, 4.0 | Arrows, labels, manual covers, face detection, tracking and blur | Preserve covers during repeat text scans | Better blend controls and a review list for following a subject |
| Private text · 4.1 | Automatic detection of common sensitive patterns | Local literal phrase search, clip/frame scans, progress, cancel and duplicate prevention | A queue of hits to review. OCR can miss fleeting text between samples, low contrast and unusual fonts |
| Output · 1.1, 1.3, 3.2, 3.4, 4.1 | MP4, MOV, GIF, ProRes choices, transparency, size estimate and clipboard output | Repeat count, time remaining, preview context menu and Quick Export | Batch jobs, per-format settings, the quick share widget and starting before destination selection |
| Project sharing · 3.0, 3.4, 3.5 | Local files and clipboard | — | Hosted links, access controls, comments, view counts and link management |
| Automation and teams · 4.2 | Local menus, shortcuts and look files | Drag-and-drop look exchange | Agent integration, semantic search, managed links and team preset synchronization |

## How to read the release history

- [1.x and 2.x](https://screen.studio/changelog) establish recording, editing, playback and the timeline. The biggest remaining differences for a long tutorial are the timeline ruler, multiselection and more ways to navigate with the keyboard.
- [3.x](https://screen.studio/changelog) expands recording controls, camera layouts, project handling, audio and sharing. For a local workflow, exporting several deliverables together would save more time than building a hosted review service.
- [4.0 and 4.1](https://screen.studio/changelog) focus on transcript editing, the camera, private data, sound and encoding. Pelora has corresponding tools with different levels of control. For example, its manual camera delay needs the editor to spot the offset.
- [4.2.1](https://screen.studio/changelog) adds agent access and team presets alongside smaller editing improvements. Local file exchange and a Shorts overlay can be useful immediately without introducing a network dependency.

The [Reactions guide](https://screen.studio/guide/reactions-) describes a macOS camera effect, so it is outside the editor comparison. The [export guide](https://screen.studio/guide/explanation-of-export-settings) describes fewer formats than the later release notes. The comparison uses the later ProRes announcement. Older controls explicitly removed in 4.0, including always-on zoom, are excluded from the list of current gaps.

## What would help next

| Order | Work | Why and how to validate it |
| --- | --- | --- |
| 1 | Camera synchronization and narration checks | The speaker and voice must stay together through pause, cuts and speed changes. Generate synchronized flashes and tones, measure drift in long exports and check the existing manual correction. Add a warning when a requested microphone track is silent. |
| 2 | Select multiple clips and zooms | A tutorial often repeats one treatment. Let users apply an edit to a selection, preview the affected range and restore it with one Undo. Include snapping and trim reset. |
| 3 | Review privacy hits and transcript cuts | Jump to each match before sharing. Show whether a cover came from manual placement or detection and allow rejecting an individual match. Keep search terms out of saved metadata. |
| 4 | Save versions and export a set | Protect a finished landscape edit while making a short vertical cut. Queue multiple formats locally with their own settings, progress and cancellation. |
| 5 | More expressive camera and caption styling | Add animated layout changes, reusable caption designs and face-aware framing after timing and undo are reliable. |

Cloud links, team libraries and agent access would require separate decisions about hosting, permissions and retention. The current update keeps footage on the Mac. USB hardware, live devices, external services and real-world recognition accuracy were outside the synthetic test run.

## Implementation references

- [Motion catalog](../Sources/PeloraCore/MotionBackground.swift), [Metal renderer](../App/Pelora/Labs/LabBackgroundRenderer.swift) and [cursor art](../Sources/PeloraCore/CursorArt.swift)
- [Timeline and retiming](../Sources/PeloraCore/TimelineTools.swift), [editing actions](../App/Pelora/EditingTools.swift) and [inspector](../App/Pelora/InspectorPane.swift)
- [Recording](../App/Pelora/CaptureCoordinator.swift), [audio and export](../App/Pelora/ExportService.swift), [local scans](../App/Pelora/PrivacyScanner.swift) and [synthetic checks](../Tools/PeloraHarness/main.swift)
- [Measured examples from the native editor](spacing/README.md#v14--motion-pointer-timeline-privacy-and-audio)
