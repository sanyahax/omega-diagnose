import Foundation

#if os(macOS)
import IOKit
import IOUSBHost

/// Makes the USB port start an adapter anew, as far as software can: the Mac drops the
/// device and finds it again. The adapter keeps its power, unlike when the cable is pulled.
public enum UsbRestart {
    /// The FT232 in OP-COM adapters and most KKL cables.
    public static let vendor = 0x0403, product = 0x6001

    public enum Outcome: Equatable {
        case restarted
        /// No such adapter, or more than one, so none is touched.
        case notUnique(Int)
        case failed(String)
    }

    public static func restartAdapter() -> Outcome {
        let matching = IOServiceMatching("IOUSBHostDevice") as NSMutableDictionary
        matching["idVendor"] = vendor
        matching["idProduct"] = product
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return .failed("IOServiceGetMatchingServices")
        }
        defer { IOObjectRelease(iterator) }
        var services: [io_service_t] = []
        while case let service = IOIteratorNext(iterator), service != 0 { services.append(service) }
        defer { services.forEach { IOObjectRelease($0) } }
        guard services.count == 1 else { return .notUnique(services.count) }
        do {
            let device = try IOUSBHostDevice(__ioService: services[0], options: [], queue: nil, interestHandler: nil)
            defer { device.destroy() }
            try device.reset()
            return .restarted
        } catch {
            return .failed(error.localizedDescription)
        }
    }
}
#endif

extension OpcomSession {
    /// Connects through an OP-COM adapter. An adapter that does not answer is restarted once
    /// and asked again; a control unit that stays silent is not a reason to restart anything.
    /// - Parameters:
    ///   - open: opens the port; called again after a restart, since the old port is gone then.
    ///   - restart: restarts the adapter and returns whether that was possible.
    public static func connect(address: UInt8, open: () throws -> ByteLink, restart: () -> Bool,
                               trace: ((String) -> Void)? = nil,
                               configure: (OpcomSession) -> Void = { _ in }) throws -> OpcomSession {
        func attempt() throws -> OpcomSession {
            let session = OpcomSession(link: try open(), address: address)
            session.trace = trace
            configure(session)
            try session.connect()
            return session
        }
        do {
            return try attempt()
        } catch let error as OpcomError {
            trace?(L("FEHLER  ") + "\(error)")
            trace?(L("Der Adapter antwortet nicht richtig, starte ihn per USB neu …"))
            guard restart() else {
                trace?(L("Neustart per USB nicht möglich."))
                throw error
            }
            let session = try attempt()
            trace?(L("Der Adapter antwortet nach dem Neustart."))
            return session
        }
    }
}
