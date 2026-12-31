import Foundation
import PeloraCore

extension AppModel {
    func zoomTimeline(to scale: Double) {
        guard !busy, workspace == .editor else { return }
        showsTimelineTracks = true
        viewport.zoom(to: scale, around: playhead / max(document.timeline.outputDuration, 0.001))
    }

    func stepFrame(_ direction: Int) {
        guard !busy, workspace == .editor else { return }
        let spec = document.export
        let fps = spec.format == .gif ? spec.gifFrameRate : spec.fps
        seek(to: playhead + Double(direction) / Double(max(1, fps)))
    }

    func copyClipSettings(_ clip: Clip) {
        copiedClip = clip
        statusMessage = "Copied speed, volume and pointer visibility."
    }

    func pasteClipSettings(to id: UUID) {
        guard !busy, let settings = copiedClip,
              let i = document.timeline.clips.firstIndex(where: { $0.id == id }) else { return }
        stopPlayback()
        checkpoint()
        playhead = document.changeSpeeds(of: [id], to: settings.speed, playhead: playhead)
        document.timeline.clips[i].volume = settings.volume
        document.timeline.clips[i].hideCursor = settings.hideCursor
        statusMessage = "Applied settings to clip \(i + 1)."
    }

    func applySpeedToAll(_ clip: Clip) {
        guard !busy, document.timeline.clips.contains(where: { $0.speed != clip.speed }) else { return }
        stopPlayback()
        checkpoint()
        let ids = Set(document.timeline.clips.map(\.id))
        playhead = document.changeSpeeds(of: ids, to: clip.speed, playhead: playhead)
        statusMessage = "Applied this speed to all clips. Press ⌘Z to undo."
    }

    func copyZoom(_ zoom: ZoomSegment) {
        copiedZoom = zoom
        statusMessage = "Copied zoom. Move the playhead and choose Paste zoom."
    }

    func pasteZoom() {
        guard let source = copiedZoom, canAddZoom,
              let moment = document.timeline.locate(outputTime: playhead) else { return }
        let start = moment.sourceTime
        let end = min(start + source.duration, moment.clip.sourceEnd)
        guard !document.zooms.contains(where: {
            $0.takeID == moment.clip.takeID && $0.enabled && (!$0.generated || document.zoomSettings.enabled)
                && $0.sourceEnd > start && $0.sourceStart < end
        }) else {
            statusMessage = "Choose a gap between zooms to paste here."
            return
        }
        stopPlayback()
        checkpoint()
        let movable = document.take(id: moment.clip.takeID)?.cursor.hasPointerTrack == true
        let zoom = ZoomSegment(takeID: moment.clip.takeID, sourceStart: start,
                               sourceEnd: end, scale: source.scale,
                               focus: movable ? source.focus : .pinned,
                               pinnedPoint: source.pinnedPoint, generated: false)
        document.zooms.append(zoom)
        previewZoom(zoom.id)
        statusMessage = "Pasted a zoom at the playhead."
    }

    func applyZoomScaleToAll(_ zoom: ZoomSegment) {
        guard !busy, !document.zooms.isEmpty else { return }
        stopPlayback()
        checkpoint()
        document.zoomSettings.scale = zoom.scale
        for i in document.zooms.indices { document.zooms[i].scale = zoom.scale }
        statusMessage = "Applied magnification to all zooms. Focus points and timing are unchanged."
    }
}
