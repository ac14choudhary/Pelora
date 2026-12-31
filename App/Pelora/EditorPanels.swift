import SwiftUI

/// Window preferences live outside the film, its edit history and its export settings.
@MainActor @Observable
final class EditorPanels {
    enum Panel: String {
        case clips = "Clips"
        case inspector = "Inspector"
        case timeline = "Timeline"
    }

    private let defaults: UserDefaults?
    private static let key = "pelora.editor.panelSizes"
    private var sizes: [String: CGFloat]

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        sizes = defaults?.dictionary(forKey: Self.key) as? [String: CGFloat] ?? [:]
    }

    subscript(panel: Panel) -> CGFloat? {
        get { sizes[panel.rawValue] }
        set { sizes[panel.rawValue] = newValue }
    }

    func save() {
        defaults?.set(sizes, forKey: Self.key)
    }
}

struct EditorLayout {
    static let divider: CGFloat = 1
    private static let minClips: CGFloat = 96
    static let maxClips: CGFloat = 320
    private static let maxInspector: CGFloat = 460
    private static let minInspector: CGFloat = 256
    private static let minCenter: CGFloat = 524
    private static let minPreview: CGFloat = 224

    let clips: CGFloat
    let inspector: CGFloat
    let timeline: CGFloat
    let clipsRange: ClosedRange<CGFloat>
    let inspectorRange: ClosedRange<CGFloat>
    let timelineRange: ClosedRange<CGFloat>

    @MainActor
    init(size: CGSize, model: AppModel, compact: Bool) {
        let panels = model.panels
        let available = floor(size.width) - Self.minCenter
            - (model.showsClips ? Self.divider : 0) - (model.showsInspector ? Self.divider : 0)
        let left = model.showsClips ? Self.minClips : 0
        let right = model.showsInspector ? Self.minInspector : 0
        var a = model.showsClips ? min(Self.maxClips, max(left, panels[.clips] ?? (compact ? 108 : 120))) : 0
        var b = model.showsInspector ? min(Self.maxInspector, max(right, panels[.inspector] ?? (compact ? 272 : 288))) : 0
        // Fit both panels without overwriting the preferred sizes on a smaller display.
        // Keep a default panel at its natural width before shrinking it.
        let excess = a + b - available
        if excess > 0 {
            let share = panels[.clips] == nil ? 0 : (panels[.inspector] == nil ? 1 : (a - left) / max(1, a + b - left - right))
            let reduction = min(a - left, max(excess - (b - right), (excess * share).rounded()))
            a -= reduction
            b = max(right, available - a)
        }
        clips = a
        inspector = b
        clipsRange = Self.minClips...max(Self.minClips, min(Self.maxClips, available - b))
        inspectorRange = Self.minInspector...max(Self.minInspector, min(Self.maxInspector, available - a))

        let natural = TimelinePane.defaultHeight(compact: compact, trackCount: TimelinePane.trackCount(for: model))
        timelineRange = 150...max(150, floor(size.height - Self.minPreview - Self.divider))
        timeline = min(timelineRange.upperBound, max(timelineRange.lowerBound, panels[.timeline] ?? natural))
    }

    @MainActor
    func resize(_ panel: EditorPanels.Panel, to value: CGFloat?, panels: EditorPanels, finished: Bool) {
        if let value {
            // If the window already constrained both panels, start the drag from
            // their visible widths. Moving one edge must not move the other.
            if panel == .clips, inspector > 0, let old = panels[.inspector], old > inspector {
                panels[.inspector] = inspector
            }
            if panel == .inspector, clips > 0, let old = panels[.clips], old > clips {
                panels[.clips] = clips
            }
            panels[panel] = value
        } else {
            panels[panel] = nil
        }
        if finished { panels.save() }
    }
}

struct EditorWorkspace: View {
    let model: AppModel

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let compact = size.width < 1240
            let layout = EditorLayout(size: size, model: model, compact: compact)
            HStack(spacing: 0) {
                if model.showsClips {
                    TakeRail(model: model).frame(width: layout.clips)
                    PeloraTheme.line.frame(width: EditorLayout.divider)
                }
                VStack(spacing: 0) {
                    StagePreview(model: model)
                    PeloraTheme.line.frame(height: EditorLayout.divider)
                    TimelinePane(model: model, compact: compact)
                        .frame(height: model.showsTimelineTracks ? layout.timeline : nil)
                }
                .overlay(alignment: .bottom) {
                    if model.showsTimelineTracks {
                        handle(.timeline, layout, size: layout.timeline, range: layout.timelineRange)
                            .frame(height: 11)
                            .padding(.horizontal, 5)
                            .offset(y: 5 - layout.timeline)
                    }
                }
                if model.showsInspector {
                    PeloraTheme.line.frame(width: EditorLayout.divider)
                    InspectorPane(model: model).frame(width: layout.inspector)
                }
            }
            .overlay(alignment: .leading) {
                if model.showsClips {
                    handle(.clips, layout, size: layout.clips, range: layout.clipsRange)
                        .frame(width: 11).offset(x: layout.clips - 5)
                }
            }
            .overlay(alignment: .trailing) {
                if model.showsInspector {
                    handle(.inspector, layout, size: layout.inspector, range: layout.inspectorRange)
                        .frame(width: 11).offset(x: 5 - layout.inspector)
                }
            }
        }
    }

    private func handle(_ panel: EditorPanels.Panel, _ layout: EditorLayout,
                        size: CGFloat, range: ClosedRange<CGFloat>) -> some View {
        PanelDivider(panel: panel, size: size, range: range) { value, finished in
            layout.resize(panel, to: value, panels: model.panels, finished: finished)
        }
    }
}
