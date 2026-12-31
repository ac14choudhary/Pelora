# Pelora

Pelora is a native macOS app for editing existing videos and recording your screen. With Accessibility access it saves cursor motion and clicks separately, then draws the pointer and zooms during preview and export. Without that access the system pointer is part of the video. Several takes can live in one film.

The interface, name, and artwork are original. Pelora runs on macOS 14 or later and is written in Swift and SwiftUI.

## Start from the dashboard

Launch Pelora and click [**Import video**](docs/spacing/dashboard-v13.png) or drop one or more movies from Finder onto the dashboard. A new film opens in the editor with one clip per file. You can also press **⇧⌘I**. Importing requires no screen, microphone or camera access.

Pelora copies the videos into the film package so you can move the originals later. It keeps the embedded audio and uses the first filename as the film title. If any file fails validation, the entire batch is skipped. Use a playable movie such as a MOV or MP4. Imported movies have no separate pointer track, so use manual zooms to draw attention to a particular area.

- **Open film** (⌘O) opens an existing `.pelora` project. Click a recent film to resume editing or right-click it to show it in Finder.
- **Record screen** (⌘N) opens recording setup. Press Escape to return to [the dashboard](docs/spacing/dashboard-return-v13.png) or to the film you were editing.
- **Add Video to Film** (⇧⌘I) in the editor appends clips to the current timeline. The film stack at the bottom of Clips does the same thing.
- To start a different film, click [the house at the top left](docs/spacing/home-v13.png) or press **⇧⌘D**. Pelora saves the current film before returning to the dashboard. If saving fails, it keeps the editor open. You can also reach the dashboard from the File menu or the Pelora menu bar icon.

## What you can do

1. Record a display, a window, a dragged area, or an iPhone or iPad connected over USB.
2. Keep the microphone, sound from the Mac, and the camera as separate sources.
3. Stop the take and adjust framing, pointer, zooms, cuts, speed, privacy covers, and camera layout.
4. Add another take to the same film, reorder clips, and export MP4, MOV, GIF, or ProRes.

Projects are saved as `.pelora` packages under `~/Movies/Pelora`.

## Recording controls and editing

New films start at **1920 × 1080**. Use the size menu at the top of the editor to change the aspect ratio or resolution. The shape button beside **Canvas → Frame → Shape** matches the selected take. Opening a saved film or adding a recording keeps the film’s chosen dimensions.

**Resize the editor.** Drag the divider beside Clips or the inspector sideways. Drag the line directly below the preview up or down to resize the timeline. The grip highlights on hover. Double-click a divider to restore its default. With a divider focused, use the arrow keys to move it or Return to reset it.

Pelora remembers your [panel sizes](docs/spacing/panels-v18.png) on this Mac across films. A smaller window temporarily limits them to leave space for the video. If tracks no longer fit, scroll over the tracks to reach the others. Playback and Seek stay in place. Resizing does not change your film or its export resolution.

Use the sidebar icons at either end of the toolbar to hide or restore [Clips](docs/spacing/rail-v12.png) and the [inspector](docs/spacing/inspector-v12.png). The chevron by the playback time hides timeline tracks while leaving Play, Stop and Seek available. [See the larger preview](docs/spacing/focus-v12.png). Selecting a clip or zoom opens its inspector again.

