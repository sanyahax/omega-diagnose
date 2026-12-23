import Foundation

/// Tells rich from lean by the lambda sensor's voltage over the last readings.
///
/// A narrow-band sensor only says on which side of the ideal mixture the engine is running, and with
/// the control loop closed it swings from one side to the other all the time. So the single reading
/// says little; the share of rich readings among the last ones says more. Thresholds are in steps of
/// the control unit's converter (0–255 for 0–5 V), measured on a 1993 Omega A: a working sensor swung
/// between about 5 and 175, a cold one rested near 92.
public final class MixtureTracker {
    public static let window = 15
    /// About 450 mV at the sensor: at or above is rich, below is lean.
    public static let richFrom = 112
    /// A sensor that is cold or missing stays between this and `richFrom`.
    public static let restFrom = 77

    private var samples: [Int] = []

    public init() {}

    public func reset() { samples.removeAll() }

    /// Takes one reading of the sensor and says what the last ones add up to.
    public func reading(raw: Int, running: Bool, warmIdle: Bool) -> Reading {
        let target = L("Soll wechselnd (warm, Leerlauf)")
        guard running else {
            samples.removeAll()
            return Reading(id: "mixture", name: L("Gemisch"), value: "–", unit: "", raw: L("Motor aus"), target: target)
        }
        samples.append(raw)
        if samples.count > Self.window { samples.removeFirst(samples.count - Self.window) }
        let count = samples.count
        let rich = samples.filter { $0 >= Self.richFrom }.count
        if count >= 5 && samples.allSatisfy({ $0 >= Self.restFrom && $0 < Self.richFrom }) {
            return Reading(id: "mixture", name: L("Gemisch"), value: "–", unit: "",
                           raw: L("Sonde nicht aktiv: Spannung bleibt am Ruhewert"),
                           target: target, inTarget: warmIdle ? false : nil)
        }
        // With the loop closed about half the readings are rich; one side all the time is not regulation.
        let regulating = rich * 5 >= count && rich * 5 <= count * 4
        return Reading(id: "mixture", name: L("Gemisch"), value: raw >= Self.richFrom ? L("fett") : L("mager"), unit: "",
                       raw: L("fett in %@ von %@ Messungen", "\(rich)", "\(count)"),
                       target: target, inTarget: warmIdle && count >= 8 ? regulating : nil)
    }
}
