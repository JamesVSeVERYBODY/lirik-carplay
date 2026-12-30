import Foundation
import LajuKit
import Network

/// Answers the widgets when they ask for the login and the latest figures. See `Handoff`.
@MainActor final class HandoffDoor {
    var content: () -> Handoff? = { nil }
    private var listener: NWListener?
    private var portIndex = 0

    func open() {
        guard listener == nil else { return }
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: Handoff.ports[portIndex])!)
        guard let new = try? NWListener(using: parameters) else { return }
        listener = new
        new.newConnectionHandler = { [weak self] c in Task { @MainActor [weak self] in self?.answer(c) } }
        new.stateUpdateHandler = { [weak self, weak new] state in
            Task { @MainActor [weak self, weak new] in
                guard let self, let new, self.listener === new else { return }
                switch state {
                case .failed, .waiting:
                    // iOS closed it, or another app has the port.
                    new.cancel()
                    self.listener = nil
                    self.portIndex = (self.portIndex + 1) % Handoff.ports.count
                    try? await Task.sleep(for: .seconds(1))
                    self.open()
                default: break
                }
            }
        }
        new.start(queue: .main)
    }
    func close() {
        listener?.cancel()
        listener = nil
    }
    private func answer(_ c: NWConnection) {
        guard let data = content().flatMap({ Handoff.seal($0) }) else { return c.cancel() }
        c.start(queue: .main)
        c.send(content: data, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in c.cancel() })
    }
}
