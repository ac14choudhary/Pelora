# Pelora sizing log

## v2 · Recording first

Ayush described the original workflow as unintuitive and asked for an exact walkthrough. No individual control or dimension received positive feedback. The following sizes are proposals pending review.

[Original opening screen, 1260 × 760](before-v1.png) · [Display launcher, 556 × 600](launcher-v2.png) · [Clip editor, 1260 × 760](editor-v2.png) · [Zoom editor, 980 × 640](zoom-v2.png)

These are native SwiftUI content views rendered at 2× without the title bar. They use the test process’s permission status and a synthetic two-second film. Arrows mark layout boxes in macOS points. Text ink occupies less space than its line box. Line heights are approximate system font metrics.

| View | Outer width | Usable width | Inset and rhythm |
| --- | ---: | ---: | --- |
| Launcher | 556 | 508 | 24 per side, 16 between groups, 8 between source buttons |
| Input group | 508 | 480 | 14 per side, 42 per row |
| Clip inspector | 292 | 268 | 12 per side, 4 between tabs |
| Compact zoom inspector | 268 | 244 | 12 per side, 4 between tabs |

The four 121 × 76 source buttons share a row. The 8 pt gaps group them as one choice. The larger 16 pt gap separates the choice from the display selector. A 42 pt primary action stays visible while recording options scroll. The 22 pt serif heading sits inside a 40 pt row. The 13 pt source labels use about 16 pt of line height.

The editor uses 224 and 200 pt clip rails with a shared 12 pt inset. The selected clip now has 18 × 26 pt grips, down to half the clip width for short clips. The earlier visible bars were 4 × 14 pt. The compact editor hides the inline trim hint to keep actions on one line. Both grips have tooltips.

Review next with Ayush whether permission steps, additional recordings, and edge dragging are easy to discover. Live capture and permission dialogs still need a hands-on check.

## v3 · Pointer playback

Ayush reported an odd, nonfunctional pointer and slow playback. He did not give a sizing preference. The recorded track had a single sample, so the editor now explains why the arrow is hidden. A separate message explains when the system pointer is already in the movie. Only clips with editable pointer data show the animated pointer controls.

[Missing movement, 980 × 640](orphan-v3.png) · [Editable pointer, 980 × 640](tracked-v3.png)

These are offscreen 2× renders with synthetic footage. The 268 pt inspector has 12 pt side insets around a 244 pt section. Another 12 pt inset leaves 220 pt for text or the 88 pt preview. The shared left guide keeps the explanation aligned with the controls it replaces. The text uses estimated 16 pt line boxes for 13 pt body type and 15 pt for 12 pt guidance. Arrows show layout boxes, not ink. The editable example uses the test film’s 1.8× pointer size. The restored recording default is 1.35×.

Review next with Ayush how the pointer feels on a fresh recording and whether the explanation makes it clear when pointer edits are possible.

## v4 · Recording controls, Canvas and Zoom

Ayush liked the smooth 60 fps motion and the way Screen Studio pulls back between actions. He reported that Pelora’s bar blocked controls, appeared in his video and could not be moved. He found the background hard to see and the picker hard to find. He asked for icons and clearer grouping in the sidebar. The measurements below are design choices for this pass. They have not been reviewed by Ayush.

[Previous bar](bar-before-v4.png) · [Movable bar](hud-v4.png) · [Previous Frame tab](frame-before-v4.png) · [Canvas, 1260 × 760](canvas-v4.png) · [Canvas, 980 × 640](compact-v4.png) · [Zoom, 980 × 640](zoom-v4.png) · [Silent 60 fps motion test](zoom-sample-v4.mp4)

These SwiftUI renders use synthetic footage at 2× backing scale. The arrows measure layout boxes in macOS points. Visible letters and symbols occupy less space. The left guide marks the shared inset for the tabs or the recording controls. The gallery has the additional card inset shown below.

