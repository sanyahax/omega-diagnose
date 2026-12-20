import Combine
import CoreBluetooth
import Foundation

/// Picks up the readings the iPad app sends over Bluetooth LE.
/// One instance serves the phone screen and the CarPlay screen.
final class RelayReceiver: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    static let shared = RelayReceiver()

    enum Link: Equatable {
        case unavailable(String)
        case searching
        case connected
    }

    @Published private(set) var link = Link.searching
    @Published private(set) var frame: RelayFrame?
    /// True when the iPad is connected but has sent nothing for a while (its app is not in front, say).
    @Published private(set) var stale = false

    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var assembler = RelayAssembler()
    private var lastFrame = Date.distantPast
    private var timers: [Timer] = []

    private override init() {
        super.init()
        if ProcessInfo.processInfo.arguments.contains("-demo") {
            startDemo()
        } else {
            central = CBCentralManager(delegate: self, queue: .main)
        }
        timers.append(Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self else { return }
            let late = self.link == .connected && Date().timeIntervalSince(self.lastFrame) > 6
            if late != self.stale { self.stale = late }
        })
    }

    /// The readings worth showing: only while the iPad really is talking to the control unit.
    var readings: [RelayReading] {
        guard link == .connected, !stale, let frame, frame.state == .connected else { return [] }
        return frame.readings
    }

    /// The title line: the car's name once the iPad recognised the control unit.
    var title: String {
        guard link == .connected, !stale, let frame, frame.state == .connected else { return "OPEL OMEGA" }
        return frame.title ?? "OPEL OMEGA"
    }

    /// One line that says where the chain iPhone – iPad – control unit stands.
    var headline: String {
        switch link {
        case .unavailable(let reason): return reason
        case .searching: return L("Suche iPad …")
        case .connected:
            guard let frame, !stale else { return L("iPad sendet keine Werte") }
            switch frame.state {
            case .idle: return L("iPad ist nicht mit dem Auto verbunden")
            case .connecting: return L("Steuergerät wird geweckt …")
            case .failed: return L("Keine Verbindung zum Steuergerät")
            case .connected: return L("Verbunden")
            }
        }
    }

    private func take(_ chunk: Data) {
        guard let frame = assembler.add(chunk) else { return }
        lastFrame = Date()
        stale = false
        self.frame = frame
    }

    private func search() {
        guard let central, central.state == .poweredOn else { return }
        peripheral = nil
        frame = nil
        link = .searching
        central.scanForPeripherals(withServices: [Relay.service])
    }

    // MARK: CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn: search()
        case .poweredOff: link = .unavailable(L("Bluetooth ist ausgeschaltet"))
        case .unauthorized: link = .unavailable(L("Bluetooth ist für diese App nicht erlaubt"))
        case .unsupported: link = .unavailable(L("Bluetooth fehlt auf diesem Gerät"))
        default: break
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        central.stopScan()
        self.peripheral = peripheral
        peripheral.delegate = self
        central.connect(peripheral)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.discoverServices([Relay.service])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        search()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        search()
    }

    // MARK: CBPeripheralDelegate

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let service = peripheral.services?.first(where: { $0.uuid == Relay.service }) else {
            central?.cancelPeripheralConnection(peripheral)
            return
        }
        peripheral.discoverCharacteristics([Relay.frames], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let frames = service.characteristics?.first(where: { $0.uuid == Relay.frames }) else {
            central?.cancelPeripheralConnection(peripheral)
            return
        }
        peripheral.setNotifyValue(true, for: frames)
        lastFrame = Date()
        link = .connected
    }

    func peripheral(_ peripheral: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        // The iPad app was restarted and published its service anew.
        central?.cancelPeripheralConnection(peripheral)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        if let chunk = characteristic.value { take(chunk) }
    }

    // MARK: Demo (launch argument -demo)

    /// Made-up readings, sent through the same splitting and joining as the real ones.
    private func startDemo() {
        link = .connected
        var number: UInt8 = 0
        timers.append(Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            number &+= 1
            let rpm = 840 + Int.random(in: -20...20)
            let frame = RelayFrame(state: .connected, title: "OPEL OMEGA A 2.0i", readings: [
                RelayReading(id: "rpm", name: "Drehzahl", value: "\(rpm)", unit: "1/min", target: "800–900", inTarget: true),
                RelayReading(id: "coolant", name: "Kühlmitteltemperatur", value: "88", unit: "°C", target: "80–110", inTarget: true),
                RelayReading(id: "battery", name: "Batteriespannung", value: "13,9", unit: "V", target: "13,0–14,5", inTarget: true),
                RelayReading(id: "lambda", name: "Lambdasonde", value: "920", unit: "mV", target: "100–900 wechselnd", inTarget: false),
                RelayReading(id: "inj", name: "Einspritzzeit", value: "2,6", unit: "ms", target: nil, inTarget: nil),
            ])
            for chunk in frame.chunks(number: number, size: 182) { self?.take(chunk) }
        })
    }
}
