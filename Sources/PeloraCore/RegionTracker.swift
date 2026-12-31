import Foundation

public struct DetectedRegion: Equatable, Sendable {
    public var rect: Rect2
    public var label: String

    public init(rect: Rect2, label: String) {
        self.rect = rect
        self.label = label
    }
}

public struct RegionSample: Equatable, Sendable {
    public var time: Double
    public var regions: [DetectedRegion]

    public init(time: Double, regions: [DetectedRegion]) {
        self.time = time
        self.regions = regions
    }
}

/// Links detections across sampled frames so a mask follows text or a face as it moves.
public enum RegionTracker {
    public static func masks(
        takeID: UUID,
        samples: [RegionSample],
        hold: Double = 0.28,
        blur: Bool = true
    ) -> [MaskRegion] {
        let ordered = samples.sorted { $0.time < $1.time }
        var tracks: [[(time: Double, region: DetectedRegion)]] = []

        for sample in ordered {
            var used = Set<Int>()
            for region in sample.regions {
                var bestIndex: Int?
                var bestScore = 0.0
                for (index, track) in tracks.enumerated() where !used.contains(index) {
                    guard let last = track.last, last.time < sample.time,
                          sample.time - last.time <= hold * 2.2 else { continue }
                    guard last.region.label == region.label else { continue }
                    let score = iou(last.region.rect, region.rect)
                    let close = centerDistance(last.region.rect, region.rect) < 0.22
                    if score > bestScore && score > (close ? 0.05 : 0.18) {
                        bestScore = score
                        bestIndex = index
                    }
                }
                if let bestIndex {
                    tracks[bestIndex].append((sample.time, region))
                    used.insert(bestIndex)
                } else {
                    tracks.append([(sample.time, region)])
                }
            }
        }

        var masks: [MaskRegion] = []
        for track in tracks {
            for (index, item) in track.enumerated() {
                let next = index + 1 < track.count ? track[index + 1] : nil
                let end = next?.time ?? item.time + hold
                // Keep the space between consecutive observations obscured.
                // Otherwise a moving face can peek out of a static mask.
                var rect = item.region.rect
                if let other = next?.region.rect {
                    let x = min(rect.minX, other.minX), y = min(rect.minY, other.minY)
                    rect = Rect2(x: x, y: y, width: max(rect.maxX, other.maxX) - x,
                                 height: max(rect.maxY, other.maxY) - y)
                }
                masks.append(
                    MaskRegion(
                        takeID: takeID,
                        sourceStart: max(0, item.time - 0.04),
                        sourceEnd: max(item.time + 0.05, end),
                        rect: rect.insetBy(dx: -0.006, dy: -0.006),
                        label: item.region.label,
                        blur: blur
                    )
                )
            }
        }
        return masks
    }

    public static func iou(_ a: Rect2, _ b: Rect2) -> Double {
        let x0 = max(a.minX, b.minX)
        let y0 = max(a.minY, b.minY)
        let x1 = min(a.maxX, b.maxX)
        let y1 = min(a.maxY, b.maxY)
        let overlap = max(0, x1 - x0) * max(0, y1 - y0)
        let union = a.width * a.height + b.width * b.height - overlap
        guard union > 0 else { return 0 }
        return overlap / union
    }

    private static func centerDistance(_ a: Rect2, _ b: Rect2) -> Double {
        let dx = a.midX - b.midX
        let dy = a.midY - b.midY
        return (dx * dx + dy * dy).squareRoot()
    }
}