| Component | Outer width | Usable width | Internal measurements in points |
| --- | ---: | ---: | --- |
| Recording bar | 404 | 386 | 9 on each side, 4 between controls, 26 × 40 drag grip, 32 × 34 icons and 82 × 34 Finish button |
| Standard sidebar | 316 | 292 | 12 on each side, four 70 × 46 tabs per row with 4 between them |
| Compact sidebar | 288 | 264 | 12 on each side, four 63 × 46 tabs per row with 4 between them |
| Standard background card | 292 | 268 | 12 on each side, three swatches of about 85 × 46 per row, 6 between them |
| Compact background card | 264 | 240 | 12 on each side, three 76 × 46 swatches per row, 6 between them |

The timer uses 14 pt monospaced type with an approximately 17 pt line box. Tabs use 11 pt labels in a 13 pt line box, 4 pt below a 17 pt icon box. Section headings use 12 pt semibold type in an approximately 15 pt line box. Their extra 4 pt inset places heading text slightly inside the controls. There are 8 pt between controls and 12 pt between cards.

The bar is 56 pt narrower and 12 pt shorter than the previous panel. Its grip moves it, and the eye hides it. The menu bar brings it back. The new Canvas view shows the nine choices and percentage presets together. Coast and 12% are the proposed defaults. The content fits inside the available frame at its original aspect ratio, so space on one axis can exceed the chosen minimum margin.

The native panel check verified the drag target, moved the test panel, checked its event bounds and restored its position. A two-second synthetic MP4 contained 120 frames. The 30.80-second playback benchmark averaged 59.8 fps in the offscreen preview renderer. A live capture still needs review for control exclusion, hand dragging, comfort of the camera movement and the amount of background visible in real footage.

## v5 · Screen recording access

Ayush reported that Pelora still blocked recording after he granted sharing permission. He did not give a sizing preference. These examples show the new permission flow at 556 × 600 pt.

[Previous launcher](launcher-before-v5.png) · [Recovery and one-time sharing](denied-v5.png) · [Screen sources available](allowed-v5.png)

The launcher keeps a 24 pt inset on either side, leaving 508 pt for the selector or the 76 pt picker help panel. Its 12 pt inner padding leaves 484 pt for the explanation. The 16 pt gap separates it from the input switches. The permission rows are 22 pt high with 4 pt gaps. Labels use 12 pt text and an estimated 15 pt line box. The 42 pt action stays fixed above a 16 pt bottom inset while the content scrolls at 556 × 510 pt.

The annotated native views use 2× backing scale. Arrows measure boxes in points. The test process could enumerate a display. The denied state is simulated to check the recovery controls without changing system permissions. A live user grant for the installed copy still needs confirmation.

## v6 · When the switch stays on

Ayush reported that System Settings kept the Pelora switch on while the recorder still asked for access. The system log showed that macOS was checking an older build’s signature. No new sizing preference was given.

[Earlier instructions](denied-v5.png) · [Recovery, 556 × 600](denied-v6.png) · [Compact recovery, 556 × 510](compact-v6.png)

The revised two-line explanation tells users how to replace the old entry and locate the current copy. It uses a 12 pt label and approximately 15 pt line boxes inside the 508 pt content column. The 24 pt shared inset, 22 pt permission row and 4 pt gaps are unchanged. At 510 pt high, the instructions scroll while the 42 pt recording action stays visible. Arrows on these 2× native renders indicate layout boxes in points.

The denial state was simulated for sizing. Review whether the short instructions make it clear that the existing entry can refer to an older build.

## v7 · Motion backgrounds

Ayush said the current backgrounds felt static and asked for the Dither, ASCII and Meadow animations from the design system’s Labs. He previously asked for more visible framing and clearer right-hand controls. He has not reviewed these sizes yet.

[Earlier gallery](canvas-v4.png) · [Dither, 1260 × 760](dither-v7.png) · [ASCII, 980 × 640](ascii-v7.png) · [Meadow, 980 × 640](meadow-v7.png)

