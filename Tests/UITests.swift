import AppKit

final class UICommandRunner: CommandRunning {
    var setting = 1
    let authorization = DispatchSemaphore(value: 0)
    var holdNextWrite = true

    func run(_ executable: String, _ arguments: [String]) throws -> String {
        if executable == "/usr/bin/pmset" {
            return "System-wide power settings:\n SleepDisabled \(setting)\n"
        }
        if holdNextWrite {
            holdNextWrite = false
            authorization.wait()
        }
        setting = arguments.last!.contains("disablesleep 1") ? 1 : 0
        return ""
    }
}

@main enum UITests {
    static var checks = 0
    static let runner = UICommandRunner()
    static let delegate = AppDelegate(control: SleepControl(runner: runner))

    static func check(_ condition: Bool, _ message: String) {
        guard condition else {
            fputs("FAIL: \(message)\n", stderr)
            exit(1)
        }
        checks += 1
    }

    static func later(_ seconds: Double, _ action: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: action)
    }

    static func activate(_ item: NSMenuItem) {
        check(NSApp.sendAction(item.action!, to: item.target, from: item), "Menu action dispatch")
    }

    static func main() {
        let app = NSApplication.shared
        app.delegate = delegate
        later(1) {
            let property = Mirror(reflecting: delegate).children.first { $0.label == "statusItem" }
            guard let status = property?.value as? NSStatusItem,
                  let button = status.button,
                  let menu = status.menu else {
                check(false, "Native menu must be attached to the status item")
                return
            }
            let toggle = menu.item(at: 1)!
            let refresh = menu.item(at: 3)!
            check(button.isEnabled, "Status button enabled")
            check(toggle.title == "Разрешить сон", "Initial menu state")
            let initialImage = button.image
            activate(toggle)
            later(0.2) {
                check(button.isEnabled, "Menu remains accessible during authorization")
                check(!toggle.isEnabled, "Repeated toggles blocked during authorization")
                check(status.menu === menu, "Native menu retained during authorization")
                runner.authorization.signal()
                later(0.5) {
                    check(runner.setting == 0, "Disable through menu")
                    check(toggle.title == "Запретить сон" && toggle.isEnabled, "Menu updated after disabling")
                    check(button.image !== initialImage, "Icon updated after disabling")
                    activate(toggle)
                    later(0.5) {
                        check(runner.setting == 1, "Enable through menu")
                        check(toggle.title == "Разрешить сон", "Menu updated after enabling")
                        runner.setting = 0
                        activate(refresh)
                        later(0.5) {
                            check(toggle.title == "Запретить сон", "External change reflected in menu")
                            let image = button.image
                            later(3) {
                                check(status.menu === menu, "Polling preserves the native menu")
                                check(button.image === image, "Unchanged state preserves the icon")
                                check(button.isEnabled, "Polling preserves interaction")
                                print("PASS: \(checks) UI checks")
                                app.terminate(nil)
                            }
                        }
                    }
                }
            }
        }
        later(15) { check(false, "UI test timed out") }
        withExtendedLifetime(delegate) { app.run() }
    }
}
