import AppKit

let arguments = CommandLine.arguments

func printState(_ state: SleepState) {
    print("{\"sleepDisabled\":\(state.setting),\"state\":\"\(state.rawValue)\"}")
}

if arguments.count > 1 {
    do {
        switch arguments[1] {
        case "--status": printState(try SleepControl().read())
        case "--toggle": printState(try SleepControl().toggle())
        case "--validate-bundle":
            guard let principalClass = Bundle.main.principalClass,
                  ObjectIdentifier(principalClass) == ObjectIdentifier(NSApplication.self) else {
                throw SleepError.message("В пакете приложения не задан главный класс Cocoa NSApplication.")
            }
            print("{\"principalClass\":\"NSApplication\",\"valid\":true}")
        case "--render-icons":
            guard arguments.count == 3 else { throw SleepError.message("Требуется путь для значков.") }
            _ = NSApplication.shared
            try MoonIcon.export(to: URL(fileURLWithPath: arguments[2], isDirectory: true))
        default: throw SleepError.message("Неизвестный аргумент.")
        }
        exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
        exit(1)
    }
}

let app = NSApplication.shared
let identifier = Bundle.main.bundleIdentifier ?? "local.max.sleep-switch"
if NSRunningApplication.runningApplications(withBundleIdentifier: identifier).contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) {
    exit(0)
}
let delegate = AppDelegate()
app.delegate = delegate
app.run()