The native SwiftUI examples use a two-second test film at 12% margin. The guides mark point measurements at 2× backing scale. The sidebar and card each have 12 pt side insets. The five background types have a 42 pt target with a 15 pt icon box, a 4 pt gap and an 11 pt label. The 36 pt family selector has a 4 pt inset around 28 pt buttons. Its labels use 14 pt medium type. The new family selector spans the same width as the previews below it.

| Window | Sidebar | Card | Usable | Each preview |
| --- | ---: | ---: | ---: | ---: |
| 1260 × 760 | 316 | 292 | 268 | about 85 × 50 |
| 980 × 640 | 288 | 264 | 240 | 76 × 50 |

The previews have 6 pt between them. A 4 pt gap separates each image from its 11 pt label in an approximately 14 pt line box. The speed, margin and blur rows each use 43 pt with 8 pt between rows. A test at 276 pt sidebar width exposed a clipped Gradient label. Its type can now shrink by up to 10% to fit. At the supported compact window size the margin presets and blur control remain visible.

The media checks compared only the borders in two frames from each 60 fps MP4. Drift, Ribbons and Daisies all moved outside the recording. Each preset also passed the seek, double-speed and still-frame checks.

## v8 · Clips and camera movement

Ayush found the sidebar hierarchy confusing and the earlier and later actions unclear. He asked for tooltips, dependable timeline controls and a steadier zoom that could travel between two points. He identified the sidebar and timeline as the main trouble spots. He has not given a preference on the revised dimensions.

[Before, three clips](rail-before-v8.png) · [Compact editor, 980 × 640](compact-v8.png) · [Standard editor, 1260 × 760](clips-v8.png) · [Camera options, 980 × 640](single-v8.png)

The numbered list matches the Film lane. The top row gives the count and total playing time. The clip name sits above duration and speed. When several clips are present the selected number labels the Up and Down controls. Record and Import share a separate footer. The one-clip example hides reordering. The Seek thumb aligns with the playhead below it.

| Window | Rail | Usable card width | Name and detail width | Inspector |
| --- | ---: | ---: | ---: | ---: |
| 980 × 640 | 184 | 160 | 106 | 288 |
| 1260 × 760 | 204 | 180 | 126 | 316 |

The native views use macOS points and 2× backing scale. Cards have a 12 pt outer inset, a 10 pt inner inset, a 26 pt number and an 8 pt gap before the text. Each 56 pt card contains a 13 pt semibold name with a roughly 16 pt line box and an 11 pt detail with a 13 pt line box, separated by 4 pt. The 6 pt gaps keep split clips together. The 32 pt move controls sit above the divider. Record and Import each occupy 36 pt with 8 pt between them.

The compact inspector gives the camera selector 240 pt before scrollbars. Three 44 pt high controls share this width with 4 pt gaps. A 12 pt explanation uses roughly 15 pt per line below them. In the live test window a persistent scrollbar used 17 pt of the inspector width. The pointer toggle worked through its visible track and label. The annotated reference captures omit the scrollbar.

The test film used synthetic media. The mouse checks exercised selection, both move directions and boundaries, undo and redo, splitting, deleting, trimming, scrubbing, all three camera modes, playback across a cut and all eight inspector tabs. Review how easy it is to find the selected clip after a move and whether Start & end holds the desired target on real recordings.

## v9 · Timeline icons and motion playback

Ayush reported that the editor stalled when he added motion behind a recording. He asked to replace the large labelled playback controls with icons. He has not reviewed the revised spacing yet.

[Previous controls](compact-v8.png) · [Playing, 980 × 640](compact-v9.png) · [Ready to play, 1260 × 760](clips-v9.png)

Play and Pause share the same filled control. A short divider separates playback from Split, Delete clip and Add zoom. The four controls have tooltips and accessible names. Space toggles playback and ⌘B splits at the playhead.