- Drag the six dots on the left of the floating bar to move it. The red square finishes recording and opens the editor. The eye icon hides it for the current take. Click Pelora’s menu bar icon and choose **Show recording controls** to restore it. To start without the bar, turn off **Recording options → Show floating controls**.
- The bar, live camera preview, notes and launcher are excluded from new screen and area captures. Window capture records only the selected window. If macOS cannot confirm that the recorder can be excluded, the floating controls stay hidden. Use the menu bar or **⌃⌥⌘R** to finish.
- After recording, **Canvas** opens on the right. Choose Motion, Gallery, Solid, Gradient or Image under **Background**. Use the 12% margin preset to try the new framing on existing films. Save the film to keep edits.
- Select a numbered thumbnail on the left to jump to the start of a clip. Hover for the recording name, duration and speed. **Up** moves it earlier in the film and **Down** moves it later. These controls appear when the film has more than one clip. Hover over a button for help. Use the circle to **Record screen** or the film stack to **Import video** at the bottom of the sidebar.
- Use the [icons above Seek](docs/spacing/compact-v12.png) or press **Space** to play and pause. The square stops playback and returns to the beginning. Hover over an icon to see its name. The scissors split a clip at the playhead (**⌘B**). The red trash can removes the selected clip and keeps the source recording.
- Click or drag **Seek** to position the playhead. The scissors become available inside a clip. Drag a selected clip’s edge to preview the trim. The arrows in the header undo or redo edits, including clip reordering and trimming.
- Click the magnifying glass with a plus sign (**Add zoom**) to start a fixed zoom at the playhead and preview its midpoint. To edit an existing zoom, click its block in the Zooms lane or select it from the Zoom list. Manual edits are kept when you rebuild automatic zooms.
- Pause to inspect small text. The [preview](docs/spacing/preview-quality-v16.png) follows the window and display scale, up to the pixel count of a 4K frame. Hide the sidebars to enlarge it. During playback Pelora targets 60 Hz, starts at up to 1080p and can reduce detail under load. Pausing restores the full preview automatically.
- New 60 fps screen recordings use a higher bitrate for scrolling text and may take more disk space. Existing files stay unchanged. Choose **MP4** or **MOV** and **60 fps** for smooth motion. The export sheet controls output size independently of the preview. ProRes LT and HQ keep their selected profile when Pelora adds audio.
- The inspector shows eight tools in a single row. Hover over a tool or header button for a description and its shortcut when available. Disabled Undo, Redo and Export buttons explain what is missing. Click a section heading to collapse it. It groups clip edits and annotations under **Clip**, cursor styling under **Pointer**, and webcam placement under **Camera**. **Audio**, **Captions** and **Privacy** each have their own tab. Keyboard shortcut overlays are under **Captions**.

### Editing a walkthrough

- Open [Pointer](docs/spacing/pointer-v14.png) to pick one of twelve shapes. Choose Dart, Pen, Touch, Crosshair, Precision or Text beam to try the new ones. Hover over the preview to see the movement. Selecting a shape overrides **Use recorded shapes**. Turn it on again to follow text and hand cursors. Size ranges from 50% to 400%, with four shortcuts and a reset to 135%. You can freeze the pointer over the final half second or loop its motion. A recording made without Accessibility or an imported video has no editable pointer track.
- Use the [timeline scale menu](docs/spacing/timeline-v14.png) or pinch to zoom in up to 16× around the playhead. **Seek** still spans the full film. The repeat icon loops playback. Click **Sound** to open Audio.
- Right-click a clip or open **Clip → Clip settings** to copy speed, volume and pointer visibility, paste those values or apply speed to the whole film. Select a zoom and use **Reuse zoom** to copy it or apply its magnification to all zooms. Move to an empty stretch and choose **Timeline → Paste Zoom at Playhead**.
- Under [Privacy → Custom phrases](docs/spacing/phrases-v14.png), put one name or term per line. Choose **Scan clip** for the selected clip or **Scan frame** for the playhead. The case-insensitive search runs locally. Saved films keep the covers. The search list clears when the film closes. Clearing the list leaves existing covers in place. **Review the full video before sharing** because recognition can miss short appearances between samples, small type or low-contrast text.
- **Captions → Language** offers on-device speech recognition languages. Your Mac must have the corresponding speech model available. Under **Canvas → Frame**, enable **Safe-area guides** to check an approximate Reels, Shorts or TikTok layout. The guides stay out of exports and copied frames.
- Drop a `.pelora` project on the dashboard or a `.peloralook` file into the editor. Right-click the preview to copy the frame or start Quick Export. Use **Export** to change the settings, including GIF repeats.

### Record yourself with the screen

1. In **Record Screen**, turn on **Camera** and allow access if macOS asks. **Show live preview** starts on. Turn on **Microphone · Your voice** to narrate. Allow microphone access when prompted. **Mac audio** records sound from apps and the system. Choose your microphone, camera and camera resolution under **Recording options**. If Camera is on with Microphone off, Pelora asks whether you want to include your voice. Choosing **Turn on microphone** returns to setup so you can check the input and start the take.
2. Start the take. Check that the bars beside the microphone light up as you speak when the recording bar is visible. Drag the circular preview to keep your work visible. Hover and click **Hide**, or use the picture-in-picture icon beside the trash can on the floating bar. Pelora keeps recording your camera when the preview is hidden. Use the same icon or **Show camera preview** in Pelora’s menu bar menu to bring it back.
3. Finish the take. New camera recordings appear automatically in the editor. **Camera → Show camera** changes visibility for this take and all clips cut from it. Open **Camera** to set the corner, shape, size and mirroring. Choose **Corner**, **Split** or **Camera only** under **Layout**. Moving the live preview leaves the film layout unchanged.

