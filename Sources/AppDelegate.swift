import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let control: SleepControl
    private let worker = DispatchQueue(label: "local.sleep-switch.system")
    private var statusItem: NSStatusItem!
    private var timer: Timer?
    private var state: SleepState?
    private var lastError: String?
    private var refreshing = false
    private var switching = false
    private let menu = NSMenu()
    private var stateMenuItem: NSMenuItem!
    private var toggleMenuItem: NSMenuItem!
    private var refreshMenuItem: NSMenuItem!
    private var quitMenuItem: NSMenuItem!
    private var renderedState: SleepState?

    init(control: SleepControl = SleepControl()) {
        self.control = control
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        configureMenu()
        updateIcon()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        if let timer { RunLoop.main.add(timer, forMode: .common) }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(woke(_:)), name: NSWorkspace.didWakeNotification, object: nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    private func updateIcon() {
        guard let button = statusItem.button else { return }
        if let state {
            if renderedState != state || button.image == nil {
                button.image = MoonIcon.image(blocked: state == .blocked)
            }
            button.toolTip = "\(state.title). Нажмите, чтобы открыть меню."
            button.setAccessibilityLabel("Сон Mac. \(state.title).")
        } else {
            if renderedState != nil || button.image == nil {
                button.image = NSImage(systemSymbolName: "questionmark.circle", accessibilityDescription: "Состояние сна неизвестно")
            }
            button.toolTip = lastError ?? "Проверка состояния сна…"
            button.setAccessibilityLabel("Сон Mac. Состояние неизвестно.")
        }
        renderedState = state
        button.isEnabled = true
        if switching { button.toolTip = "Изменение настройки сна. Ожидается авторизация macOS…" }
        stateMenuItem.title = switching ? "Ожидается авторизация macOS…" : (state?.title ?? "Состояние сна неизвестно")
        toggleMenuItem.title = state == nil ? "Переключить запрет сна" : (state == .blocked ? "Разрешить сон" : "Запретить сон")
        toggleMenuItem.isEnabled = !switching && state != nil
        refreshMenuItem.isEnabled = !switching
        quitMenuItem.isEnabled = !switching
    }

    @objc private func woke(_ notification: Notification) {
        refresh()
    }

    @objc private func refresh() {
        guard !refreshing, !switching else { return }
        refreshing = true
        worker.async { [self] in
            let result = Result { try control.read() }
            DispatchQueue.main.async { [self] in
                refreshing = false
                switch result {
                case .success(let value): state = value; lastError = nil
                case .failure(let error): state = nil; lastError = error.localizedDescription
                }
                updateIcon()
            }
        }
    }

    @objc private func toggle() {
        guard !switching else { return }
        switching = true
        updateIcon()
        NSApp.activate(ignoringOtherApps: true)
        worker.async { [self] in
            let result = Result { try control.toggle() }
            let observed = try? control.read()
            DispatchQueue.main.async { [self] in
                switching = false
                state = observed
                switch result {
                case .success(let value): state = value; lastError = nil
                case .failure(let error):
                    lastError = error.localizedDescription
                    if (error as? SleepError)?.isCancellation != true {
                        showError(error.localizedDescription)
                    }
                }
                updateIcon()
            }
        }
    }

    private func item(_ title: String, action: Selector? = nil, enabled: Bool = true) -> NSMenuItem {
        let result = NSMenuItem(title: title, action: action, keyEquivalent: "")
        result.target = self
        result.isEnabled = enabled
        return result
    }

    private func configureMenu() {
        menu.autoenablesItems = false
        stateMenuItem = item("Проверка состояния…", enabled: false)
        toggleMenuItem = item("Переключить запрет сна", action: #selector(toggle))
        refreshMenuItem = item("Обновить состояние", action: #selector(refresh))
        quitMenuItem = item("Завершить «Сон Mac»", action: #selector(quit))
        menu.addItem(stateMenuItem)
        menu.addItem(toggleMenuItem)
        menu.addItem(.separator())
        menu.addItem(refreshMenuItem)
        menu.addItem(item("О приложении", action: #selector(about)))
        menu.addItem(.separator())
        menu.addItem(quitMenuItem)
        statusItem.menu = menu
    }

    private func showError(_ text: String) {
        let alert = NSAlert()
        alert.messageText = "Не удалось изменить настройку сна"
        alert.informativeText = text
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Понятно")
        alert.runModal()
    }

    @objc private func about() {
        let alert = NSAlert()
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.1"
        alert.messageText = "Сон Mac \(version)"
        alert.informativeText = "Полумесяц — сон разрешён.\nПеречёркнутый полумесяц — запрет сна включён.\n\nНажатие на значок открывает меню. Выберите «Запретить сон» или «Разрешить сон». Состояние обновляется каждые 2 секунды.\n\nЗапрет действует и при закрытой крышке, включая питание от батареи. Не убирайте работающий Mac в сумку. Выход из приложения сохраняет текущую настройку."
        alert.addButton(withTitle: "Понятно")
        alert.runModal()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
