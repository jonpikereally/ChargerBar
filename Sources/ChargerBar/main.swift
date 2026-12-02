import AppKit
import ServiceManagement

/// One line of the live part of the menu.
struct Row: Equatable {
    var title: String
    var bold = false
    var enabled = false
    var symbol: String?
    /// Submenu lines; a line starting with "✓ " is shown with a checkmark.
    var sub: [String] = []
}

enum MenuModel {
    static func rows(_ s: PowerSnapshot) -> [Row] {
        var rows: [Row] = []
        let active = s.activePort
        if s.externalConnected {
            let from = active.map { " from \($0.name)" } ?? " from the charger"
            rows.append(Row(title: "Drawing \(Fmt.watts(s.inputWatts))\(from)", bold: true))
            if s.inputVolts > 0 {
                rows.append(Row(title: "Right now: \(Fmt.volts(s.inputVolts)) × \(Fmt.amps(s.inputAmps))"))
            }
            if s.adapterWatts > 0 {
                var t = "Charger rated \(Fmt.watts(s.adapterWatts))"
                if s.adapterVolts > 0 { t += ", running at \(Fmt.volts(s.adapterVolts)) × \(Fmt.amps(s.adapterAmps))" }
                rows.append(Row(title: t))
            }
        } else {
            rows.append(Row(title: "On battery: no charger in use", bold: true))
        }
        rows.append(Row(title: "Mac is using \(Fmt.watts(s.systemWatts))"))
        rows.append(Row(title: batteryLine(s)))

        rows.append(Row(title: "Chargers by Port", bold: true))
        if !s.hasPortData {
            rows.append(Row(title: "Per-port details aren't available on this Mac (\(ErrorCode.noPortData.rawValue))"))
        }
        for p in s.ports {
            rows.append(portRow(p, s))
        }
        if s.ports.filter(\.hasSource).count > 1 {
            rows.append(Row(title: "A MacBook takes power from one charger at a time."))
        }
        return rows
    }

    static func batteryLine(_ s: PowerSnapshot) -> String {
        let pct = s.batteryPercent.map { "Battery \($0)%" } ?? "Battery"
        if !s.externalConnected {
            return "\(pct) · supplying \(Fmt.watts(abs(s.batteryWatts)))"
        }
        if s.batteryWatts > 0.3 { return "\(pct) · charging at \(Fmt.watts(s.batteryWatts))" }
        if s.batteryWatts < -0.3 { return "\(pct) · helping the charger with \(Fmt.watts(-s.batteryWatts))" }
        return "\(pct) · \(s.fullyCharged ? "full, " : "")not charging"
    }

