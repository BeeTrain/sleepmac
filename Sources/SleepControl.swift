import Foundation

enum SleepState: String {
    case allowed
    case blocked

    var setting: Int { self == .blocked ? 1 : 0 }
    var opposite: SleepState { self == .blocked ? .allowed : .blocked }
    var title: String { self == .blocked ? "Запрет сна включён" : "Запрет сна выключен" }

    static func parse(_ output: String) throws -> SleepState {
        guard output.contains("System-wide power settings:") else {
            throw SleepError.message("macOS вернула неизвестный формат настройки сна.")
        }
        let values = output.split(separator: "\n").compactMap { line -> String? in
            let fields = line.split(whereSeparator: { $0.isWhitespace })
            guard fields.first == "SleepDisabled" else { return nil }
            return fields.count == 2 ? String(fields[1]) : "invalid"
        }
        if values.isEmpty { return .allowed }
        guard values.count == 1 else {
            throw SleepError.message("macOS вернула неоднозначное состояние сна.")
        }
        switch values[0] {
        case "0": return .allowed
        case "1": return .blocked
        default: throw SleepError.message("Не удалось определить состояние запрета сна.")
        }
    }
}

enum SleepError: LocalizedError {
    case message(String)
    case command(Int32, String)

    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        case .command(let code, let text):
            return text.isEmpty ? "Системная команда завершилась с кодом \(code)." : text
        }
    }

    var isCancellation: Bool {
        if case .command(_, let text) = self { return text.contains("(-128)") }
        return false
    }
}

protocol CommandRunning {
    func run(_ executable: String, _ arguments: [String]) throws -> String
}

struct SystemCommandRunner: CommandRunning {
    func run(_ executable: String, _ arguments: [String]) throws -> String {
        let process = Process()
        let output = Pipe()
        let errors = Pipe()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = output
        process.standardError = errors
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        let errorData = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let text = String(data: errorData, encoding: .utf8) ?? ""
            throw SleepError.command(process.terminationStatus, text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return String(data: data, encoding: .utf8) ?? ""
    }
}

final class SleepControl {
    private let runner: CommandRunning

    init(runner: CommandRunning = SystemCommandRunner()) {
        self.runner = runner
    }

    func read() throws -> SleepState {
        try SleepState.parse(runner.run("/usr/bin/pmset", ["-g"]))
    }

    func toggle() throws -> SleepState {
        let target = try read().opposite
        let script = "do shell script \"/usr/bin/pmset -a disablesleep \(target.setting)\" with administrator privileges"
        _ = try runner.run("/usr/bin/osascript", ["-e", script])
        let actual = try read()
        guard actual == target else {
            throw SleepError.message("macOS не применила настройку. Состояние сна не изменилось.")
        }
        return actual
    }
}