| Window in pt | Timeline width | Width after 16 pt side insets | Actions | Vertical gap between rows |
| --- | ---: | ---: | ---: | ---: |
| 980 × 640 | 506 | 474 | 177 | 6 |
| 1260 × 760 | 738 | 706 | 177 | 8 |

The native SwiftUI captures use a synthetic film at 2× backing scale. Each 15 pt medium SF Symbol sits in a 36 × 36 pt target with a 6 pt corner radius. Four 8 pt gaps separate the buttons and the 1 × 20 pt divider. The time readout uses 12 pt monospaced type in a roughly 15 pt line box. Seek stays 24 pt high and the film and zoom lanes stay 28 pt high. Review whether the scissors and magnifying glass are clear at a glance.

In a compact test window, mouse clicks reached all four actions. The Play control changed to Pause without moving the other controls. Split stayed disabled at the first frame and Add zoom stayed disabled at the end of the film.

### Editor playback check

A synthetic 3840 × 2160, 60 fps clip played in a 1260 × 760 offscreen editor on an M4 Pro. Each run measured 3.5 seconds of preview image updates at a 1024 px long edge with the Canvas inspector open. The offscreen test uses the editor’s timer. These figures measure delivery to the stage, so they exclude physical display refresh and export.

| Background | Before, fps | After, fps | Gaps over 25 ms before | Gaps over 25 ms after |
| --- | ---: | ---: | ---: | ---: |
| Static | 59.81 | 59.86 | 0 | 0 |
| Drift | 59.56 | 59.83 | 1 | 0 |
| Current | — | 60.08 | — | 0 |
| Eddy | — | 59.90 | — | 0 |
| Diffusion | — | 59.88 | — | 0 |
| Ribbons | — | 59.87 | — | 0 |
| Symbols | 59.90 | 59.92 | 2 | 0 |
| Daisies | 59.00 | 59.63 | 2 | 3 |
| Poppies | 58.21 | 59.87 | 4 | 0 |
| Night with 55% blur | 53.93 | 59.94 | 10 | 1 |

A dash marks an unmeasured baseline. The editor can reuse the most recent background when an effect misses its deadline. For Night with blur, 200 distinct background times supplied 210 preview frames. The media harness checks for motion along the left edge, repeatable backward seeks, zero speed and crop alignment when paused.

A separate test changed backgrounds every 0.45 seconds while the clip played. Across three runs the editor delivered 59.9 fps on average. The longest interval between video updates was 34 ms during these rapid changes. An incoming effect may take an extra frame to appear while the previous background remains visible.

## v10 · Live camera during a take

Ayush wants to record himself alongside the screen and see himself while recording. He chose a live camera over importing a second file and requested synthetic testing only. The active camera view uses a separate floating window. Moving it changes where the presenter sees it, and the Camera inspector sets the film’s layout. The default diameter and placement still need his review.

[Previous control bar](hud-v4.png) · [Preview on, 556 × 600](camera-v10.png) · [Preview off, 556 × 510](hidden-v10.png) · [Recording](recording-v10.png) · [Paused](paused-v10.png)

The setup window has 24 pt sides, a 508 pt input card and 14 pt inner insets, giving 480 pt of usable width. The leading 20 pt icon and 10 pt gap place each input label 68 pt from the window edge. The preview setting shares that label inset so its relationship to Camera stays clear. Its 24 pt switch row sits directly below the 42 pt Camera row. The 12 pt label and explanation use approximately 15 pt line boxes with a 4 pt gap above the explanation and 12 pt below. The footer stays accessible when the shorter window scrolls.

The two 556 × 300 reference sheets show the native views at 2× with a synthetic color chart. The 24 pt gap arranges them for measurement. During recording, the 176 pt circle starts 24 pt from the lower right of the selected display’s usable area and can move independently of the bar. The 2 pt ring sits inside the circle. The paused badge is 30 pt high with a 16 pt bottom inset. The 52 pt high bar grows from 404 to 440 pt to fit one 32 × 34 pt preview button and a 4 pt gap. The timer uses 14 pt monospaced type.

