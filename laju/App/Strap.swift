import CoreBluetooth
import Foundation

/// A heart rate strap, or anything else that speaks the standard heart rate profile.
@MainActor @Observable final class Strap: NSObject, @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    enum State { case off, searching, connected, forbidden, bluetoothOff }
    private(set) var state = State.off
    private(set) var name: String?
    private var value = 0
    private var heardAt = Date.distantPast
    @ObservationIgnored private var central: CBCentralManager?
    @ObservationIgnored private var strap: CBPeripheral?
    private static let service = CBUUID(string: "180D"), measure = CBUUID(string: "2A37")

    /// Nil when the strap has been silent for a while.
    var bpm: Int? { state == .connected && value > 30 && Date.now.timeIntervalSince(heardAt) < 8 ? value : nil }

    /// Asks for Bluetooth the first time, so only call it when the person wants a strap.
    func start() {
        if central == nil { state = .searching; central = CBCentralManager(delegate: self, queue: .main) } else { centralManagerDidUpdateState(central!) }
    }
    func stop() {
        central?.stopScan()
        if let strap { central?.cancelPeripheralConnection(strap) }
        strap = nil; central = nil; state = .off; name = nil
    }

    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        switch c.state {
        case .poweredOn:
            guard state != .connected else { return }
            state = .searching
            // The one from last time first, it connects as soon as it is worn.
            if let id = UserDefaults.standard.string(forKey: "strap").flatMap({ UUID(uuidString: $0) }), let known = c.retrievePeripherals(withIdentifiers: [id]).first {
                strap = known
                c.connect(known)
            }
            c.scanForPeripherals(withServices: [Self.service])
        case .unauthorized: state = .forbidden
        case .poweredOff: state = .bluetoothOff
        default: break
        }
    }
    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) {
        guard state != .connected, strap?.state != .connected else { return }
        if let old = strap, old.identifier != p.identifier { c.cancelPeripheralConnection(old) }
        strap = p
        c.connect(p)
    }
    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        c.stopScan()
        state = .connected
        name = p.name
        UserDefaults.standard.set(p.identifier.uuidString, forKey: "strap")
        p.delegate = self
        p.discoverServices([Self.service])
    }
    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) { state = .searching; centralManagerDidUpdateState(c) }
    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        guard p.identifier == strap?.identifier else { return }
        state = .searching
        centralManagerDidUpdateState(c)
    }
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        for s in p.services ?? [] where s.uuid == Self.service { p.discoverCharacteristics([Self.measure], for: s) }
    }
    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        for c in s.characteristics ?? [] where c.uuid == Self.measure { p.setNotifyValue(true, for: c) }
    }
    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard let d = c.value.map({ [UInt8]($0) }), d.count > 1 else { return }
        // The first bit says whether the rate takes one byte or two.
        value = d[0] & 1 == 0 ? Int(d[1]) : d.count > 2 ? Int(d[1]) | Int(d[2]) << 8 : 0
        heardAt = .now
    }
}