    static func portRow(_ p: ChargePort, _ s: PowerSnapshot) -> Row {
        guard p.hasSource else {
            return Row(title: "\(p.name): no power source", symbol: "circle.dashed")
        }
        var sub: [String] = []
        if let v = p.vendorName { sub.append("Made by: \(v)") }
        sub.append("Most it can give: \(Fmt.watts(p.bestWatts))")
        if p.inUse {
            sub.append("Status: in use, the Mac is drawing \(Fmt.watts(s.inputWatts)) from it")
        } else {
            sub.append("Status: standby (the Mac is using another charger)")
        }
        if !p.offers.isEmpty {
            sub.append("—")
            sub.append("Voltages it offers:")
            for o in p.offers {
                let chosen = p.inUse && o.kind == .fixed && s.adapterVolts > 0 && abs(o.maxVolts - s.adapterVolts) < 0.3
                sub.append((chosen ? "✓ " : "") + o.label)
            }
        }
        let status = p.inUse ? "in use" : "standby"
        let kind = p.inUse ? "\(Fmt.watts(p.bestWatts)) charger" : "up to \(Fmt.watts(p.bestWatts))"
        return Row(title: "\(p.name): \(kind) · \(status)", enabled: true,
                   symbol: p.inUse ? "bolt.fill" : "bolt", sub: sub)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let menu = NSMenu()
    /// The live rows' items, one per Row, for updating titles in place.
    private var liveItems: [NSMenuItem] = []
    /// Everything inserted for the live rows, separators included, for removal.
    private var liveAll: [NSMenuItem] = []
    private var liveRows: [Row] = []
    private var liveEnd: NSMenuItem!
    private var updateMenuItem: NSMenuItem!
    private var loginMenuItem: NSMenuItem!
    private var wattsMenuItem: NSMenuItem!
    private var problemMenuItem: NSMenuItem!
    private var timer: Timer?
    private var menuOpen = false
    private var snapshot = PowerSnapshot()
    private var lastReadError: ErrorCode?

    private var showWatts: Bool {
        get { UserDefaults.standard.object(forKey: "showWatts") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "showWatts") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.imagePosition = .imageLeading
        buildMenu()
        statusItem.menu = menu

        ErrorReporter.shared.onChange = { [weak self] in self?.refreshProblemItem() }
        Updater.shared.onChange = { [weak self] in self?.refreshUpdateItem() }
        Updater.shared.startAutomaticChecks()
        reportFailedUpdateIfAny()

        refresh()
        scheduleTimer(interval: 5)
    }

    // MARK: - Reading

    private func scheduleTimer(interval: TimeInterval) {
        timer?.invalidate()
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func refresh() {
        do {
            snapshot = try PowerReader.read()
            lastReadError = nil
            if !snapshot.hasPortData { reportOnce(AppError(.noPortData, "PortControllerInfo missing"), surface: .logOnly) }
        } catch {
            let e = AppError(wrapping: error)
            reportOnce(e, surface: .menu)
            snapshot = PowerSnapshot()
        }
        refreshIcon()
        if menuOpen { updateLiveItems() }
    }

    private func reportOnce(_ e: AppError, surface: ErrorReporter.Surface) {
        guard lastReadError != e.code else { return }
        lastReadError = e.code
        ErrorReporter.shared.report(e, surface: surface)
    }

    // MARK: - Status item

    private func refreshIcon() {
        guard let button = statusItem.button else { return }
        let name: String
        if Updater.shared.available != nil { name = "arrow.up.circle.fill" }
        else if snapshot.externalConnected { name = "bolt.fill" }
        else { name = "bolt.slash" }
        let image = NSImage(systemSymbolName: name, accessibilityDescription: "ChargerBar")
        image?.isTemplate = true
        button.image = image
        if showWatts && snapshot.externalConnected {
            button.title = " " + Fmt.watts(snapshot.inputWatts).replacingOccurrences(of: " ", with: "")
            button.font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        } else {
            button.title = ""
        }
        button.toolTip = snapshot.externalConnected
            ? "Drawing \(Fmt.watts(snapshot.inputWatts)) from \(snapshot.activePort?.name ?? "the charger")"
            : "On battery"
    }

    // MARK: - Menu

    private func buildMenu() {
        problemMenuItem = NSMenuItem(title: "", action: #selector(showPendingProblem), keyEquivalent: "")
        problemMenuItem.target = self
        problemMenuItem.isHidden = true
        menu.addItem(problemMenuItem)

        liveEnd = .separator()
        menu.addItem(liveEnd)

        wattsMenuItem = NSMenuItem(title: "Show Watts in Menu Bar", action: #selector(toggleWatts), keyEquivalent: "")
        wattsMenuItem.target = self
        menu.addItem(wattsMenuItem)

        loginMenuItem = NSMenuItem(title: "Open at Login", action: #selector(toggleOpenAtLogin), keyEquivalent: "")
        loginMenuItem.target = self
        menu.addItem(loginMenuItem)
        menu.addItem(.separator())

        updateMenuItem = NSMenuItem(title: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "")
        updateMenuItem.target = self
        menu.addItem(updateMenuItem)

        let source = NSMenuItem(title: "Update Source…", action: #selector(editUpdateSource), keyEquivalent: "")
        source.target = self
        menu.addItem(source)

        let github = NSMenuItem(title: "ChargerBar on GitHub", action: #selector(openGitHub), keyEquivalent: "")
        github.target = self
        menu.addItem(github)

        let version = NSMenuItem(title: "Version \(AppVersion.version)", action: nil, keyEquivalent: "")
        version.isEnabled = false
        menu.addItem(version)
        menu.addItem(.separator())

        menu.addItem(NSMenuItem(title: "Quit ChargerBar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        menu.delegate = self
        menu.autoenablesItems = false
    }

    func menuWillOpen(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        menuOpen = true
        loginMenuItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        wattsMenuItem.state = showWatts ? .on : .off
        refreshProblemItem()
        refresh()
        scheduleTimer(interval: 1)
    }

    func menuDidClose(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        menuOpen = false
        scheduleTimer(interval: 5)
    }

    /// Rewrites the live rows. Titles are changed in place when only numbers
    /// moved, so an open submenu stays open; the rows are rebuilt when the
    /// set of ports or offers changed.
    private func updateLiveItems() {
        let rows = MenuModel.rows(snapshot)
        let sameShape = rows.count == liveRows.count
            && zip(rows, liveRows).allSatisfy { $0.sub == $1.sub && $0.enabled == $1.enabled }
        if sameShape {
            for (item, row) in zip(liveItems, rows) { style(item, row) }
            liveRows = rows
            return
        }
        liveAll.forEach(menu.removeItem)
        liveAll = []
        liveItems = []
        var at = menu.index(of: liveEnd)
        for (i, row) in rows.enumerated() {
            if row.title == "Chargers by Port", i > 0 {
                let sep = NSMenuItem.separator()
                menu.insertItem(sep, at: at); at += 1
                liveAll.append(sep)
            }
            let item = NSMenuItem(title: row.title, action: row.enabled ? #selector(noop) : nil, keyEquivalent: "")
            item.target = self
            style(item, row)
            if !row.sub.isEmpty {
                let sub = NSMenu()
                sub.autoenablesItems = false
                for line in row.sub {
                    if line == "—" { sub.addItem(.separator()); continue }
                    let checked = line.hasPrefix("✓ ")
                    let s = NSMenuItem(title: checked ? String(line.dropFirst(2)) : line, action: nil, keyEquivalent: "")
                    s.isEnabled = false
                    s.state = checked ? .on : .off
                    sub.addItem(s)
                }
                item.submenu = sub
            }
            menu.insertItem(item, at: at); at += 1
            liveAll.append(item)
            liveItems.append(item)
        }
        liveRows = rows
    }

    private func style(_ item: NSMenuItem, _ row: Row) {
        item.isEnabled = row.enabled || !row.sub.isEmpty
        let font = row.bold ? NSFont.boldSystemFont(ofSize: NSFont.systemFontSize)
                            : NSFont.menuFont(ofSize: NSFont.systemFontSize)
        let color: NSColor = (row.enabled || row.bold) ? .labelColor : .secondaryLabelColor
        item.attributedTitle = NSAttributedString(string: row.title, attributes: [.font: font, .foregroundColor: color])
        item.title = row.title
        if let sym = row.symbol {
            item.image = NSImage(systemSymbolName: sym, accessibilityDescription: nil)
        } else {
            item.image = nil
        }
    }

    @objc private func noop() {}

    @objc private func toggleWatts() {
        showWatts.toggle()
        wattsMenuItem.state = showWatts ? .on : .off
        refreshIcon()
    }

    @objc private func toggleOpenAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            ErrorReporter.shared.report(AppError(.loginItemFailed, error.localizedDescription),
                                        surface: .alert, title: "Couldn't change Open at Login")
        }
        loginMenuItem.state = service.status == .enabled ? .on : .off
    }

    // MARK: - Updates

    private func refreshUpdateItem() {
        if let m = Updater.shared.available {
            updateMenuItem.title = "⬆︎ Install Update to v\(m.version)…"
        } else {
            updateMenuItem.title = "Check for Updates…"
        }
        refreshIcon()
    }

    @objc private func checkForUpdates() {
        if let m = Updater.shared.available {
            offerInstall(m)
            return
        }
        updateMenuItem.title = "Checking for Updates…"
        Updater.shared.check { [weak self] result in
            guard let self else { return }
            self.refreshUpdateItem()
            switch result {
            case .success(let m?):
                self.offerInstall(m)
            case .success(nil):
                let alert = NSAlert()
                alert.messageText = "ChargerBar is up to date"
                alert.informativeText = "You're running v\(AppVersion.version), the newest version available."
                NSApp.activate(ignoringOtherApps: true)
                alert.runModal()
            case .failure(let error):
                self.showUpdateError(error)
            }
        }
    }

    private func offerInstall(_ m: UpdateManifest) {
        let alert = NSAlert()
        alert.messageText = "Update to ChargerBar v\(m.version)?"
        var info = "You have v\(AppVersion.version)."
        if let notes = m.notes, !notes.isEmpty { info += "\n\nWhat's new:\n\(notes)" }
        info += "\n\nChargerBar will quit, update itself and reopen. Your settings are kept."
            + " It uses no special permissions, so there's nothing to re-grant afterwards."
        alert.informativeText = info
        alert.addButton(withTitle: "Install and Relaunch")
        alert.addButton(withTitle: "Later")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        updateMenuItem.title = "Installing Update…"
        updateMenuItem.isEnabled = false
        Updater.shared.install(m) { [weak self] error in
            self?.updateMenuItem.isEnabled = true
            self?.refreshUpdateItem()
            self?.showUpdateError(error)
        }
    }

    private func showUpdateError(_ error: Error) {
        let e = AppError(wrapping: error)
        let sourceProblem = e.code == .noUpdateSource || e.code == .badUpdateSource
        let picked = ErrorReporter.shared.present(e, title: "Couldn't update ChargerBar",
                                                  actions: sourceProblem ? ["Set Update Source…"] : [])
        if picked == 0 { editUpdateSource() }
    }

    /// The swap script leaves a coded marker when installing an update fails
    /// and it has put the previous version back.
    private func reportFailedUpdateIfAny() {
        let marker = Updater.swapFailureMarker
        guard let text = try? String(contentsOf: marker, encoding: .utf8) else { return }
        try? FileManager.default.removeItem(at: marker)
        let parts = text.split(separator: "|", maxSplits: 1).map(String.init)
        let code = parts.first.flatMap { ErrorCode(rawValue: $0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            ?? .updateSwapFailed
        ErrorReporter.shared.report(AppError(code, parts.count > 1 ? parts[1] : nil),
                                    surface: .alert, title: "Couldn't install the update")
    }

    private func refreshProblemItem() {
        if let p = ErrorReporter.shared.pending {
            problemMenuItem.title = "⚠️ Problem \(p.code.rawValue) — click for details"
            problemMenuItem.toolTip = ErrorReporter.tooltip
            problemMenuItem.isHidden = false
        } else {
            problemMenuItem.isHidden = true
        }
    }

    @objc private func showPendingProblem() {
        guard let p = ErrorReporter.shared.pending else { return }
        ErrorReporter.shared.clearPending()
        ErrorReporter.shared.present(p, title: "ChargerBar ran into a problem")
    }

    @objc private func editUpdateSource() {
        let alert = NSAlert()
        alert.messageText = "Update Source"
        alert.informativeText = "Where ChargerBar looks for new versions: a web link or a file path to a latest.json feed. "
            + "Leave it empty to use the built-in source"
            + (AppVersion.updateFeed.isEmpty ? " (none in this build)." : ":\n\(AppVersion.updateFeed)")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 380, height: 24))
        field.stringValue = UserDefaults.standard.string(forKey: "updateFeed") ?? ""
        field.placeholderString = AppVersion.updateFeed.isEmpty ? "https://…/latest.json" : AppVersion.updateFeed
        alert.accessoryView = field
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let value = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if !value.isEmpty && Updater.url(from: value) == nil {
            showUpdateError(AppError(.badUpdateSource, value))
            return
        }
        Updater.shared.feed = value
        Updater.shared.check { _ in }
    }

    @objc private func openGitHub() {
        if let url = URL(string: "https://github.com/jonpikereally/ChargerBar") { NSWorkspace.shared.open(url) }
    }
}

// `ChargerBar --dump` prints what the menu would show and exits (for testing
// from Terminal without clicking anything).
if CommandLine.arguments.contains("--dump") {
    do {
        let s = try PowerReader.read()
        for row in MenuModel.rows(s) {
            print((row.bold ? "## " : "") + row.title)
            for line in row.sub { print("      " + line) }
        }
        exit(0)
    } catch {
        let e = AppError(wrapping: error)
        print("Error \(e.code.rawValue): \(e.code.summary) \(e.detail ?? "")")
        exit(1)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