The test window used simulated authorization and an empty camera session. It checked the panel hit area, pointer exclusion, hide and restore, position retention, paused visibility and teardown. A changing synthetic camera track tested export. The physical camera stayed off.

## v11 · Voice and camera after recording

Ayush reported that his face was missing and his voice was inaudible when the editor opened after recording. The input labels now distinguish narration from Mac sound. If Camera is on and Microphone is off, a prompt offers to enable the mic or continue without voice. A new camera take starts visible. Hiding the live preview only changes the floating monitor. The latest controls still need Ayush’s review with his own devices.

[Previous setup](camera-v10.png) · [Voice setup](voice-v11.png) · [Mic level](meter-v11.png) · [Recorded track](sound-v11.png) · [Missing track](missing-v11.png)

The 556 × 600 pt setup keeps 24 pt side insets around the 508 pt input card. Its 14 pt inner padding leaves 480 pt. Each input row is 42 pt high. A 20 pt icon and 10 pt gap put the 13 pt labels 68 pt from the window edge, with a 12 pt status by each switch. Microphone access appears directly under its switch when required.

The microphone meter occupies 32 × 34 pt beside the timer with a 4 pt gap. The bar stays 52 pt high and grows from 440 to 476 pt when the camera and mic are both present. The chart and the four level bars use simulated inputs. The Audio inspector uses 12 pt card insets and a 12 pt status label. The message uses one 15 pt line at 316 pt and three lines at 288 pt when no microphone track is present. The remaining controls shift down by 30 pt without obscuring the volume slider.

## v12 · More room for the video

Ayush found the spacing on both sides uneven, especially in the right inspector. He wanted familiar actions to use icons, a larger preview and new films to start at 1920 × 1080. The new layout is ready for review. The thumbnail width and the balance between named settings and icon buttons are still open for his feedback.

[Before](before-v12.png) · [After](canvas-v12.png) · [Compact editor](compact-v12.png) · [Left sidebar](rail-v12.png) · [Right inspector](inspector-v12.png) · [Video with panels hidden](focus-v12.png) · [Recording controls](bar-v12.png)

The native SwiftUI measurements below use points, rounded to the nearest point, from 2× captures. The same synthetic source, Meadow background, margin, aspect and playhead were used for the before and after comparisons. Preview dimensions include the background around the footage. The 1920 × 1080 export size stays independent of the window.

| Editor and state | Clip sidebar | Inspector | Usable inspector width | Visible 16:9 preview |
| --- | ---: | ---: | ---: | ---: |
| 1260 × 760 before | 204 | 316 | 268 | 590 × 332 |
| 1260 × 760 after | 120 | 288 | 256 | 818 × 460 |
| 980 × 640 before | 184 | 288 | 240 | 419 × 236 |
| 980 × 640 after | 108 | 272 | 240 | 566 × 318 |
| 1260 × 760 with sidebars and tracks hidden | 0 | 0 | — | 1003 × 564 |

At 1260 × 760 the preview has about 92% more area with both sidebars visible. Removing empty Layout and Words lanes and reducing the old 32 pt minimum preview inset to 16 pt freed height as well as width. The two lanes appear as soon as the film has camera layouts or captions. With the tracks collapsed, the editor keeps 36 pt playback buttons and a 24 pt seek target.

The left sidebar and right toolbar share a 52 pt header. The clip list uses 12 pt insets and 96 × 54 pt thumbnails, or 84 × 47 pt in a compact window. Clip numbers and durations use 11 pt type on 14 pt lines. Clips with masks or privacy effects use a film symbol to keep the unfiltered image out of the sidebar. Reorder, record and import have 36 pt targets. The floating recorder uses a 36 × 34 pt stop control. Its 52 pt high bar measures 394 pt with the microphone indicator and no camera control.

