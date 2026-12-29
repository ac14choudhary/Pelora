# Pelora

Pelora is a native macOS app for recording a screen and finishing the film afterwards. It captures the picture with the system pointer left out, stores pointer motion and clicks as their own track, and draws the smoothed pointer, zooms, and framing when you preview or export. Several takes can live in one film.

The interface, name, and artwork are original. Pelora runs on macOS 14 or later and is written in Swift and SwiftUI.

## What you can do

1. Record a display, a window, or a dragged area.
2. Keep the microphone, sound from the Mac, and the camera as separate sources.
3. Stop the take and adjust framing, pointer, zooms, cuts, and speed.
4. Add another take to the same film, reorder clips, and export.

Projects are saved as `.pelora` packages under `~/Movies/Pelora`.

## Build and run on a Mac

You need Xcode 16 or later.

```bash
git clone <this-repo-url>
cd <repo>
open Pelora.xcodeproj
```

In Xcode:

1. Select the **Pelora** scheme and **My Mac**.
2. If Xcode asks to trust the local `PeloraCore` package, allow it.
3. Press Run.

The project is signed ad hoc (`CODE_SIGN_IDENTITY = "-"`) so it can launch locally. If macOS keeps forgetting Screen Recording permission after a rebuild, set your Development Team in the Pelora target’s Signing settings and run again.

You can also regenerate the Xcode project from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
brew install xcodegen
xcodegen generate
open Pelora.xcodeproj
```

### Permissions

On the first take, allow:

| Permission | Why Pelora asks |
| --- | --- |
| Screen Recording | Capture the display, window, or area. The system pointer is not drawn into the movie. |
| Accessibility | Read pointer motion, clicks, and shortcut chords so they can be redrawn later. Shortcuts themselves do not need this permission. |
| Microphone | Record narration as its own track. |
| Camera | Record the camera as its own picture. |
| Speech Recognition | Write captions on this Mac. Audio stays on the machine. |

If a permission dialog does not appear, open **System Settings → Privacy & Security** and enable Pelora for Screen Recording and Accessibility, then quit and reopen the app.

### Shortcuts

- `⌃⌥⌘R` opens a new take, or finishes the take that is recording.
- `⌃⌥⌘P` pauses or resumes.

The menu bar item can start, pause, finish, open, and export.

## How a film is put together

```
Capture          ScreenCaptureKit, system pointer hidden
Input            Pointer samples, clicks, shortcut labels
Project          One package, many takes, editable timeline
Motion           Smoothed pointer and zoom camera
Render           Same compositor for preview and export
Export           MP4, MOV, or GIF
```

| Module | Role |
| --- | --- |
| `PeloraCore` | Timeline, cursor smoothing, zoom planning, captions, redaction scan, project JSON. Pure Swift, tested on Linux. |
| Capture | `ScreenCaptureSession`, microphone, camera, countdown, recording clock. |
| CursorTracking | Listen-only event tap. Ordinary typing is stored as timing only, not as characters. |
| ZoomEngine | Groups nearby clicks and typing, starts the zoom before the action, and follows the pointer after it leaves a safe area. |
| Renderer | `FrameComposer` draws backdrop, frame, zoom crop, pointer, camera, shortcuts, captions, and masks. |
| Timeline | Clips point at takes. Zooms, captions, and masks stay in source time, so cuts do not detach them. |
| Export | Renders each output frame, writes H.264, and muxes system audio and microphone. |
| UI | Take rail, stage, inspector, and timeline. |

## Tests

Core logic can be checked without a Mac:

```bash
swift test
```

On a Mac you can also build the app and run the export pipeline harness, which feeds a synthetic take through preview-equivalent rendering and checks MP4, MOV, and GIF output:

```bash
xcodebuild -project Pelora.xcodeproj -scheme Pelora -configuration Debug -destination 'platform=macOS' build
Tools/verify-pipeline.sh /tmp/pelora-harness
```

The macOS app target itself has to be built with Xcode. `swift test` covers `PeloraCore` only.

## Feature status

| Feature | Status |
| --- | --- |
| Display, window, and area recording | Done |
| System pointer hidden during capture | Done |
| Pointer motion and clicks stored separately | Done |
| Microphone and Mac audio | Done |
| Camera as a separate track | Done |
| Countdown, menu bar, global shortcuts | Done |
| Pause and resume | Done |
| Several takes in one film, reorder clips | Done |
| Automatic zooms from clicks and typing | Done |
| Editable zoom length, scale, follow, and enable | Done |
| Pointer smoothing, size, idle fade, click ring | Done |
| Pointer and zoom motion smear | Partial — short cursor trails, not per-pixel blur |
| Backdrop, margin, corners, shadow, inset | Done |
| Solid, wash, generated papers, or your image | Done |
| Camera position, size, shape, mirror | Done |
| Camera layout change from the playhead | Partial — a layout can be added; the layouts lane is not fully editable |
| Trim, split, delete, speed, volume | Done |
| 16:9, 9:16, 1:1, 4:5 | Done |
| MP4, MOV, GIF, copy to clipboard | Done |
| Shortcut overlay | Done |
| On-device captions | Done |
| Cut the film by deleting a caption line | Done |
| Hide sensitive text in captions | Done |
| Scan the current frame and cover matches | Partial — one frame at a time; masks do not follow scrolling or faces |
| Save and reopen a project | Done |
| Crash-safe segmented recording | Todo |
| iPhone and iPad capture, device frames | Todo |
| Camera background removal, noise reduction, music | Todo |
| ProRes, annotations, share links | Todo |

## Notes for the first Mac build

- Preview and export currently decode frames and composite them on the CPU. Short films are the intended first use; 4K export will be slower than a GPU compositor.
- Changing clip speed also changes audio pitch.
- Pointer alignment uses ScreenCaptureKit display and window frames, which share the top-left coordinate space with pointer events. Confirm alignment on a Retina display and on a second monitor after the first recording.
- Area capture records the display under the pointer. The selected rectangle is converted from AppKit coordinates into the display’s capture space.
- If the pointer track is empty, Accessibility was not granted when the take started.

## License

Private project for Ayush Choudhary. All rights reserved.
