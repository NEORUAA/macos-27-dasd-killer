import Foundation

struct WatchdogStateFile: Sendable {
    var exists: Bool
    var values: [String: String]

    func int(_ key: String) -> Int? {
        guard let value = values[key], !value.isEmpty else {
            return nil
        }
        return Int(value)
    }

    func date(_ key: String) -> Date? {
        guard let epoch = int(key), epoch > 0 else {
            return nil
        }
        return Date(timeIntervalSince1970: TimeInterval(epoch))
    }
}

enum StateFileReader {
    static func read(url: URL) -> WatchdogStateFile {
        guard let contents = try? String(contentsOf: url, encoding: .utf8) else {
            return WatchdogStateFile(exists: false, values: [:])
        }

        var values: [String: String] = [:]
        for line in contents.split(whereSeparator: \.isNewline) {
            guard let separator = line.firstIndex(of: "=") else {
                continue
            }
            let key = String(line[..<separator])
            let value = String(line[line.index(after: separator)...])
            values[key] = value
        }

        return WatchdogStateFile(exists: true, values: values)
    }
}