The inspector uses 16 pt side insets. At the compact width, dropping the nested card padding keeps the full 240 pt control width even though the panel is 16 pt narrower. Eight 32 pt high icons occupy a single row. The 44 pt disclosures use 14 pt semibold text. Controls are 12 pt apart with 16 pt below each group. A slider label takes 15 pt, followed by a 4 pt gap and a 24 pt target. That shorter gap keeps the label and value visually attached to their own slider.

The checks covered all eight tabs, both sidebar toggles, seeking with tracks hidden, clip ordering, undo and redo, trimming, playback, zoom selection, background presets and the optional caption and layout lanes. The capture used synthetic video, muted playback and simulated input levels.

## v13 · Dashboard and direct video import

Ayush said recording worked, but opening Pelora felt like the only way into the editor was through a new recording. Import was hard to find in the setup header. The dashboard now puts import first and keeps both recording and saved films one click away. The new launch screen still needs Ayush’s review for discoverability.

[Previous setup](voice-v11.png) · [Dashboard with recent films](dashboard-v13.png) · [Compact import error](dashboard-compact-v13.png) · [Editor Home button](home-v13.png) · [Return from recording setup](dashboard-return-v13.png)

| SwiftUI content size | Side inset | Usable width | Import target | Recent list height |
| --- | ---: | ---: | ---: | ---: |
| 760 × 580 | 32 | 696 | 696 × 200 | 212 |
| 580 × 480 with error | 32 | 516 | 516 × 200 | 56 |

All figures are macOS points from native content views rendered at 2×. The guides measure layout boxes. Text ink is smaller than the line height. The 30 pt serif wordmark and the two 36 pt actions share a 40 pt header. The 20 pt gaps separate the header, import area and recent films. Within the import target, 12 pt gaps connect the artwork to the 36 pt button and its 13 pt helper on a 16 pt line.

Each 48 pt recent row has 12 pt inner padding on both sides, leaving 672 pt at the default width. A 14 pt title on a 17 pt line shares the row with a 12 pt modification date on a 15 pt line. The list scrolls separately, so the 36 pt error plus a 20 pt gap still leaves one full row at minimum size.

The editor retains its 52 pt toolbar and 12 pt inset. The 36 pt Home button sits 4 pt from the Clips control. Recording setup keeps its 24 pt inset. These examples use synthetic films, simulated permission states and no device input. The offscreen click checks covered import, append, save, reopening a recent film and navigating both ways through recording setup. They substituted a synthetic selection for the system file picker.

## v14 · Motion, pointer, timeline, privacy and audio

Ayush asked for more motion styles and variations, cursor choices and finer sizing. He also wanted room for the video, smoother playback and controls he could identify quickly. Earlier, he could not hear his voice after recording. The new mix controls separate voice from app sound when the take has a microphone track. These examples are ready for review. Ayush has not rated the revised spacing.

| Native example | Before | Available width | What changed |
| --- | --- | --- | --- |
| [Six Meadow choices](motion-v14.png) | [Canvas](canvas-v12.png) | 256 pt inside 288 pt | A 32 pt collection menu shares a 36 pt row with star and shuffle buttons. The grid has three columns with 6 pt gutters and 8 pt between rows. |
| [Pointer at 200%](pointer-v14.png) | [Inspector](inspector-v12.png) | 240 pt inside 272 pt | A 96 pt demo, two rows of six shapes and a 28 pt row for four sizes and reset. |
| [Timeline at 2×](timeline-v14.png) | [Compact editor](compact-v12.png) | 566 pt with 510 pt for time | Loop and scale fit the 36 pt transport row. The 24 pt seek bar keeps the whole film in view while the lanes zoom. |
| [Custom phrases](phrases-v14.png) | [Earlier inspector](inspector-v12.png) | 240 pt inside 272 pt | A 56 pt input and two 116 × 32 pt actions separated by 8 pt leave room for the review reminder. |
| [Film mix](mix-v14.png) | [Earlier sound controls](sound-v11.png) | 240 pt inside 272 pt | Separate clip and film headings distinguish the selected clip from both source levels. |

