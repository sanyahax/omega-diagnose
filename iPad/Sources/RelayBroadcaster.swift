import Combine
import CoreBluetooth
import Foundation
import KW71

/// Offers the current readings over Bluetooth LE so the iPhone app can show them in CarPlay.
/// The app must stay in the foreground for this; iPadOS stops the USB polling otherwise anyway.
final class RelayBroadcaster: NSObject, ObservableObject, CBPeripheralManagerDelegate {
    /// How many iPhones are listening.
    @Published private(set) var listeners = 0
    /// nil while Bluetooth is usable, otherwise why it is not.
    @Published private(set) var problem: String?

    private var manager: CBPeripheralManager!
    private var characteristic: CBMutableCharacteristic?
    private var centrals: [CBCentral] = []
    /// Chunks of the frame on its way out.
    private var pending: [Data] = []
    /// The newest frame not yet started; older ones are skipped, not queued.
    private var waiting: RelayFrame?
    private var last: RelayFrame?
    private var number: UInt8 = 0
    private var feed: AnyCancellable?

    override init() {
        super.init()
        manager = CBPeripheralManager(delegate: self, queue: .main)
    }

    /// Sends every change of the model's status and readings, at most twice a second.
    func follow(_ model: PadModel) {
        feed = model.$status.combineLatest(model.$readings, model.$idStrings)
            .throttle(for: .milliseconds(500), scheduler: DispatchQueue.main, latest: true)
            .sink { [weak self] status, readings, ids in
                self?.send(RelayFrame(state: status.relayState,
                                      title: status == .connected ? Vehicle.title(idStrings: ids) : nil,
                                      readings: readings.map(RelayReading.init)))
            }
    }

    func send(_ frame: RelayFrame) {
        last = frame
        guard !centrals.isEmpty else { return }
        waiting = frame
        pump()
    }

    private func pump() {
        guard let characteristic else { return }
        while true {
            if pending.isEmpty {
                guard let frame = waiting else { return }
                waiting = nil
                number &+= 1
                let size = centrals.map(\.maximumUpdateValueLength).min() ?? 20
                pending = frame.chunks(number: number, size: size)
                if pending.isEmpty { return }
            }
            // false means the transmit queue is full; peripheralManagerIsReady calls back.
            guard manager.updateValue(pending[0], for: characteristic, onSubscribedCentrals: nil) else { return }
            pending.removeFirst()
        }
    }

    // MARK: CBPeripheralManagerDelegate

    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        switch peripheral.state {
        case .poweredOn:
            problem = nil
            let characteristic = CBMutableCharacteristic(type: Relay.frames, properties: .notify, value: nil, permissions: [])
            let service = CBMutableService(type: Relay.service, primary: true)
            service.characteristics = [characteristic]
            self.characteristic = characteristic
            peripheral.removeAllServices()
            peripheral.add(service)
            peripheral.startAdvertising([
                CBAdvertisementDataServiceUUIDsKey: [Relay.service],
                CBAdvertisementDataLocalNameKey: Relay.localName,
            ])
        case .unauthorized:
            problem = L("Bluetooth ist für diese App nicht erlaubt (Einstellungen › Apps › Omega Diagnose).")
        case .poweredOff:
            problem = L("Bluetooth ist ausgeschaltet.")
        case .unsupported:
            problem = L("Dieses Gerät kann nicht per Bluetooth senden.")
        default:
            break
        }
        if peripheral.state != .poweredOn {
            centrals = []
            pending = []
            listeners = 0
        }
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didSubscribeTo characteristic: CBCharacteristic) {
        if !centrals.contains(where: { $0.identifier == central.identifier }) { centrals.append(central) }
        listeners = centrals.count
        // A new listener gets the current picture at once.
        if let last {
            pending = []
            waiting = last
            pump()
        }
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didUnsubscribeFrom characteristic: CBCharacteristic) {
        centrals.removeAll { $0.identifier == central.identifier }
        listeners = centrals.count
        if centrals.isEmpty {
            pending = []
            waiting = nil
        }
    }

    func peripheralManagerIsReady(toUpdateSubscribers peripheral: CBPeripheralManager) {
        pump()
    }
}

private extension PadModel.Status {
    var relayState: RelayFrame.State {
        switch self {
        case .disconnected: return .idle
        case .connecting: return .connecting
        case .connected: return .connected
        case .failed: return .failed
        }
    }
}

private extension RelayReading {
    init(_ reading: Reading) {
        self.init(id: reading.id, name: reading.name, value: reading.value, unit: reading.unit,
                  target: reading.target, inTarget: reading.inTarget)
    }
}
