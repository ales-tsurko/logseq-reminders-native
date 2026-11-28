import AppKit
import Foundation
import UserNotifications

final class Agent {
    private let logger: AgentLogger
    private let stateStore: StateStore
    private let workQueue = DispatchQueue(label: "com.alextsurko.logseq-reminders-native.agent")
    private let configLock = NSLock()
    private let cacheLock = NSLock()

    private var config: AgentConfig
    private var logseq: LogseqClient?
    private var notifications: NotificationController!
    private var httpServer: HTTPServer?
    private var timer: DispatchSourceTimer?
    private var wakeObserver: NSObjectProtocol?

    private var lastUpcoming: [ReminderCandidate] = []
    private var lastError: String?
    private var lastPoll: Date?
    private var onboardingWindow: OnboardingWindowController?
    private var didSeedScheduled = false

    init(logger: AgentLogger) {
        self.logger = logger
        self.stateStore = StateStore()
        self.config = AgentConfig.load()
    }

    func start() {
        var cfg = config
        guard let cli = LogseqClient.resolveCLIPath(configured: cfg.logseqCliPath, logger: logger) else {
            let message = "logseq CLI v2 not found. Install it or set logseqCliPath in \(AgentPaths.config.path)"
            setLastError(message)
            logger.log("ERROR: \(message)")
            return
        }
        cfg.logseqCliPath = cli
        if cfg.graph.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            cfg.graph = LogseqClient.detectGraph(cliPath: cli, logger: logger)
        }
        setConfig(cfg)
        try? cfg.save()
        logseq = LogseqClient(graph: cfg.graph, cliPath: cli, logger: logger)

