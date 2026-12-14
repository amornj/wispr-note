import UIKit

/// No microphone, speech frameworks, network client, or model weights in this target.
final class KeyboardViewController: UIInputViewController {
    private var bridge: BridgeStore?
    private var poller: Timer?
    private var state = BridgeState()
    private var pendingResult: BridgeResult?
    private var requestID: UUID?
    private var waitingUntil: Date?
    private var autoInsertEligible = false
    private var visible = false
    private var shifted = false
    private var thai = false
    private var symbols = false
    private let status = UILabel()
    private let mic = UIButton(type: .system)
    private let insert = UIButton(type: .system)
    private let cancel = UIButton(type: .system)
    private let rows = UIStackView()
    private let root = UIStackView()
    private let accent = UIColor(red: 0.75, green: 0.64, blue: 0.95, alpha: 1)

    override func viewDidLoad() {
        super.viewDidLoad()
        bridge = try? BridgeStore.live()
        view.backgroundColor = UIColor(red: 0.063, green: 0.071, blue: 0.09, alpha: 1)
        root.axis = .vertical; root.spacing = 8; root.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(root)
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            root.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            root.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
            root.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -8),
            view.heightAnchor.constraint(greaterThanOrEqualToConstant: 330)
        ])
        let brand = UILabel(); brand.text = "〰  wispr note"; brand.textColor = accent
        brand.font = .systemFont(ofSize: 15, weight: .semibold)
        status.textColor = .lightGray; status.font = .systemFont(ofSize: 11)
        status.numberOfLines = 2; status.accessibilityTraits = .updatesFrequently
        root.addArrangedSubview(brand); root.addArrangedSubview(status)
        let controls = UIStackView(); controls.spacing = 10; controls.alignment = .center
        configure(mic, title: "Dictate", symbol: "mic.fill", action: #selector(microphone))
        mic.backgroundColor = accent; mic.tintColor = .black; mic.layer.cornerRadius = 16
        mic.heightAnchor.constraint(equalToConstant: 55).isActive = true
        configure(cancel, title: "Cancel", symbol: "xmark", action: #selector(cancelDictation))
        configure(insert, title: "Insert", symbol: "arrow.down.to.line", action: #selector(insertLatest))
        controls.addArrangedSubview(mic); controls.addArrangedSubview(cancel); controls.addArrangedSubview(insert)
        mic.widthAnchor.constraint(greaterThanOrEqualToConstant: 140).isActive = true
        root.addArrangedSubview(controls)
        rows.axis = .vertical; rows.spacing = 5; root.addArrangedSubview(rows)
        rebuildKeys(); refresh()
    }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated); visible = true
        // Reopening a keyboard requires an explicit Insert tap for any finished result.
        autoInsertEligible = false
        refresh()
        poller?.invalidate()
        poller = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.refresh() }
    }
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated); visible = false; autoInsertEligible = false
        poller?.invalidate(); poller = nil
    }
    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        // Never inspect or store the surrounding document. Do not infer host-app identity.
        refresh()
    }
    override func selectionWillChange(_ textInput: UITextInput?) {
        super.selectionWillChange(textInput)
        autoInsertEligible = false
    }
    override func textWillChange(_ textInput: UITextInput?) {
        super.textWillChange(textInput)
        autoInsertEligible = false
    }
    private func configure(_ button: UIButton, title: String, symbol: String, action: Selector) {
        var config = UIButton.Configuration.plain()
        config.title = title; config.image = UIImage(systemName: symbol); config.imagePadding = 7
        config.baseForegroundColor = accent
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var copy = attributes; copy.font = .systemFont(ofSize: 13, weight: .medium); return copy
        }
        button.configuration = config; button.addTarget(self, action: action, for: .touchUpInside)
    }
    private func refresh() {
        if bridge == nil { bridge = try? BridgeStore.live() }
        state = bridge?.state() ?? BridgeState()
        let result = bridge?.result()
        let acknowledged = bridge?.acknowledgment()?.requestID
        pendingResult = result.flatMap { $0.isFresh() && $0.requestID != acknowledged ? $0 : nil }
        if state.requestID == requestID && state.phase == .recording { waitingUntil = nil }
        if let deadline = waitingUntil, Date() >= deadline {
            waitingUntil = nil; autoInsertEligible = false
            status.text = "No response. Open Wispr Note and start a new keyboard session."
        }
        if let result = pendingResult, result.requestID == requestID, autoInsertEligible && visible {
            insertResult(result); return
        }
        let alive = state.isAlive()
        let owned = state.requestID == requestID && requestID != nil
        let recording = alive && state.phase == .recording && owned
        let processing = alive && state.phase == .processing
        let waiting = waitingUntil != nil
        mic.isEnabled = hasFullAccess && alive && !processing && !waiting && (state.phase == .ready || state.phase == .failed || recording)
        mic.configuration?.title = recording ? "Stop" : processing ? "Processing…" : waiting ? "Starting…" : "Dictate"
        mic.configuration?.image = UIImage(systemName: recording ? "stop.fill" : "mic.fill")
        mic.accessibilityLabel = recording ? "Stop dictation" : "Start dictation"
        cancel.isEnabled = owned && (recording || processing)
        insert.isEnabled = hasFullAccess && pendingResult != nil
        if !hasFullAccess { status.text = "Allow Full Access in Settings → General → Keyboard → Wispr Note." }
        else if bridge == nil { status.text = "App Group unavailable. Check signing and App Group settings in Xcode." }
        else if !alive { status.text = "Open Wispr Note → Settings → Start keyboard session, then return here." }
        else if state.phase == .failed { status.text = state.message }
        else if recording { status.text = "Listening · \(Int(state.duration))s · Thai + English" }
        else if processing { status.text = "OpenThai is transcribing on your iPhone…" }
        else if pendingResult != nil { status.text = "Transcript ready. Tap Insert to place it in this text field." }
        else { status.text = "Ready · Thai + English · Offline" }
        mic.alpha = mic.isEnabled ? 1 : 0.45
    }
    @objc private func microphone() {
        guard hasFullAccess, state.isAlive(), let session = state.sessionID, let bridge else { refresh(); return }
        do {
            if state.phase == .recording, let requestID, state.requestID == requestID {
                try bridge.send(BridgeCommand(sessionID: session, requestID: requestID, action: .stop))
            } else if state.phase == .ready || state.phase == .failed {
                let request = UUID(); requestID = request; autoInsertEligible = true
                waitingUntil = Date().addingTimeInterval(5)
                try bridge.send(BridgeCommand(sessionID: session, requestID: request, action: .start))
            }
            refresh()
        } catch { status.text = "Could not reach Wispr Note. Open the app and restart the session."; waitingUntil = nil }
    }
    @objc private func cancelDictation() {
        guard let session = state.sessionID, let requestID else { return }
        try? bridge?.send(BridgeCommand(sessionID: session, requestID: requestID, action: .cancel))
        autoInsertEligible = false; waitingUntil = nil
    }
    @objc private func insertLatest() { if let result = pendingResult { insertResult(result) } }
    private func insertResult(_ result: BridgeResult) {
        guard hasFullAccess, visible, result.isFresh() else { return }
        autoInsertEligible = false
        textDocumentProxy.insertText(result.text)
        try? bridge?.acknowledge(result.requestID)
        pendingResult = nil; requestID = nil; waitingUntil = nil
        status.text = "Inserted · Saved in Records"
    }
    private func rebuildKeys() {
        rows.arrangedSubviews.forEach { rows.removeArrangedSubview($0); $0.removeFromSuperview() }
        let layout: [[String]]
        if symbols {
            layout = [Array("1234567890").map(String.init), Array("-/:;()฿&@\"").map(String.init), [".", ",", "?", "!", "'", "⌫"]]
        } else if thai {
            let values = shifted ? ["๐\"ฎฑธํ๊ณฯญฐ,", "ฤฆฏโฌ็๋ษศซ.", "ฉฮฺ์?ฒฬฦ"] : ["ๆไำพะัีรนยบล", "ฟหกดเ้่าสวง", "ผปแอิืทมใฝ"]
            layout = [values[0].unicodeScalars.map(String.init), values[1].unicodeScalars.map(String.init), ["⇧"] + values[2].unicodeScalars.map(String.init) + ["⌫"]]
        } else {
            layout = [Array("qwertyuiop").map(String.init), Array("asdfghjkl").map(String.init), ["⇧"] + Array("zxcvbnm").map(String.init) + ["⌫"]]
        }
        for values in layout {
            let row = UIStackView(); row.spacing = 4; row.distribution = .fillEqually
            for value in values {
                let button = key(shifted && !thai && !symbols ? value.uppercased() : value)
                row.addArrangedSubview(button)
            }
            row.heightAnchor.constraint(equalToConstant: 39).isActive = true; rows.addArrangedSubview(row)
        }
        let bottom = UIStackView(); bottom.spacing = 5
        let globe = UIButton(type: .system)
        globe.setImage(UIImage(systemName: "globe"), for: .normal); globe.tintColor = .white
        globe.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
        globe.accessibilityLabel = "Next keyboard"; globe.widthAnchor.constraint(equalToConstant: 38).isActive = true
        bottom.addArrangedSubview(globe)
        for value in [symbols ? "ABC" : "123", thai ? "EN" : "ไทย", "space", "return"] {
            let button = key(value); bottom.addArrangedSubview(button)
            if value == "space" { button.setContentHuggingPriority(.defaultLow, for: .horizontal) }
            else { button.widthAnchor.constraint(equalToConstant: value == "return" ? 64 : 42).isActive = true }
        }
        bottom.heightAnchor.constraint(equalToConstant: 40).isActive = true; rows.addArrangedSubview(bottom)
    }
    private func key(_ title: String) -> UIButton {
        let button = UIButton(type: .system); button.setTitle(title, for: .normal)
        button.setTitleColor(.white, for: .normal); button.titleLabel?.font = .systemFont(ofSize: 18)
        button.backgroundColor = UIColor.white.withAlphaComponent(0.12); button.layer.cornerRadius = 6
        button.addTarget(self, action: #selector(typeKey(_:)), for: .touchUpInside)
        return button
    }
    @objc private func typeKey(_ button: UIButton) {
        guard let title = button.title(for: .normal) else { return }
        autoInsertEligible = false
        switch title {
        case "⇧": shifted.toggle(); rebuildKeys()
        case "⌫": textDocumentProxy.deleteBackward()
        case "123", "ABC": symbols.toggle(); rebuildKeys()
        case "ไทย", "EN": thai.toggle(); symbols = false; rebuildKeys()
        case "space": textDocumentProxy.insertText(" ")
        case "return": textDocumentProxy.insertText("\n")
        default: textDocumentProxy.insertText(title); if shifted { shifted = false; rebuildKeys() }
        }
    }
}
