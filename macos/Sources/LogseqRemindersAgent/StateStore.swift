import Foundation

final class StateStore {
    private let queue = DispatchQueue(label: "com.alextsurko.logseq-reminders-native.state")
    private(set) var state: AgentState

    init() {
        AgentPaths.ensure()
        if let data = try? Data(contentsOf: AgentPaths.state),
           let decoded = try? JSONDecoder.iso.decode(AgentState.self, from: data) {
            state = decoded
        } else {
            state = AgentState()
        }
    }

    func mutate(_ block: (inout AgentState) -> Void) {
        queue.sync {
            block(&state)
            saveLocked()
        }
    }

    func snapshot() -> AgentState {
        queue.sync { state }
    }

    private func saveLocked() {
        guard let data = try? JSONEncoder.pretty.encode(state) else { return }
        try? data.write(to: AgentPaths.state, options: .atomic)
    }
}
