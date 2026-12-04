/// Cuántas horas tarda cada proceso a 21 °C según el inóculo (spec §7.4). Interpolación lineal
/// sobre `log2(inóculo)`, extrapolando con la pendiente del tramo extremo.
public enum ReferenceCurves {
    /// Horas a 21 °C. `.dryYeast` se trata como levadura fresca con el inóculo × 3.
    public static func hoursAt21(_ process: FermentationProcess, inoculum: Double) -> Double {
        switch process {
        case .refresh(let kind):
            return curve(kind == .ryeStarter ? refreshRye : refreshWheat, inoculum)
        case .yeastPreferment:
            return curve(yeastPreferment, inoculum)
        case .bulk(let kind):
            return bulk(kind, inoculum)
        case .finalProof(let kind):
            let ratio = (kind == .freshYeast || kind == .dryYeast) ? 0.54 : 0.35
            return ratio * bulk(kind, inoculum)
        case .moldProof:
            return curve(moldProof, inoculum)
        }
    }

    private static func bulk(_ kind: FermentKind, _ inoculum: Double) -> Double {
        switch kind {
        case .wheatStarter, .ryeStarter: curve(bulkWheat, inoculum)
        case .freshYeast: curve(bulkFresh, inoculum)
        case .dryYeast: curve(bulkFresh, inoculum * 3)
        case .yeastPreferment: 3
        }
    }

    private static let refreshWheat: [(Double, Double)] = [(1, 4.7), (0.5, 6.1), (0.2, 8), (0.1, 10)]
    private static let refreshRye: [(Double, Double)] = [(1, 4), (0.5, 6), (0.2, 10.5), (0.1, 13)]
    private static let yeastPreferment: [(Double, Double)] = [(0.015, 3.5), (0.005, 8), (0.001, 12)]
    private static let bulkWheat: [(Double, Double)] = [(0.4, 3.5), (0.26, 4.5), (0.2, 5.2), (0.15, 6), (0.1, 7)]
    private static let bulkFresh: [(Double, Double)] = [(0.02, 1.95), (0.01, 3.1), (0.004, 4.2)]
    private static let moldProof: [(Double, Double)] = [(0.5, 2.8), (0.3, 4)]

    /// Para que una extrapolación disparatada no dé horas nulas o negativas.
    private static let minimumHours = 0.25

    private static func curve(_ table: [(Double, Double)], _ inoculum: Double) -> Double {
        let points = table.map { (x: log2Value($0.0), y: $0.1) }.sorted { $0.x < $1.x }
        let hours = interpolate(points, at: log2Value(inoculum.isFinite && inoculum > 0 ? max(inoculum, 1e-6) : 1e-6), extrapolate: true)
        return max(hours, minimumHours)
    }
}