Pelora keeps the camera on its own track. It only shows the live preview where it can exclude the panel from the screen video. For a one-time full-display selection in the macOS picker, the camera still records with the preview hidden. Choose **Window** or grant Pelora screen recording access in System Settings to see yourself while recording.

### Check narration in the editor

Press **Play** to hear your microphone and Mac audio together. The editor uses the same audio mix as video export. To check a take, select its clip and open **Audio**. **Microphone track recorded** confirms a separate track. Check **Clip volume** if it sounds quiet. Enable **Clean the voice** to filter the microphone track, then press **Play** again.

[Audio → Film mix](docs/spacing/mix-v14.png) controls all clips. Lower **Mac and video audio** to make speech stand out. **Microphone** controls the separately recorded voice. Set either to 0% to mute that source, then press Play to hear the result. The selected clip’s volume scales both sources. Music and generated click sounds have their own controls.

If there is no separate microphone track, sound recorded inside a video can still play. Voice cleanup cannot recover speech that was never recorded. Enable **Microphone** before the next take.

[Voice setup](docs/spacing/voice-v11.png) · [Recording level](docs/spacing/bar-v12.png) · [Audio inspector](docs/spacing/sound-v11.png) · [Missing microphone track](docs/spacing/missing-v11.png)


### Zoom movement

For a new recording, **Zoom → Automatic zoom** sets the movement used across automatic zooms. Selecting a zoom on the timeline lets you override its movement individually. Saved films keep their previous tracking settings.

| Mode | How it moves |
| --- | --- |
| Start & end | The default for new automatic zooms. The camera eases directly from the first click to the last and ignores detours. One click stays framed. Without clicks it uses the pointer positions at the zoom boundaries. |
| Follow | A moving safe area absorbs small motions. Larger changes overlap smoothly, and leaving the captured area holds the last view. |
| Fixed | Stay on one point. Adjust Focus X and Y on the selected zoom. Imported clips without pointer data use this mode. |