The 2× SwiftUI captures use macOS points and synthetic inputs. The 16 pt side insets leave the preview at 818 × 460 pt in the 1260 × 760 editor and 566 × 318 pt at 980 × 640. Dotted lines mark alignment. Light guides meet the measured control boxes.

The 11 pt motion names sit on 14 pt lines, 4 pt below each 44 pt thumbnail. The six 36 pt pointer targets in each compact row use 4 pt gutters and leave 4 pt for rounding and flexible columns. At 12 pt, slider labels take 15 pt of height with a 4 pt gap before the 24 pt target. The 12 pt group gaps keep the size choices closer to their slider than to the next switch. Each 14 pt section heading sits in a 44 pt row. The phrase field uses 13 pt text. Its 12 pt helper wraps to two 15 pt lines.

Offscreen input checks covered shape overrides, the size limits and reset, selecting a motion variation, shuffle, loop, selecting clips at two scales, clearing phrases and changing the two audio levels independently. The preview and export checks used synthetic video and tones.

## v15 · Hover help for the header and inspector

Ayush said the tools at the top right were hard to identify and asked for tooltips explaining each action. The [previous editor](timeline-v14.png) depended on macOS help, and the inspector tabs supplied only a name. The new tips give an action or tool name, a description and a shortcut where available. Undo, Redo and Export explain unavailable states. Ayush has not reviewed the hover delay or text density yet.

| Native example | Button height | Tooltip width | Inner width | Window edge clearance |
| --- | ---: | ---: | ---: | ---: |
| [Privacy at 980 × 640](tooltip-inspector-v15.png) | 32 | 224 | 200 | 12 |
| [Export at 1260 × 760](tooltip-header-v15.png) | 36 | 224 | 200 | 12 |

All dimensions are macOS points from 2× SwiftUI captures of synthetic films. The guides measure layout boxes. The dotted line marks the shared text inset 12 pt inside the tooltip. Both examples have a 6 pt gap below the control and 9 pt vertical padding. The 12 pt semibold heading and 12 pt regular explanation use 15 pt lines separated by 4 pt. Two lines of explanation give a total height of 67 pt. The inspector buttons measure 30 × 32 pt in the compact window and 32 × 32 pt in the wide one. The 2 pt gaps keep eight buttons in the row.

The original toolbar and stage sizes stay fixed. A 240 ms hover delay avoids showing every tip when moving across the row. The bubble shifts left near the window edge, takes no clicks and closes on exit, click, key press, scrolling or loss of window focus. Offscreen tests checked both sizes, the rightmost tab, cancelled hovers, disabled Undo and Export, and clicking through to all eight tabs.

## v16 · Paused screen detail

Ayush reported that screen recordings looked blurry even when paused. The [same paused frame before and after](preview-quality-v16.png) uses a synthetic 3840 × 2160 recording at 0.125 seconds. Both crops show 600 × 364 pixels at their original scale. Open the image at 100% and compare the small labels, row dividers and navigation text. The remaining review is legibility in Ayush’s own recordings.

The [measured 1260 × 760 pt editor](preview-v16.png) keeps the same controls and usable area. The center column is 850 pt wide, with 16 pt side insets. The preview and Play button share the 137 pt left edge. Inside the 818 × 460 pt preview, the film’s 12% margin leaves about 350 pt of screen height. Guides measure layout boxes rounded to points. The 12 pt inspector labels use 15 pt lines. The inset around the editor stays independent of the margin inside the film.

