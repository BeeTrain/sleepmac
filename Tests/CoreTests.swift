import Foundation

final class FakeRunner: CommandRunning {
    var setting = 0
    var ignoreChanges = false
    var cancel = false
    var failRead = false

    func run(_ executable: String, _ arguments: [String]) throws -> String {
        if executable == "/usr/bin/pmset" {
            if failRead { throw SleepError.command(1, "Read failed") }
            return "System-wide power settings:\n SleepDisabled\t\t\(setting)\n"
        }
        if executable == "/usr/bin/osascript" {
            if cancel { throw SleepError.command(1, "execution error: User canceled. (-128)") }
            if !ignoreChanges { setting = arguments.last!.contains("disablesleep 1") ? 1 : 0 }
            return ""
        }
        throw SleepError.message("Unexpected command")
    }
}

@main struct CoreTests {
    static func main() throws {
        var checks = 0
        func check(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
            guard try condition() else { throw SleepError.message(message) }
            checks += 1
        }
        func rejects(_ body: () throws -> Void) throws {
            do { try body() } catch { checks += 1; return }
            throw SleepError.message("Expected an error")
        }
        try check(SleepState.parse("System-wide power settings:\n") == .allowed, "Unset setting")
        try check(SleepState.parse("System-wide power settings:\n SleepDisabled 1\n") == .blocked, "Blocked setting")
        try check(SleepState.parse("System-wide power settings:\n SleepDisabled 0\n") == .allowed, "Allowed setting")
        try rejects { _ = try SleepState.parse("") }
        try rejects { _ = try SleepState.parse("System-wide power settings:\n SleepDisabled 2\n") }
        try rejects { _ = try SleepState.parse("System-wide power settings:\n SleepDisabled 0\n SleepDisabled 1\n") }
        let runner = FakeRunner()
        let control = SleepControl(runner: runner)
        try check(control.toggle() == .blocked, "Enable sleep prohibition")
        try check(control.toggle() == .allowed, "Disable sleep prohibition")
        runner.setting = 1
        try check(control.read() == .blocked, "Observe an external change")
        runner.ignoreChanges = true
        try rejects { _ = try control.toggle() }
        try check(control.read() == .blocked, "No false success on ignored change")
        runner.ignoreChanges = false
        runner.cancel = true
        do {
            _ = try control.toggle()
            throw SleepError.message("Cancellation was not handled")
        } catch let error as SleepError {
            try check(error.isCancellation, "Detect authorization cancellation")
        }
        try check(control.read() == .blocked, "Cancellation preserves the state")
        runner.failRead = true
        try rejects { _ = try control.read() }
        print("PASS: \(checks) checks")
    }
}