See the [timeline icons](docs/spacing/README.md#v9--timeline-icons-and-motion-playback) and [camera controls](docs/spacing/README.md#v8--clips-and-camera-movement) at both editor sizes.

### Motion backgrounds

After recording or importing a clip, choose **Canvas → Background → Motion**. Select a family and click a thumbnail. Hover while paused to sample the animation at normal speed. Press **Space** to play it behind your film. Reduce Motion disables hover previews.

| Family | Presets | Effect |
| --- | --- | --- |
| Dither | Drift, Current, Eddy, Lagoon, Saffron, Cobalt | Colour fields on a fixed dot grid |
| ASCII | Diffusion, Ribbons, Symbols, Cascade, Halo, Signal | Evolving patterns of letters and symbols |
| Meadow | Daisies, Poppies, Night, Lilac, Honey, Frost | Wind moving painted stems and petals |
| Aura | Dawn, Aurora, Silk | Soft moving light |
| Lines | Contours, Prism, Tides | Contour lines, refracted bands and waves |
| Orbit | Stardust, Bokeh, Eclipse | Particles, soft points of light and an eclipse |

The **star** saves the active background under **Favorites** in the collection menu on this Mac. **Shuffle** selects a different preset from any collection and keeps the current speed. [See the motion controls](docs/spacing/motion-v14.png).

During playback, Pelora renders the animation while it decodes and scales the video. If the animation runs late, the editor can briefly reuse the last background to keep the recording moving. Pausing and exporting render the background at the exact film time.

**Motion speed** runs from 0× for a still image to 2×. Use **Margin** to reveal more of the scene. The playhead controls the animation, so a cut or a change to clip speed keeps the same continuous background. Save the film or a look to keep the preset and speed. Transparent ProRes exports skip the backdrop.

The Metal renderer in `App/Pelora/Labs` adapts the Dithering Lab, ASCII studies, Symbol Wave and Painted Meadow from [Profile main at 6f23a21](https://github.com/ac14choudhary/Profile/tree/6f23a21d38a2ce427d3e99a4d4fd14cf80aebd30). It uses the same film clock for preview and export. The bundled Meadow files store individual brush strokes for wide, square and tall canvases. To regenerate those files from the matching Profile checkout, run `node --experimental-strip-types Tools/generate-meadows.mjs /path/to/Profile` with Node 22.6 or later. The app runs locally without Node or a network connection.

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

For repeat builds, run **Tools/configure-signing.sh** from the repository root before building. It selects an existing Apple Development identity and writes the team setting into the ignored file **App/Signing.local.xcconfig**. If you have multiple teams, pass the 10-character team ID as the first argument. Both Debug and Release read this setting. Without a configured team, local builds use ad hoc signing and changing the binary can invalidate prior permissions.

You can also regenerate the Xcode project from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
brew install xcodegen
xcodegen generate
open Pelora.xcodeproj
```

### Permissions

For a single display or window, choose **Choose display & record** or **Choose window & record**, then confirm your choice in the macOS picker. Pelora only uses the selected source. During one-time display capture, use the Pelora menu bar icon or **⌃⌥⌘R** to finish. The floating bar and notes stay hidden, and notification filtering is unavailable for that display.

To enable the built-in source lists, floating display controls and area selection, click **Allow** beside **Screen & System Audio Recording**. In System Settings, enable Pelora under **Privacy & Security → Screen & System Audio Recording**. Return to Pelora and click **Check again**. If macOS offers **Quit & Reopen**, use it. If an earlier build is listed, **Show app** reveals the running copy in Finder so you can add that exact app with the **+** button in Settings. Screen Sharing under General is a separate feature.

If the switch stays on but Pelora reports a denial after a rebuild, the stored authorization may belong to an older signed copy. Quit Pelora, select its entry under **Screen & System Audio Recording**, remove it with **−**, and add the current application with **+**. Enable it and reopen that same copy. Keep using the configured signing identity to retain access across builds. This does not require changing Accessibility or resetting other apps.

The following permissions apply to the sources you select.

| Permission | Why Pelora asks |
| --- | --- |
| Screen Recording | List displays and windows or select an area. USB capture runs independently. |
| Accessibility | Read pointer motion, clicks, and shortcut chords so they can be redrawn later. Shortcuts themselves do not need this permission. |
| Microphone | Record narration as its own track. |
| Camera | Record the camera as its own picture. |
| Speech Recognition | Write captions on this Mac. Audio stays on the machine. |

Accessibility is optional. Without it the pointer is embedded in the movie and editable pointer effects are unavailable.

### Shortcuts

- `⌃⌥⌘R` opens a new take, or finishes the take that is recording.
- `⌃⌥⌘P` pauses or resumes.
- `⌃⌥⌘F` flags the current moment while recording.
- `⌘K` opens the command finder.
- `⌘/` opens the shortcut list.
- `⌘E` opens export.
- `⇧⌘E` uses the current export settings and prompts for a destination.
- `J` goes back one second, `K` toggles playback and `L` plays.
- `←` and `→` step one frame at the selected export rate.
- `⌘=` and `⌘−` zoom the timeline. `⌘0` fits the full film.

The menu bar item opens the dashboard, imports videos, controls recording and offers film and export actions. The menu bar also has File, Edit, View, Take, Export, Window, and Help.

## How a film is put together

```
Capture          ScreenCaptureKit at native pixel size, with a separate pointer track when available
Input            Pointer samples, clicks, shortcut labels
Project          One package, many takes, editable timeline
Motion           Smoothed pointer and zoom camera
Render           Same compositor for preview and export, with Metal scaling for zooms
Export           MP4, MOV, GIF, or ProRes, including 4444 with alpha
```

| Module | Role |
| --- | --- |
| `PeloraCore` | Timeline, cursor smoothing, zoom planning, captions, redaction scan, region tracking, project JSON. |
| Capture | `ScreenCaptureSession`, microphone, camera, USB device, countdown, recording clock. |
| CursorTracking | Listen-only event tap. Ordinary typing is stored as timing only, not as characters. |
| ZoomEngine | Groups clicks and typing, then calculates start-to-end, follow or fixed camera movement in source time. |
| Renderer | `FrameComposer` draws backdrop, frame, zoom crop, loupe, pointer, camera, shortcuts, captions, and masks. |
| Timeline | Clips point at takes. Zooms, captions, masks, and camera layouts stay editable after cuts. |
| Export | Renders each output frame, writes H.264 or ProRes, and muxes system audio and microphone. |
| UI | Take rail, stage, inspector, timeline, native menus, shortcut list, and the zinc control kit in `App/Pelora/UI/Kit`. |

## Tests

The [feature audit and bug bash](docs/feature-audit.md) lists the fixes, regression coverage and live hardware checks that remain. See the [GIF settings](docs/spacing/gif-v17.png), [ProRes settings](docs/spacing/prores-v17.png) and [music controls](docs/spacing/music-after-v17.png).

Core logic can be checked without a Mac UI:

```bash
swift test
```

On a Mac you can also build the app and run the export pipeline harness, which feeds a synthetic take through preview-equivalent rendering and checks MP4, MOV, GIF, ProRes, loupe, covers, ripple, shortcuts, split layout, camera overlay, device frame, manual zoom, trim, voice cleanup, clipboard, recovery, undo, pointer styles, click marks, spotlight, the control kit sizes, and native-size decode:

```bash
xcodebuild -project Pelora.xcodeproj -scheme Pelora -configuration Debug -destination 'platform=macOS' build
zsh Tools/verify-pipeline.sh --recording "$(mktemp -d)"
zsh Tools/verify-pipeline.sh "$(mktemp -d)"
```

Set `PELORA_FFMPEG` and `PELORA_FFPROBE` to the executable paths if they are outside `/opt/homebrew/bin`. The recording checks use generated frames and audio without opening capture devices.

On macOS, `Tools/verify-pipeline.sh --tooltips` checks the header and inspector tooltips at compact and wide editor sizes. It also tests divider drags, double-click reset, keyboard and accessibility adjustments, layout persistence, and hiding and restoring panels using a synthetic film.

The macOS app target itself has to be built with Xcode. `swift test` covers `PeloraCore` only.

## Feature status

See the [Screen Studio release comparison](docs/screen-studio-comparison.md) for the feature inventory and recommended next steps.

| Feature | Status |
| --- | --- |
| Display, window, and area recording | Done |
| iPhone and iPad capture over USB | Done — device path is in the recorder; live USB capture needs a connected device |
| System pointer hidden during capture | Done |
| Pointer motion and clicks stored separately | Done |
| Microphone and Mac audio | Done |
| Camera as a separate track | Done |
| Countdown, menu bar, global shortcuts | Done |
| Pause and resume | Done |
| Crash-safe segmented recording and recovery | Done |
| Several takes in one film, reorder clips | Done |
| Automatic zooms from clicks and typing | Done |
| Editable zoom length, scale, follow, and enable | Done |
| Sharper zooms from native-size frames and Metal scaling | Done |
| Glass loupe that follows the pointer | Done |
| Pointer smoothing, size, idle fade, click ring, ripple, shockwave | Done |
| Pointer shapes, colors, shadow, press, trail, spotlight, and recorded pointer type | Done |
| Pointer and zoom motion smear | Partial — short cursor trails, not per-pixel blur |
| Backdrop, margin, corners, shadow, inset | Done |
| Solid, wash, generated papers, or your image | Done |
| Camera position, size, shape, mirror, cutout | Done |
| Split screen, side by side or stacked, with layout changes on the timeline | Done |
| Trim, split, delete, speed, volume | Done |
| 16:9, 9:16, 1:1, 4:5, 4:3, 3:4 | Done |
| MP4, MOV, GIF, ProRes 422 LT / 422 / 422 HQ / 4444, copy to clipboard | Done |
| Shortcut overlay with keycaps, and a full shortcut list | Done |
| On-device captions, caption edits, filler and pause cleanup | Done |
| Hide sensitive text across a take, with scroll tracking | Done |
| Face blur, tracked over time, toggle per take | Done |
| Manual cover regions | Done |
| Noise reduction and background music | Done |
| Look presets and preset files | Done |
| Device frame | Done |
| Native menus, undo, redo, recent films | Done |
| Save and reopen a project | Done |
| Share links | Missing — Pelora stays local and does not upload films |

## Notes

- Preview and export decode native-size frames and scale zoom crops with Metal. Very long 4K films still take time because each output frame is composed in turn.
- Changing clip speed also changes audio pitch.
- Pointer alignment uses ScreenCaptureKit display and window frames, which share the top-left coordinate space with pointer events. Confirm alignment on a Retina display and on a second monitor after the first recording.
- Area capture records the display under the pointer. The selected rectangle is converted from AppKit coordinates into the display’s capture space.
- If the pointer track is empty, Accessibility was not granted when the take started.
- Sensitive-text and face covers should be reviewed on the finished film before sharing. On-device recognition can miss a line.

## License

Private project for Ayush Choudhary. All rights reserved.
