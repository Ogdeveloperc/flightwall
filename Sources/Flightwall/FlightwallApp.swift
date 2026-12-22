import AppKit
import Carbon.HIToolbox
import IOKit.ps
import ServiceManagement
import Sparkle
import SwiftUI

@main
enum FlightwallApp {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let controller = FlightwallController()
        app.delegate = controller
        app.run()
        withExtendedLifetime(controller) {}
    }
}

@MainActor
final class FlightwallController: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    /// Sparkle: checks the GitHub appcast once a day and asks before installing. Started only after setup.
    private let updater = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)
    private var updaterStarted = false
    private enum Status {
        case waiting, loading, ready, rateLimited(Date), failure(String)
    }

    private let client = ADSBClient()
    private let routes = RouteLookup()
    private let overlay = DesktopOverlay()
    private let defaults = UserDefaults.standard
    private var pollInterval: TimeInterval { economy ? 30 : 15 }
    private let heldPollInterval: TimeInterval = 5
    private let notifier = EmergencyNotifier()
    private let prefs = AppPreferences()
    private let liveLocation = LiveLocation()
    private let speaker = Speaker()
    private var usedSource = ADSBClient.Source.adsbFi
    private var sightings = SightingLog.load()
    private var replayBuffer = ReplayBuffer()
    private var replayTimer: Timer?
    private var liveTracks: [String: AircraftTrack]?
    private var replayStart = Date.now
    private let photos = PlanePhotoLookup()
    private var economy = false
    private var powerCheckedAt = Date.distantPast
    private var quickRetries = 0
    private var radarOpacity = 0.33
    private var planeOpacity = 1.0
    private var cardOpacity = 1.0
    private var markerScale = 1.0
    private var mapEnabled = false
    private var mapOpacity = 0.3
    private var markerColor = "airline"
    private var showRings: Bool { radarOpacity > 0 }
    private var hideFromSharing = false
    private var emergencyAlerts = true
    private var statusItem: NSStatusItem?
    private let controlPanel = NSPopover()
    private let controls = FlightControlsState()
    private var settings: FlightSettings?
    private var settingsWindow: NSWindow?
    private var showingWizard = false
    private var wizardDraft: WizardDraft?
    private var sightingsDirty = false
    private var sightingsSavedAt = Date.distantPast
    private var enabled = true
    private var showTrails = true
    private var allScreens = true
    private var minAltitude = 0
    private var screenSleeping = false
    private var tracks: [String: AircraftTrack] = [:]
    private var status = Status.waiting
    private var lastSuccess: Date?
    private var fetchTask: Task<Void, Never>?
    private var nextPoll = Date.distantPast
    private var earliestRequest = Date.distantPast
    private var consecutiveFailures = 0
    private var tick: Timer?
    private var animation: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        prefs.onChange = { [weak self] in
            self?.render(at: .now)
            self?.updateMenuTitle()
            self?.applyHotkeys()
            self?.syncControls()
            self?.applyLiveLocation()
            self?.askForNotificationsIfNeeded()
        }
        liveLocation.onMove = { [weak self] here in self?.followLocation(here) }
        liveLocation.onAuthorizationChange = { [weak self] in self?.syncControls() }
        notifyState = NotifyState(prefs)
        buildMainMenu()
        // An upgrade from a version without the wizard (location set, wizard never started) skips it.
        // A wizard that was started but not finished comes back until "Bitir" is pressed.
        if defaults.data(forKey: "flightSettings") != nil, !defaults.bool(forKey: "wizardPending") { defaults.set(true, forKey: "onboarded") }
        applyHotkeys()
        applyLiveLocation()
        startUpdater()
        if let data = defaults.data(forKey: "flightSettings"),
           let saved = try? JSONDecoder().decode(FlightSettings.self, from: data), saved.isValid {
            settings = saved
        }
        enabled = defaults.object(forKey: "overlayEnabled") as? Bool ?? true
        showTrails = defaults.object(forKey: "showTrails") as? Bool ?? true
        allScreens = defaults.object(forKey: "allScreens") as? Bool ?? true
        planeOpacity = (defaults.object(forKey: "planeOpacity") as? Double).map { min(max($0, 0.2), 1) } ?? 1
        cardOpacity = (defaults.object(forKey: "cardOpacity") as? Double).map { min(max($0, 0.3), 1) } ?? 1
        markerScale = (defaults.object(forKey: "markerScale") as? Double).map { min(max($0, 0.7), 1.8) } ?? 1
        mapEnabled = defaults.bool(forKey: "mapEnabled")
        mapOpacity = (defaults.object(forKey: "mapOpacity") as? Double).map { min(max($0, 0.05), 0.8) } ?? 0.3
        radarOpacity = (defaults.object(forKey: "radarOpacity") as? Double).map { min(max($0, 0), 1) } ?? 0.33
        markerColor = defaults.string(forKey: "markerColor") ?? (defaults.bool(forKey: "whiteMarkers") ? "white" : "airline")
        hideFromSharing = defaults.object(forKey: "hideFromSharing") as? Bool ?? false
        emergencyAlerts = defaults.object(forKey: "emergencyAlerts") as? Bool ?? true
        overlay.hidesFromSharing = hideFromSharing
        // New users are asked in the setup guide, not before it.
        if emergencyAlerts, defaults.bool(forKey: "onboarded") { notifier.requestPermission() }
        economy = Self.isEconomyPower
        minAltitude = FlightControlsState.altitudeChoices.contains(defaults.integer(forKey: "minAltitude"))
            ? defaults.integer(forKey: "minAltitude") : 0
        overlay.onSelection = { [weak self] in
            guard let self else { return }
            let now = Date.now
            self.render(at: now)
            self.updateRoutes(at: now)
            if self.overlay.heldID != nil {
                self.refresh()
            }
        }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(toggleControlPanel)
        statusItem = item
        updateMenuTitle()

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(sleepDisplay), name: NSWorkspace.screensDidSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(wakeDisplay), name: NSWorkspace.screensDidWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(sleepDisplay), name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        workspace.addObserver(self, selector: #selector(wakeDisplay), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(powerChanged), name: .NSProcessInfoPowerStateDidChange, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(screenChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil
        )

        let timer = Timer(timeInterval: 1, target: self, selector: #selector(tickNow), userInfo: nil, repeats: true)
        timer.tolerance = 0.15
        tick = timer
        RunLoop.main.add(timer, forMode: .common)
        tickNow()
        NSApp.setActivationPolicy(.accessory)
        if !defaults.bool(forKey: "onboarded") {
            defaults.set(true, forKey: "wizardPending")
            DispatchQueue.main.async { [weak self] in self?.showSettings(wizard: true) }
        }
        refreshNotifications()
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshNotifications() }
        }

    }

    /// Which features send notifications; turning one on asks for the macOS permission.
    private struct NotifyState: Equatable {
        var watchRules = 0
        var dailySummary = false
        var sightingLog = false

        init() {}
        @MainActor init(_ prefs: AppPreferences) {
            watchRules = prefs.watchRules.count
            dailySummary = prefs.dailySummary
            sightingLog = prefs.sightingLog
        }

        func turnedOn(since old: NotifyState) -> Bool {
            watchRules > old.watchRules || (dailySummary && !old.dailySummary) || (sightingLog && !old.sightingLog)
        }
    }

    private var notifyState = NotifyState()

    private func askForNotificationsIfNeeded() {
        let now = NotifyState(prefs)
        defer { notifyState = now }
        guard isSetUp, now.turnedOn(since: notifyState) else { return }
        Task { @MainActor in
            await notifier.requestPermissionIfUndetermined()
            refreshNotifications()
        }
    }

    /// Without a main menu ⌘V, ⌘C, ⌘A and ⌘W do nothing in the text fields and windows.
    private func buildMainMenu() {
        let main = NSMenu()
        func add(_ title: String, to menu: NSMenu, action: Selector?, key: String, modifiers: NSEvent.ModifierFlags = .command) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = modifiers
            menu.addItem(item)
        }
        func submenu(_ title: String) -> NSMenu {
            let item = NSMenuItem()
            main.addItem(item)
            let menu = NSMenu(title: title)
            item.submenu = menu
            return menu
        }
        let app = submenu("Flightwall")
        let check = NSMenuItem(title: L("Güncellemeleri denetle…"), action: #selector(checkForUpdates), keyEquivalent: "")
        check.target = self
        app.addItem(check)
        app.addItem(.separator())
        add(L("Çıkış"), to: app, action: #selector(NSApplication.terminate(_:)), key: "q")
        let edit = submenu(L("Düzen"))
        add(L("Geri Al"), to: edit, action: Selector(("undo:")), key: "z")
        add(L("Yinele"), to: edit, action: Selector(("redo:")), key: "z", modifiers: [.command, .shift])
        edit.addItem(.separator())
        add(L("Kes"), to: edit, action: #selector(NSText.cut(_:)), key: "x")
        add(L("Kopyala"), to: edit, action: #selector(NSText.copy(_:)), key: "c")
        add(L("Yapıştır"), to: edit, action: #selector(NSText.paste(_:)), key: "v")
        add(L("Tümünü Seç"), to: edit, action: #selector(NSText.selectAll(_:)), key: "a")
        let window = submenu(L("Pencere"))
        add(L("Kapat"), to: window, action: #selector(NSWindow.performClose(_:)), key: "w")
        NSApp.mainMenu = main
        NSApp.windowsMenu = window
    }

    func applicationWillTerminate(_ notification: Notification) {
        if sightingsDirty { sightings.save() }
        routes.flush()
        fetchTask?.cancel()
        tick?.invalidate()
        animation?.invalidate()
        overlay.clear()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !controlPanel.isShown {
            toggleControlPanel()
        }
        return true
    }

    @objc private func toggleControlPanel() {
        if controlPanel.isShown {
            controlPanel.close()
            return
        }
        guard let button = statusItem?.button, button.window != nil else { return }
        syncControls()
        if controlPanel.contentViewController == nil {
            let view = FlightControlsView(state: controls, actions: actions)
            let host = NSHostingController(rootView: view)
            controlPanel.behavior = .transient
            controlPanel.delegate = self
            controlPanel.contentViewController = host
            host.sizingOptions = [.preferredContentSize]
        }
        controlPanel.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        button.highlight(true)
    }

    func popoverDidClose(_ notification: Notification) {
        statusItem?.button?.highlight(false)
    }

    private lazy var actions = FlightActions(
        setOverlayEnabled: { [weak self] value in self?.setOverlayEnabled(value) },
        setTrailsVisible: { [weak self] value in self?.setTrailsVisible(value) },
        setRadarOpacity: { [weak self] value in self?.setRadarOpacity(value) },
        setPlaneOpacity: { [weak self] value in self?.setPlaneOpacity(value) },
        setCardOpacity: { [weak self] value in self?.setCardOpacity(value) },
        setMarkerScale: { [weak self] value in self?.setMarkerScale(value) },
        setMapEnabled: { [weak self] value in self?.setMapEnabled(value) },
        setMapOpacity: { [weak self] value in self?.setMapOpacity(value) },
        setMarkerColor: { [weak self] value in self?.setMarkerColor(value) },
        setHideFromSharing: { [weak self] value in self?.setHideFromSharing(value) },
        setEmergencyAlerts: { [weak self] value in self?.setEmergencyAlerts(value) },
        requestNotifications: { [weak self] in self?.requestNotifications() },
        setAllScreens: { [weak self] value in self?.setAllScreens(value) },
        setMinAltitude: { [weak self] value in self?.setMinAltitude(value) },
        setLaunchAtLogin: { [weak self] value in self?.setLaunchAtLogin(value) },
        setPhotoContact: { [weak self] value in self?.setPhotoContact(value) },
        saveSettings: { [weak self] value in
            // Picking a different place by hand ends live tracking; otherwise it would pull the area straight back.
            if let self, self.prefs.liveLocation, let current = self.settings {
                let moved = value.center.offset(from: current.center)
                if (moved.east * moved.east + moved.north * moved.north).squareRoot() > 1 { self.prefs.liveLocation = false }
            }
            self?.save(value)
        },
        refresh: { [weak self] in self?.refresh() },
        openSettings: { [weak self] in self?.showSettings(wizard: false, afterClosingMenu: true) },
        runWizard: { [weak self] in self?.showSettings(wizard: true, afterClosingMenu: self?.controlPanel.isShown == true) },
        finishWizard: { [weak self] in self?.finishWizard() },
        openSource: { [weak self] in self?.openSource() },
        openFlight: { [weak self] id in self?.openFlight(id) },
        copyCard: { [weak self] id in self?.copyCard(id) },
        startReplay: { [weak self] in self?.startReplay() },
        checkForUpdates: { [weak self] in self?.checkForUpdates() },
        quit: { [weak self] in self?.quit() }
    )

    private func setPhotoContact(_ value: String) {
        defaults.set(value, forKey: "photoContact")
        syncControls()
    }

    private func showSettings(wizard: Bool, afterClosingMenu: Bool = false) {
        if afterClosingMenu {
            // Close the popover first, then open the window on the next turn of the run loop.
            controlPanel.close()
            DispatchQueue.main.async { [weak self] in self?.showSettings(wizard: wizard) }
            return
        }
        // An open setup guide stays: "Ayarlar…" and a second "Kurulumu tamamla" bring it forward.
        if showingWizard, let window = settingsWindow {
            present(window)
            return
        }
        settingsWindow?.close()
        let draft = WizardDraft()
        if wizard {
            draft.settings = settings
            draft.placeName = defaults.string(forKey: "locationName") ?? ""
            draft.placeNameFor = defaults.string(forKey: "locationNameFor") ?? ""
            draft.launchAtLogin = SMAppService.mainApp.status == .enabled
            draft.mapEnabled = mapEnabled
            draft.hideFromSharing = hideFromSharing
            draft.emergencyAlerts = emergencyAlerts
            draft.photoContact = defaults.string(forKey: "photoContact") ?? ""
            draft.liveLocation = prefs.liveLocation
            wizardDraft = draft
        }
        let host: NSHostingController<AnyView> = NSHostingController(rootView: wizard
            ? AnyView(WizardView(state: controls, actions: actions, draft: draft).buttonStyle(.glass).windowBackdrop())
            : AnyView(SettingsView(state: controls, actions: actions, prefs: prefs).buttonStyle(.glass).windowBackdrop()))
        let window = NSWindow(contentViewController: host)
        window.title = wizard ? L("Flightwall — Kurulum") : L("Flightwall — Ayarlar")
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.isOpaque = false
        window.backgroundColor = .clear
        // Size the window to the fixed-size content explicitly; otherwise it opens with no height.
        window.setContentSize(host.view.fittingSize)
        window.collectionBehavior = [.moveToActiveSpace]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        window.level = .floating
        settingsWindow = window
        showingWizard = wizard
        syncControls()
        NSApp.setActivationPolicy(.regular)
        present(window)
    }

    private func present(_ window: NSWindow) {
        NSApp.setActivationPolicy(.regular)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            window.orderFrontRegardless()
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
        }
    }

    /// Applies everything the setup guide collected. Until now nothing was saved, requested or registered.
    private func finishWizard() {
        guard let draft = wizardDraft else { return }
        defaults.set(true, forKey: "onboarded")
        defaults.set(false, forKey: "wizardPending")
        defaults.set(draft.placeName, forKey: "locationName")
        defaults.set(draft.placeNameFor, forKey: "locationNameFor")
        defaults.set(draft.photoContact, forKey: "photoContact")
        if draft.launchAtLogin != (SMAppService.mainApp.status == .enabled) { setLaunchAtLogin(draft.launchAtLogin) }
        mapEnabled = draft.mapEnabled
        defaults.set(mapEnabled, forKey: "mapEnabled")
        setHideFromSharing(draft.hideFromSharing)
        emergencyAlerts = draft.emergencyAlerts
        defaults.set(emergencyAlerts, forKey: "emergencyAlerts")
        prefs.liveLocation = draft.liveLocation
        startUpdater()
        if let chosen = draft.settings, chosen.isValid { save(chosen) }
        applyHotkeys()
        applyLiveLocation()
        refresh()
        if emergencyAlerts { requestNotifications() }
        wizardDraft = nil
        syncControls()
        settingsWindow?.close()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        if NSApp.isActive { settingsWindow?.level = .normal }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard showingWizard, !defaults.bool(forKey: "onboarded") else { return true }
        let alert = NSAlert()
        alert.messageText = L("Kurulum bitmedi")
        alert.informativeText = L("Şimdi kapatırsan seçtiklerin kaydedilmez ve kurulum bir sonraki açılışta yeniden gelir. Kurulum bitene kadar uçak görünmez.")
        alert.addButton(withTitle: L("Kuruluma devam et"))
        alert.addButton(withTitle: L("Yine de kapat"))
        return alert.runModal() == .alertSecondButtonReturn
    }

    func windowWillClose(_ notification: Notification) {
        guard (notification.object as? NSWindow) === settingsWindow else { return }
        settingsWindow = nil
        wizardDraft = nil
        showingWizard = false
        NSApp.setActivationPolicy(.accessory)
    }

    private func syncControls() {
        var snapshot = FlightControlsState.Snapshot(
            status: statusTitle,
            overlayEnabled: enabled,
            trailsVisible: showTrails,
            radarOpacity: radarOpacity,
            planeOpacity: planeOpacity,
            cardOpacity: cardOpacity,
            markerScale: markerScale,
            mapEnabled: mapEnabled,
            mapOpacity: mapOpacity,
            markerColor: markerColor,
            hideFromSharing: hideFromSharing,
            emergencyAlerts: emergencyAlerts,
            allScreens: allScreens,
            minAltitude: minAltitude,
            launchAtLogin: SMAppService.mainApp.status == .enabled,
            nearby: nearbyRows(),
            canRefresh: isSetUp && enabled && !screenSleeping && settings != nil
                && fetchTask == nil && Date.now >= earliestRequest
        )
        snapshot.settings = settings
        snapshot.profiles = prefs.profiles
        snapshot.notificationsDenied = notificationsDenied
        snapshot.locationDenied = liveLocation.isDenied
        snapshot.isSetUp = isSetUp
        snapshot.sourceName = usedSource.name
        snapshot.canReplay = prefs.replay && replayBuffer.frames.count > 3 && liveTracks == nil
        snapshot.photoContact = defaults.string(forKey: "photoContact") ?? ""
        if controls.snapshot != snapshot { controls.snapshot = snapshot }
    }

    private var statusTitle: String {
        if !isSetUp { return L("Kurulum bitmedi") }
        if !enabled { return L("Masaüstü katmanı kapalı") }
        guard settings != nil else { return L("Konum seçilmedi") }
        switch status {
        case .waiting: return L("İlk gözlem bekleniyor")
        case .loading: return L("Uçuş verisi alınıyor…")
        case .ready:
            let time = (lastSuccess?.formatted(date: .omitted, time: .shortened) ?? "—") + (usedSource == .adsbFi ? "" : " · " + usedSource.name)
            let count = visibleTracks.count
            if tracks.isEmpty { return L("Yakında uçak yok · %@", time) }
            return count == tracks.count ? L("%d uçak · %@", count, time) : L("%d / %d uçak · %@", count, tracks.count, time)
        case .rateLimited(let until): return L("İstek sınırı · %@", until.formatted(date: .omitted, time: .shortened))
        case .failure(let description): return description
        }
    }

    private func postDailySummary(at now: Date) {
        guard prefs.dailySummary, prefs.sightingLog else { return }
        let today = SightingLog.dayKey(now)
        guard Calendar.current.component(.hour, from: now) >= Int(prefs.summaryHour),
              defaults.string(forKey: "lastSummaryDay") != today,
              let text = sightings.summary(for: now) else { return }
        defaults.set(today, forKey: "lastSummaryDay")
        notifier.post(title: "Flightwall", body: text, id: "summary|\(today)")
    }

    /// False until the setup guide is finished: nothing runs in the background before that.
    private var isSetUp: Bool { defaults.bool(forKey: "onboarded") }

    private func startUpdater() {
        guard isSetUp, !updaterStarted else { return }
        updaterStarted = true
        updater.startUpdater()
    }

    @objc private func checkForUpdates() {
        controlPanel.close()
        startUpdater()
        NSApp.activate()
        updater.checkForUpdates(nil)
    }

    private func applyHotkeys() {
        guard isSetUp else { return }
        Hotkeys.set(id: 1, keyCode: kVK_ANSI_F, modifiers: prefs.hotkeyLayer.modifiers) { [weak self] in
            guard let self else { return }
            setOverlayEnabled(!enabled)
        }
        Hotkeys.set(id: 2, keyCode: kVK_ANSI_N, modifiers: prefs.hotkeyCard.modifiers) { [weak self] in
            guard let self, enabled, let nearest = featured else { return }
            overlay.pin(nearest.id, seconds: 6)
            render(at: .now)
            DispatchQueue.main.asyncAfter(deadline: .now() + 6.2) { [weak self] in self?.render(at: .now) }
        }
    }

    private func updateMenuTitle() {
        guard let button = statusItem?.button else { return }
        button.image = NSImage(systemSymbolName: "airplane", accessibilityDescription: "Flightwall")
        let count = enabled && lastSuccess != nil ? visibleTracks.count : nil
        var title = settings == nil ? "Flightwall" : count.map { " \($0)" } ?? ""
        if settings != nil, count != nil {
            switch prefs.menuBarMode {
            case .count: break
            case .off: title = ""
            case .nearest: title = featured.map { " " + $0.label } ?? ""
            }
        }
        if button.title != title { button.title = title }
        button.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
        button.toolTip = "Flightwall"
    }

    private func setOverlayEnabled(_ enabled: Bool) {
        self.enabled = enabled
        defaults.set(enabled, forKey: "overlayEnabled")
        if enabled {
            refresh()
        } else {
            clear()
            syncControls()
        }
    }

    private func setTrailsVisible(_ visible: Bool) {
        showTrails = visible
        defaults.set(showTrails, forKey: "showTrails")
        render(at: .now)
        syncControls()
    }

    private func setPlaneOpacity(_ value: Double) {
        planeOpacity = min(max(value, 0.2), 1)
        defaults.set(planeOpacity, forKey: "planeOpacity")
        render(at: .now)
        syncControls()
    }

    private func setMapEnabled(_ value: Bool) {
        mapEnabled = value
        defaults.set(value, forKey: "mapEnabled")
        render(at: .now)
        syncControls()
    }

    private func setMapOpacity(_ value: Double) {
        mapOpacity = min(max(value, 0.05), 0.8)
        defaults.set(mapOpacity, forKey: "mapOpacity")
        render(at: .now)
        syncControls()
    }

    private func setMarkerScale(_ value: Double) {
        markerScale = min(max(value, 0.7), 1.8)
        defaults.set(markerScale, forKey: "markerScale")
        render(at: .now)
        syncControls()
    }

    private func setCardOpacity(_ value: Double) {
        cardOpacity = min(max(value, 0.3), 1)
        defaults.set(cardOpacity, forKey: "cardOpacity")
        render(at: .now)
        syncControls()
    }

    private func setRadarOpacity(_ value: Double) {
        radarOpacity = min(max(value, 0), 1)
        defaults.set(radarOpacity, forKey: "radarOpacity")
        render(at: .now)
        syncControls()
    }

    private func setMarkerColor(_ value: String) {
        markerColor = value
        defaults.set(value, forKey: "markerColor")
        render(at: .now)
        syncControls()
    }

    private func setHideFromSharing(_ value: Bool) {
        hideFromSharing = value
        defaults.set(value, forKey: "hideFromSharing")
        overlay.hidesFromSharing = value
        syncControls()
    }

    private var notificationsDenied = false

    private func requestNotifications() {
        notifier.requestPermission { [weak self] in Task { @MainActor in self?.refreshNotifications() } }
    }

    private func refreshNotifications() {
        Task { @MainActor in
            let denied = await notifier.isDenied()
            guard denied != notificationsDenied else { return }
            notificationsDenied = denied
            syncControls()
        }
    }

    private func setEmergencyAlerts(_ value: Bool) {
        emergencyAlerts = value
        defaults.set(value, forKey: "emergencyAlerts")
        if value { requestNotifications() }
        syncControls()
    }

    private static var isEconomyPower: Bool {
        if ProcessInfo.processInfo.isLowPowerModeEnabled { return true }
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeRetainedValue() as String? else { return false }
        return type == kIOPSBatteryPowerValue
    }

    @objc private func powerChanged() { refreshPowerState(force: true) }

    private func refreshPowerState(force: Bool = false) {
        let now = Date.now
        guard force || now.timeIntervalSince(powerCheckedAt) > 30 else { return }
        powerCheckedAt = now
        let value = Self.isEconomyPower
        guard value != economy else { return }
        economy = value
        animation?.invalidate()
        animation = nil
        startAnimationIfNeeded(at: now)
    }

    private func startAnimationIfNeeded(at now: Date) {
        guard animation == nil, tracks.values.contains(where: { $0.isMoving(at: now) }) else { return }
        let timer = Timer(timeInterval: economy ? 1 / 10 : 1 / 30, target: self, selector: #selector(animate), userInfo: nil, repeats: true)
        animation = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func setAllScreens(_ value: Bool) {
        allScreens = value
        defaults.set(value, forKey: "allScreens")
        overlay.clear()
        render(at: .now)
        syncControls()
    }

    private func setMinAltitude(_ value: Int) {
        minAltitude = value
        defaults.set(value, forKey: "minAltitude")
        render(at: .now)
        updateRoutes(at: .now)
        syncControls()
    }

    private func setLaunchAtLogin(_ value: Bool) {
        do {
            if value {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSSound.beep()
        }
        syncControls()
    }

    /// Photo for the aircraft whose card is open; fetched only while a card is held.
    private func photo(for hex: String) -> PlanePhoto? {
        let now = Date.now
        if let entry = photos.cached(hex, at: now) { return entry }
        photos.request(hex, at: now) { [weak self] in self?.render(at: .now) }
        return nil
    }

    private func nearbyRows() -> [FlightControlsState.Row] {
        let now = Date.now
        return visibleTracks.values
            .map { ($0, $0.position(at: now).distance) }
            .sorted { $0.1 < $1.1 }
            .prefix(5)
            .map { track, distance in
                let flight = track.observation
                let route = routes.route(for: flight, center: settings?.center, at: now)
                var parts: [String] = []
                if let type = flight.aircraftType { parts.append(type) }
                if let altitude = flight.altitude {
                    parts.append("\(altitude.formatted(.number.precision(.fractionLength(0)))) ft")
                }
                return FlightControlsState.Row(
                    id: flight.id,
                    title: flight.label,
                    route: route?.label,
                    detail: parts.joined(separator: " · "),
                    distance: "\(distance.formatted(.number.precision(.fractionLength(1)))) NM"
                )
            }
    }

    private func applyLiveLocation() {
        liveLocation.set(enabled: prefs.liveLocation && isSetUp)
    }

    private func followLocation(_ here: Coordinates) {
        guard isSetUp, prefs.liveLocation, let current = settings else { return }
        let moved = here.offset(from: current.center)
        guard (moved.east * moved.east + moved.north * moved.north).squareRoot() > 1 else { return }
        save(FlightSettings(center: here, radius: current.radius))
    }

    private func save(_ settings: FlightSettings) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: "flightSettings")
        let centerChanged = self.settings?.center != settings.center
        self.settings = settings
        updateMenuTitle()
        if centerChanged {
            // A new centre makes the old tracks and the replay wrong. A radius change alone keeps them;
            // aircraft outside the new radius drop out with the next fetch.
            replayBuffer.clear()
            replayTimer?.invalidate()
            replayTimer = nil
            liveTracks = nil
            clear()
        }
        refresh()
        syncControls()
    }

    @objc private func refresh() {
        nextPoll = .now
        tickNow()
    }

    private func openFlight(_ id: String) {
        controlPanel.close()
        let hex = id.trimmingCharacters(in: CharacterSet(charactersIn: "~"))
        let address = usedSource == .adsbLol ? "https://adsb.lol/?icao=\(hex)" : "https://globe.adsb.fi/?icao=\(hex)"
        if let url = URL(string: address) { NSWorkspace.shared.open(url) }
    }

    /// The nearby row's card as a picture on the pasteboard. Planespotters credit is part of the card when a photo shows.
    private func copyCard(_ id: String) {
        guard let track = tracks[id] else { return }
        let flight = track.observation
        let route = routes.route(for: flight, center: settings?.center, at: .now)
        let airline = AirlineLogoCatalog.identity(airline: route?.airline, callsign: flight.callsign)
        let view = FlightDetailsView(
            flight: flight, route: route, airline: airline, distance: (track.position(at: .now).distance * 10).rounded() / 10,
            photo: photos.cached(flight.id, at: .now) ?? nil, options: prefs.card, center: settings?.center, solid: true
        )
        let renderer = ImageRenderer(content: view.environment(\.colorScheme, .dark))
        renderer.scale = 2
        guard let image = renderer.nsImage else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([image])
        controlPanel.close()
    }

    private func startReplay() {
        guard liveTracks == nil, replayBuffer.frames.count > 3 else { return }
        controlPanel.close()
        liveTracks = tracks
        replayStart = .now
        animation?.invalidate()
        animation = nil
        let timer = Timer(timeInterval: 1.0 / 12, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.replayStep() }
        }
        replayTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func replayStep() {
        // The last hour plays in about 30 seconds.
        let fraction = Date.now.timeIntervalSince(replayStart) / 30
        guard fraction < 1, let frame = replayBuffer.frame(atFraction: fraction) else { return stopReplay() }
        var next: [String: AircraftTrack] = [:]
        for flight in frame.flights { next[flight.id] = AircraftTrack(flight, at: .now) }
        tracks = next
        render(at: .now)
    }

    private func stopReplay() {
        replayTimer?.invalidate()
        replayTimer = nil
        if let liveTracks { tracks = liveTracks }
        liveTracks = nil
        render(at: .now)
        syncControls()
    }

    private func openSource() {
        controlPanel.close()
        NSWorkspace.shared.open(URL(string: usedSource == .adsbLol ? "https://adsb.lol/" : "https://adsb.fi/")!)
    }

    private func quit() { NSApp.terminate(nil) }

    @objc private func sleepDisplay() {
        screenSleeping = true
        clear()
    }

    @objc private func wakeDisplay() {
        screenSleeping = false
        quickRetries = 3
        nextPoll = .now.addingTimeInterval(2)
        tickNow()
    }

    @objc private func screenChanged() { render(at: .now) }

    private func clear() {
        fetchTask?.cancel()
        fetchTask = nil
        tracks.removeAll()
        overlay.clear()
        animation?.invalidate()
        animation = nil
        status = .waiting
        lastSuccess = nil
    }

    @objc private func tickNow() {
        defer {
            if controlPanel.isShown { syncControls() }
        }
        refreshPowerState()
        guard isSetUp else { return }
        guard enabled, !screenSleeping else { return }
        overlay.releaseIfMouseUp()
        let now = Date.now
        if liveTracks != nil { return }
        postDailySummary(at: now)
        let previousCount = tracks.count
        tracks = tracks.filter { now.timeIntervalSince($0.value.observation.observedAt) < 45 }
        if tracks.count != previousCount { render(at: now) }
        updateRoutes(at: now)
        guard let settings, now >= nextPoll, now >= earliestRequest, fetchTask == nil else { return }
        fetch(settings, at: now)
    }

    private func fetch(_ settings: FlightSettings, at requestStarted: Date) {
        if lastSuccess == nil { status = .loading }
        if prefs.dataSource != .auto { usedSource = prefs.dataSource }
        earliestRequest = requestStarted.addingTimeInterval(2)
        fetchTask = Task {
            do {
                let result = try await client.nearby(settings, source: prefs.dataSource)
                let observations = result.aircraft
                usedSource = result.used
                try Task.checkCancellation()
                let now = Date.now
                fetchTask = nil
                consecutiveFailures = 0
                quickRetries = 0
                let interval = overlay.heldID == nil ? pollInterval : heldPollInterval
                nextPoll = requestStarted.addingTimeInterval(interval)
                lastSuccess = now
                status = .ready
                record(observations, at: now, interval: interval)
            } catch {
                guard !Task.isCancelled else { return }
                fetchTask = nil
                let now = Date.now
                consecutiveFailures = min(4, consecutiveFailures + 1)
                var delay = min(120, pollInterval * pow(2, Double(consecutiveFailures)))
                if quickRetries > 0 {
                    quickRetries -= 1
                    delay = 4
                }
                earliestRequest = now.addingTimeInterval(delay + Double.random(in: 0...3))
                if case ADSBClient.Failure.rateLimited(let until) = error {
                    earliestRequest = max(earliestRequest, until)
                    status = .rateLimited(earliestRequest)
                } else if case ADSBClient.Failure.http(let code) = error {
                    status = .failure(L("%@ yanıtı: HTTP %d", usedSource.name, code))
                } else if error is URLError {
                    status = .failure(L("%@ bağlantısı kurulamadı", usedSource.name))
                } else {
                    status = .failure(L("%@ verisi okunamadı", usedSource.name))
                }
                nextPoll = earliestRequest
            }
        }
    }

    private func record(_ observations: [AircraftObservation], at now: Date, interval: TimeInterval) {
        if prefs.replay { replayBuffer.append(observations, at: now) } else { replayBuffer.clear() }
        if liveTracks != nil {
            // A replay is on screen; keep the live picture for when it ends.
            liveTracks = Dictionary(uniqueKeysWithValues: observations.map { ($0.id, AircraftTrack($0, at: now)) })
            return
        }
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let duration = reduceMotion ? 0 : AircraftTrack.playbackDuration(pollInterval: interval)
        let observedIDs = Set(observations.map(\.id))
        tracks = tracks.filter { observedIDs.contains($0.key) }
        for flight in observations {
            if var existing = tracks[flight.id] {
                existing.append(flight, at: now, duration: duration)
                tracks[flight.id] = existing
            } else {
                tracks[flight.id] = AircraftTrack(flight, at: now)
            }
        }
        render(at: now)
        updateRoutes(at: now)
        if emergencyAlerts {
            for track in visibleTracks.values where track.observation.emergencyDescription != nil {
                let flight = track.observation
                if notifier.announce(flight, distance: track.position(at: now).distance), prefs.speech {
                    speaker.say(L("Acil durum: %@", flight.emergencyDescription ?? "") + ", " + flight.label)
                }
            }
        }
        if prefs.sightingLog {
            var found = false
            let before = sightings
            // The very first poll only fills the diary, so a new install does not announce everything at once.
            let seeding = sightings.types.isEmpty
            for track in tracks.values {
                let flight = track.observation
                let discoveries = sightings.record(flight, distance: track.position(at: now).distance, at: now)
                for item in discoveries where !seeding {
                    switch item {
                    case .newType(let type): notifier.post(title: L("Yeni tip: %@", type), body: flight.label, id: "type|\(type)")
                    case .newAirline(let code): notifier.post(title: L("Yeni havayolu: %@", code), body: flight.label, id: "airline|\(code)")
                    }
                }
                if !discoveries.isEmpty { found = true }
            }
            if sightings != before { sightingsDirty = true }
            // New types are saved at once; the day's records at most every five minutes.
            if found || (sightingsDirty && now.timeIntervalSince(sightingsSavedAt) >= 300) {
                sightings.save()
                sightingsDirty = false
                sightingsSavedAt = now
            }
        }
        if !prefs.watchRules.isEmpty {
            for track in visibleTracks.values {
                let flight = track.observation
                let distance = track.position(at: now).distance
                guard let rule = prefs.watchRules.first(where: {
                    Watchlist.matches($0, flight, distance: distance, overheadNM: prefs.overheadNM, overheadFeet: prefs.overheadFeet)
                }) else { continue }
                if notifier.announceWatch(flight, rule: rule, distance: distance, cooldown: prefs.watchCooldownMinutes * 60, now: now), prefs.speech {
                    let miles = distance.formatted(.number.precision(.fractionLength(1)))
                    speaker.say([flight.label, flight.aircraftType, L("%@ NM uzakta", miles)].compactMap { $0 }.joined(separator: ", "))
                }
            }
        }
        startAnimationIfNeeded(at: now)
    }

    @objc private func animate() {
        let now = Date.now
        render(at: now)
        if !tracks.values.contains(where: { $0.isMoving(at: now) }) {
            animation?.invalidate()
            animation = nil
        }
    }

    private var visibleTracks: [String: AircraftTrack] {
        guard minAltitude > 0 else { return tracks }
        return tracks.filter { ($0.value.observation.altitude ?? .infinity) >= Double(minAltitude) }
    }

    private var featured: AircraftObservation? {
        visibleTracks.values.map(\.observation).min { $0.position.distance < $1.position.distance }
    }

    private func render(at now: Date) {
        guard isSetUp else { overlay.clear(); return }
        guard enabled, !screenSleeping else { return }
        overlay.photoFor = { [weak self] hex in self?.photo(for: hex) }
        overlay.radarOpacity = radarOpacity
        var night = 0.0
        if prefs.nightDim, let center = settings?.center {
            night = Sun.nightFactor(latitude: center.latitude, longitude: center.longitude, at: now) * prefs.nightAmount
        }
        overlay.planeOpacity = planeOpacity * (1 - night)
        overlay.altitudeShadow = prefs.altitudeShadow
        overlay.arrivalLine = prefs.arrivalLine
        overlay.showAirfields = prefs.airfields
        overlay.cardOpacity = cardOpacity
        overlay.markerScale = markerScale
        overlay.mapOpacity = mapEnabled ? mapOpacity : 0
        overlay.mapCenter = settings?.center
        overlay.onMapReady = { [weak self] in self?.render(at: .now) }
        overlay.markerColor = markerColor
        overlay.cardOptions = prefs.card
        overlay.cardCenter = settings?.center
        overlay.render(
            visibleTracks,
            radius: settings?.radius ?? 25,
            featuredID: featured?.id,
            showTrails: showTrails,
            showRings: showRings,
            allScreens: allScreens,
            routes: routes,
            now: now
        )
        updateMenuTitle()
    }

    private func updateRoutes(at now: Date) {
        guard enabled, !screenSleeping else { return }
        let selected = overlay.heldID.flatMap { visibleTracks[$0]?.observation.callsign }
        let nearest = visibleTracks.values.sorted { $0.observation.position.distance < $1.observation.position.distance }
            .map(\.observation.callsign)
        routes.lookup([selected, featured?.callsign] + nearest, at: now) { [weak self] in
            self?.render(at: .now)
        }
    }
}
