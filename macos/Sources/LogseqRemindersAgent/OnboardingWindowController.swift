import AppKit

final class OnboardingWindowController: NSWindowController, NSWindowDelegate {
    private let onEnable: () -> Void
    private let onOpenSettings: () -> Void
    private let onClose: () -> Void

    private var statusLabel: NSTextField!
    private var enableButton: NSButton!
    private var settingsButton: NSButton!

    init(onEnable: @escaping () -> Void, onOpenSettings: @escaping () -> Void, onClose: @escaping () -> Void) {
        self.onEnable = onEnable
        self.onOpenSettings = onOpenSettings
        self.onClose = onClose

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 250),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Logseq Reminders"
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)
        window.delegate = self
        buildUI()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func buildUI() {
        guard let content = window?.contentView else { return }

        let title = NSTextField(labelWithString: "Logseq Reminders")
        title.font = .systemFont(ofSize: 20, weight: .semibold)

        let body = NSTextField(wrappingLabelWithString:
            "macOS needs permission to show reminders. This is a one-time setup. " +
            "After you allow it, the app runs in the background and the Logseq plugin is the control panel."
        )
        body.font = .systemFont(ofSize: 13)
        body.textColor = .secondaryLabelColor

        statusLabel = NSTextField(labelWithString: "")
        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.textColor = .systemRed
        statusLabel.isHidden = true

        enableButton = NSButton(title: "Enable Notifications", target: self, action: #selector(enableTapped))
        enableButton.bezelStyle = .rounded
        enableButton.keyEquivalent = "\r"

        settingsButton = NSButton(title: "Open Notification Settings", target: self, action: #selector(settingsTapped))
        settingsButton.bezelStyle = .rounded
        settingsButton.isHidden = true

        let later = NSButton(title: "Later", target: self, action: #selector(laterTapped))
        later.bezelStyle = .rounded

        let buttons = NSStackView(views: [enableButton, settingsButton, later])
        buttons.orientation = .horizontal
        buttons.spacing = 8

        let stack = NSStackView(views: [title, body, statusLabel, buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 24),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor, constant: -24)
        ])
    }

    func show(denied: Bool = false) {
        if denied {
            showDenied()
        } else {
            statusLabel.isHidden = true
            enableButton.isHidden = false
            settingsButton.isHidden = true
        }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func showDenied() {
        statusLabel.stringValue = "Notifications are disabled. Enable them in System Settings to continue."
        statusLabel.isHidden = false
        enableButton.isHidden = true
        settingsButton.isHidden = false
    }

    @objc private func enableTapped() {
        onEnable()
    }

    @objc private func settingsTapped() {
        onOpenSettings()
    }

    @objc private func laterTapped() {
        onClose()
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        onClose()
    }
}