| Stage size in points | Display scale | Previous paused pixels | Updated paused pixels |
| --- | ---: | ---: | ---: |
| 818 × 460 | 1× | 1280 × 720 | 818 × 460 |
| 818 × 460 | 2× | 1280 × 720 | 1636 × 920 |
| 1280 × 720 | 2× | 1280 × 720 | 2560 × 1440 |

The 2× window previously enlarged a 720p image and could place the sampled recording between pixels. Pelora now samples the visible source region at the fitted pixel size and aligns it once. Overlays use film coordinates so changing the preview resolution keeps their placement stable. Paused previews have a 3840 × 2160 pixel budget. Playback starts with a 1920 × 1080 pixel budget and can step down and recover as render time changes. The same pixel counts apply to portrait and square projects. These limits leave the export settings alone.

The synthetic checks cover display changes at a fixed playhead, one-pixel lines with a fractional margin, crop orientation, 60 fps timestamps, motion backgrounds, camera layouts and all four ProRes profiles. No personal footage was used.

## v17 · Export and audio controls

Ayush asked for a complete functional audit. The audit found that the GIF sheet displayed the movie frame rate, ProRes showed an unused quality selector, and the Music section still said Add after a track was attached. These findings come from the audit. The revised controls still await Ayush’s review.

| Native example | Outer width | Usable width | Change |
| --- | ---: | ---: | --- |
| [Previous GIF sheet](gif-before-v17.png) and [updated GIF sheet](gif-v17.png) | 440 pt | 392 pt | The rate reflects encoder limits. Removing the misleading size estimate saves 26 pt. |
| [ProRes 422](prores-v17.png) | 440 pt | 392 pt | The profile controls quality. The sheet is 69 pt shorter. |
| [Previous music row](music-before-v17.png) and [music attached](music-after-v17.png) | 288 pt | 256 pt | Replace and Remove share the original 32 pt row. |

The export sheets have 24 pt insets. A 12 pt label uses a 15 pt line box, then a 6 pt gap before the 36 pt menu. The 12 pt gaps between groups make each label sit closer to its own control. In the 1260 × 848 pt editor, the audio inspector has 16 pt side insets. The row uses 208 pt for Replace, 8 pt for the gap and 40 pt for Remove. Measurements follow layout boxes in 2× SwiftUI renders of a generated film. The dotted line marks the shared left inset.

## v18 · Resizable editor panels

Ayush asked for control over the widths of Clips and the inspector and the height of the layers below the preview. The existing layout provided two fixed sets of widths. It grew the timeline automatically as tracks appeared. The new layout keeps those defaults until a divider moves. The grip size and panel limits are initial choices awaiting Ayush’s review.

| Rendered editor | Clips | Preview column | Width inside stage insets | Inspector | Timeline |
| --- | ---: | ---: | ---: | ---: | ---: |
| [Before, 1260 × 760](panels-before-v18.png) | 120 pt | 850 pt | 818 pt | 288 pt | 184 pt |
| [After dragging, 1260 × 760](panels-v18.png) | 192 pt | 706 pt | 674 pt | 360 pt | 262 pt |
| [Minimum widths, 980 × 640](panels-compact-v18.png) | 96 pt | 626 pt | 594 pt | 256 pt | 150 pt |

These are 2× SwiftUI renders of the same synthetic film. The dotted line marks the 16 pt inset shared by the preview and the first playback button. Each panel divider takes up 1 pt. The hit area extends 5 pt into each neighboring panel, so the pointer can catch it without adding empty space between columns. The idle grip measures 32 × 3 pt and grows to 44 × 5 pt on hover. The inspector uses 16 pt side insets. Clip posters use 12 pt side insets.

Clips can span 96 to 320 pt and the inspector can span 256 to 460 pt when the center column has at least 524 pt left. The timeline starts at 150 pt at its shortest and leaves at least 224 pt for the stage. Its 36 pt controls and 24 pt seek row stay 6 pt apart. Larger panels give each track more height. Smaller panels let the tracks scroll. The editor stores these choices locally and double-clicking one divider restores its automatic size.