        notifications = NotificationController(logger: logger, graphProvider: { [weak self] in
            self?.graphName ?? ""
        })
        notifications.onDone = { [weak self] uuid in
            self?.markDone(uuid: uuid)
        }
        notifications.onOpen = { [weak self] uuid in
            self?.notifications.openBlock(uuid: uuid)
        }
        notifications.setup()
        notifications.authorizationStatus { [weak self] status, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                switch status {
                case .authorized, .provisional, .ephemeral:
                    self.refresh(reason: "startup")
                default:
                    self.logger.log("Notification authorization is \(status.rawValue); showing onboarding")
                    self.showOnboarding(denied: status == .denied)
                }
            }
        }

        httpServer = HTTPServer(port: UInt16(cfg.apiPort), logger: logger) { [weak self] request in
            self?.handle(request) ?? HTTPResponse.error("Agent unavailable", status: 500)
        }
        do {
            try httpServer?.start()
        } catch {
            let message = "HTTP server failed: \(error.localizedDescription)"
            setLastError(message)
            logger.log(message)
        }

        startTimer()
        observeWake()
        logger.log("Agent started (graph: \(cfg.graph), CLI: \(cli), port: \(cfg.apiPort))")
    }

    func stop() {
        timer?.cancel()
        timer = nil
        httpServer?.stop()
        onboardingWindow?.close()
        onboardingWindow = nil
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
        logger.log("Agent stopped")
    }

    // MARK: - Notification permission onboarding

    func showOnboarding(denied: Bool = false) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if self.onboardingWindow == nil {
                self.onboardingWindow = OnboardingWindowController(
                    onEnable: { [weak self] in
                        self?.requestNotificationPermission()
                    },
                    onOpenSettings: { [weak self] in
                        self?.notifications.openNotificationSettings()
                    },
                    onClose: {
                        NSApp.setActivationPolicy(.accessory)
                    }
                )
            }
            self.onboardingWindow?.show(denied: denied)
        }
    }

    func requestNotificationPermission() {
        notifications.activateAppForPermissionPrompt()
        notifications.requestAuthorization { [weak self] granted in
            DispatchQueue.main.async {
                guard let self else { return }
                if granted {
                    self.onboardingWindow?.close()
                    self.onboardingWindow = nil
                    self.refresh(reason: "permission")
                } else {
                    self.onboardingWindow?.showDenied()
                }
            }
        }
    }

    // MARK: - Configuration

    private var graphName: String {
        configLock.lock()
        defer { configLock.unlock() }
        return config.graph
    }

    private func setConfig(_ cfg: AgentConfig) {
        configLock.lock()
        config = cfg
        configLock.unlock()
    }

    private func getConfig() -> AgentConfig {
        configLock.lock()
        defer { configLock.unlock() }
        return config
    }

    // MARK: - Timer / wake

    private func startTimer() {
        timer?.cancel()
        let interval = getConfig().clampedPollInterval
        let source = DispatchSource.makeTimerSource(queue: workQueue)
        source.schedule(deadline: .now() + .seconds(interval), repeating: .seconds(interval))
        source.setEventHandler { [weak self] in
            self?.refresh(reason: "timer")
        }
        source.resume()
        timer = source
    }

    private func observeWake() {
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.logger.log("System woke; scheduling catch-up")
            self?.refresh(reason: "wake")
        }
    }

    // MARK: - Poll / schedule / catch-up

    func refresh(reason: String) {
        workQueue.async { [weak self] in
            guard let self else { return }
            let cfg = self.getConfig()
            let now = Date()

            if cfg.paused {
                self.notifications.removeAllPending()
                self.stateStore.mutate { state in
                    // Pending notifications are gone, so future reminders will
                    // not be delivered. Keep records for reminders that were
                    // already due; those were handed to macOS before pausing.
                    state.scheduled = state.scheduled.filter { $0.value.due <= now }
                }
                self.setLastPoll(now)
                self.setLastError(nil)
                self.logger.log("Refresh (\(reason)) skipped: paused")
                return
            }

            guard let logseq = self.logseq else {
                let message = "logseq client is not initialised"
                self.setLastError(message)
                self.logger.log("Refresh (\(reason)) failed: \(message)")
                return
            }

            if !self.didSeedScheduled {
                self.didSeedScheduled = true
                self.seedScheduledState()
            }

            do {
                let candidates = try logseq.fetchCandidates(
                    allDayHour: cfg.allDayComponents.hour,
                    allDayMinute: cfg.allDayComponents.minute
                )

                let futureEnd = now.addingTimeInterval(Double(cfg.clampedHorizonDays) * 86_400)
                let catchUpStart = now.addingTimeInterval(-Double(cfg.clampedCatchUpHours) * 3_600)
                let future = candidates.filter { $0.due > now.addingTimeInterval(3) && $0.due <= futureEnd }
                let past = candidates.filter { $0.due <= now.addingTimeInterval(3) && $0.due >= catchUpStart }

                self.reconcileState(with: candidates)
                self.notifications.schedule(candidates: future) { [weak self] scheduled, _ in
                    guard let self else { return }
                    let at = Date()
                    self.stateStore.mutate { state in
                        for candidate in scheduled {
                            state.scheduled[candidate.key] = ScheduledRecord(due: candidate.due, scheduledAt: at)
                        }
                    }
                }
                self.setUpcoming(future)
                self.setLastPoll(now)
                self.setLastError(nil)
                self.processCatchUp(past: past, candidates: candidates, now: now, cfg: cfg)
                self.retryPendingActions(logseq: logseq)
                self.logger.log(
                    "Refresh (\(reason)): \(candidates.count) candidate(s), \(future.count) upcoming, \(past.count) in catch-up window"
                )
            } catch {
                self.setLastError(error.localizedDescription)
                self.logger.log("Refresh (\(reason)) failed: \(error.localizedDescription)")
            }
        }
    }

    private func processCatchUp(past: [ReminderCandidate], candidates: [ReminderCandidate], now: Date, cfg: AgentConfig) {
        let delivered = fetchDelivered()
        let candidatesByKey = Dictionary(candidates.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        let catchUpStart = now.addingTimeInterval(-Double(cfg.clampedCatchUpHours) * 3_600)

        stateStore.mutate { state in
            state.missed.removeAll { item in
                guard let candidate = candidatesByKey[item.key],
                      item.due >= catchUpStart else { return true }
                return !candidate.due.isSameMinute(as: item.due)
            }
            for index in state.missed.indices {
                guard let candidate = candidatesByKey[state.missed[index].key] else { continue }
                state.missed[index].title = candidate.title
                state.missed[index].page = candidate.page
                state.missed[index].due = candidate.due
                state.missed[index].type = candidate.type.rawValue
            }
        }

        guard !past.isEmpty else { return }

        let snapshot = stateStore.snapshot()
        let evaluation = CatchUpPolicy.evaluate(
            past: past,
            notified: snapshot.notified,
            scheduled: snapshot.scheduled,
            existingMissedKeys: Set(snapshot.missed.map(\.key)),
            delivered: delivered,
            now: Date()
        )

        if !evaluation.recordedDeliveries.isEmpty {
            stateStore.mutate { state in
                state.notified.merge(evaluation.recordedDeliveries) { _, new in new }
            }
        }

        let newMissed = evaluation.newMissed
        guard !newMissed.isEmpty else { return }

        stateStore.mutate { state in
            let existing = Set(state.missed.map(\.key))
            state.missed.append(contentsOf: newMissed.filter { !existing.contains($0.key) })
        }

        let semaphore = DispatchSemaphore(value: 0)
        notifications.sendCatchUp(newMissed) {
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 8)

        let surfacedAt = Date()
        stateStore.mutate { state in
            for item in newMissed {
                state.notified[item.key] = NotifiedRecord(at: surfacedAt, reason: "catch-up", due: item.due)
                if let index = state.missed.firstIndex(where: { $0.key == item.key }) {
                    state.missed[index].notifiedAt = surfacedAt
                }
            }
        }
        logger.log("Catch-up: \(newMissed.count) reminder(s) surfaced")
    }

    private func reconcileState(with candidates: [ReminderCandidate]) {
        let candidatesByKey = Dictionary(candidates.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        stateStore.mutate { state in
            state.scheduled = state.scheduled.filter { key, record in
                guard let candidate = candidatesByKey[key] else { return false }
                return candidate.due.isSameMinute(as: record.due)
            }
            state.notified = state.notified.filter { key, record in
                guard let candidate = candidatesByKey[key] else { return false }
                return record.due.map({ $0.isSameMinute(as: candidate.due) }) ?? true
            }
        }
    }

    private func fetchDelivered() -> [String: String] {
        let semaphore = DispatchSemaphore(value: 0)
        var result: [String: String] = [:]
        notifications.deliveredIdentifiers { delivered in
            result = delivered
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 3)
        return result
    }

    private func seedScheduledState() {
        let semaphore = DispatchSemaphore(value: 0)
        notifications.pendingScheduledRecords { [weak self] records in
            defer { semaphore.signal() }
            guard let self else { return }
            self.stateStore.mutate { state in
                for (key, record) in records where state.scheduled[key] == nil {
                    state.scheduled[key] = record
                }
            }
        }
        _ = semaphore.wait(timeout: .now() + 3)
    }

    private func retryPendingActions(logseq: LogseqClient) {
        let pending = stateStore.snapshot().pendingActions
        guard !pending.isEmpty else { return }
        for action in pending where action.action == "done" {
            do {
                try logseq.markDone(uuid: action.uuid)
                stateStore.mutate { state in
                    state.pendingActions.removeAll { $0.id == action.id }
                    state.missed.removeAll { $0.uuid == action.uuid }
                    removeTracking(for: action.uuid, from: &state)
                }
                notifications.removeNotifications(uuid: action.uuid)
                logger.log("Retried pending Done for \(action.uuid)")
            } catch {
                stateStore.mutate { state in
                    if let index = state.pendingActions.firstIndex(where: { $0.id == action.id }) {
                        state.pendingActions[index].attempts += 1
                    }
                }
                logger.log("Pending Done retry failed for \(action.uuid): \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Actions

    func markDone(uuid: String) {
        workQueue.async { [weak self] in
            guard let self else { return }
            guard let logseq = self.logseq else {
                self.queueDone(uuid: uuid)
                return
            }
            do {
                try logseq.markDone(uuid: uuid)
                self.stateStore.mutate { state in
                    state.missed.removeAll { $0.uuid == uuid }
                    state.pendingActions.removeAll { $0.uuid == uuid && $0.action == "done" }
                    self.removeTracking(for: uuid, from: &state)
                }
                self.notifications.removeNotifications(uuid: uuid)
                self.workQueue.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                    self?.refresh(reason: "done")
                }
            } catch {
                self.logger.log("Mark Done failed for \(uuid): \(error.localizedDescription)")
                self.queueDone(uuid: uuid)
            }
        }
    }

    private func queueDone(uuid: String) {
        stateStore.mutate { state in
            if !state.pendingActions.contains(where: { $0.uuid == uuid && $0.action == "done" }) {
                state.pendingActions.append(PendingAction(uuid: uuid, action: "done", createdAt: Date(), attempts: 1))
            }
        }
        logger.log("Queued pending Done for \(uuid)")
    }

    // MARK: - HTTP

    private func handle(_ request: HTTPRequest) -> HTTPResponse {
        switch (request.method, request.path) {
        case ("GET", "/api/health"):
            return .json(["ok": true, "version": version])

        case ("GET", "/api/status"):
            return .json(buildStatus())

        case ("GET", "/api/config"):
            return .json(configDictionary())

        case ("POST", "/api/config"):
            return handleConfigUpdate(request)

        case ("POST", "/api/sync"):
            refresh(reason: "manual")
            return .json(["ok": true])

        case ("POST", "/api/test"):
            notifications.sendTest()
            return .json(["ok": true])

        case ("POST", "/api/done"):
            guard let uuid = request.json?["uuid"] as? String, !uuid.isEmpty else {
                return .error("Missing uuid")
            }
            markDone(uuid: uuid)
            return .json(["ok": true, "queued": true])

        case ("POST", "/api/open"):
            let uuid = request.json?["uuid"] as? String
            notifications.openBlock(uuid: uuid)
            return .json(["ok": true])

        case ("POST", "/api/open-notification-settings"):
            notifications.openNotificationSettings()
            return .json(["ok": true])

        case ("POST", "/api/request-notification-permission"):
            notifications.authorizationStatus { [weak self] status, _ in
                DispatchQueue.main.async {
                    guard let self else { return }
                    switch status {
                    case .notDetermined:
                        self.showOnboarding()
                    case .denied:
                        self.notifications.openNotificationSettings()
                    default:
                        self.refresh(reason: "permission")
                    }
                }
            }
            return .json(["ok": true])

        case ("GET", "/api/logs"):
            let lines = Int(request.query["lines"] ?? "200") ?? 200
            return .text(logger.tail(min(max(lines, 1), 2000)))

        case ("GET", "/api/debug/delivered"):
            let delivered = fetchDelivered()
            let items = delivered.map { ["identifier": $0.key, "due": $0.value] }
            return .json(["ok": true, "delivered": items])

        case ("GET", "/api/debug/upcoming"):
            return .json(["ok": true, "upcoming": upcomingDictionaries()])

        default:
            return .error("Not found", status: 404)
        }
    }

    private func handleConfigUpdate(_ request: HTTPRequest) -> HTTPResponse {
        guard let json = request.json else {
            return .error("Expected a JSON object")
        }
        var cfg = getConfig()

        if let graph = json["graph"] as? String {
            let trimmed = graph.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return .error("graph must not be empty") }
            cfg.graph = trimmed
        }
        if let time = json["allDayTime"] as? String {
            guard let normalized = normalizeTime(time) else {
                return .error("allDayTime must be HH:mm")
            }
            cfg.allDayTime = normalized
        }
        if let poll = json["pollIntervalSeconds"] as? Int {
            cfg.pollIntervalSeconds = min(max(poll, 15), 600)
        }
        if let catchUp = json["catchUpHours"] as? Int {
            cfg.catchUpHours = min(max(catchUp, 1), 72)
        }
        if let horizon = json["scheduleHorizonDays"] as? Int {
            cfg.scheduleHorizonDays = min(max(horizon, 1), 30)
        }
        if let paused = json["paused"] as? Bool {
            cfg.paused = paused
        }

        guard !cfg.graph.isEmpty else {
            return .error("graph must not be empty")
        }

        setConfig(cfg)
        do {
            try cfg.save()
        } catch {
            return .error("Could not save config: \(error.localizedDescription)", status: 500)
        }

        logseq = LogseqClient(graph: cfg.graph, cliPath: cfg.logseqCliPath, logger: logger)
        startTimer()
        if cfg.paused {
            notifications.removeAllPending()
        }
        refresh(reason: "config")
        return .json(configDictionary())
    }

    // MARK: - Status

    private func buildStatus() -> [String: Any] {
        let cfg = getConfig()
        let state = stateStore.snapshot()

        let semaphore = DispatchSemaphore(value: 0)
        var permission = "unknown"
        notifications.authorizationStatus { _, text in
            permission = text
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 2)

        return [
            "ok": true,
            "version": version,
            "graph": cfg.graph,
            "paused": cfg.paused,
            "notificationPermission": permission,
            "lastPoll": iso(lastPoll) as Any? ?? NSNull(),
            "lastError": lastError as Any? ?? NSNull(),
            "config": configDictionary(),
            "upcoming": upcomingDictionaries(),
            "missed": missedDictionaries(state.missed),
            "pendingActions": state.pendingActions.map { action in
                [
                    "uuid": action.uuid,
                    "action": action.action,
                    "createdAt": iso(action.createdAt) ?? "",
                    "attempts": action.attempts
                ]
            },
            "logPath": AgentPaths.log.path
        ]
    }

    private func configDictionary() -> [String: Any] {
        let cfg = getConfig()
        return [
            "graph": cfg.graph,
            "allDayTime": cfg.allDayTime,
            "pollIntervalSeconds": cfg.pollIntervalSeconds,
            "catchUpHours": cfg.catchUpHours,
            "scheduleHorizonDays": cfg.scheduleHorizonDays,
            "paused": cfg.paused,
            "apiPort": cfg.apiPort,
            "logseqCliPath": cfg.logseqCliPath
        ]
    }

    private func upcomingDictionaries() -> [[String: Any]] {
        getUpcoming().prefix(100).map { candidate in
            [
                "key": candidate.key,
                "uuid": candidate.uuid,
                "title": candidate.title,
                "page": candidate.page,
                "type": candidate.type.rawValue,
                "due": candidate.dueISO8601,
                "dueLocal": candidate.dueLocal,
                "isAllDay": candidate.isAllDay,
                "missed": false
            ]
        }
    }

    private func missedDictionaries(_ missed: [MissedReminder]) -> [[String: Any]] {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short

        return missed
            .sorted { $0.due > $1.due }
            .prefix(100)
            .map { item in
                [
                    "key": item.key,
                    "uuid": item.uuid,
                    "title": item.title,
                    "page": item.page,
                    "type": item.type,
                    "due": iso(item.due) ?? "",
                    "dueLocal": formatter.string(from: item.due),
                    "isAllDay": false,
                    "missed": true
                ]
            }
    }

    // MARK: - Cache

    private func setUpcoming(_ candidates: [ReminderCandidate]) {
        cacheLock.lock()
        lastUpcoming = candidates
        cacheLock.unlock()
    }

    private func getUpcoming() -> [ReminderCandidate] {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        return lastUpcoming
    }

    private func setLastError(_ message: String?) {
        cacheLock.lock()
        lastError = message
        cacheLock.unlock()
    }

    private func setLastPoll(_ date: Date) {
        cacheLock.lock()
        lastPoll = date
        cacheLock.unlock()
    }

    // MARK: - Helpers

    private func removeTracking(for uuid: String, from state: inout AgentState) {
        let prefix = uuid + ":"
        state.scheduled = state.scheduled.filter { !$0.key.hasPrefix(prefix) }
        state.notified = state.notified.filter { !$0.key.hasPrefix(prefix) }
    }

    private var version: String { "0.1.1" }

    private func iso(_ date: Date?) -> String? {
        guard let date else { return nil }
        return ISO8601DateFormatter().string(from: date)
    }

    private func normalizeTime(_ value: String) -> String? {
        let parts = value.split(separator: ":")
        guard parts.count == 2,
              let hour = Int(parts[0]),
              let minute = Int(parts[1]),
              hour >= 0, hour <= 23, minute >= 0, minute <= 59 else {
            return nil
        }
        return String(format: "%02d:%02d", hour, minute)
    }
}
