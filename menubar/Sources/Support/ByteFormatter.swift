import Foundation

enum ByteFormatter {
    static func memoryText(megabytes: Int) -> String {
        if megabytes >= 1024 {
            return String(format: "%.2f GB", Double(megabytes) / 1024.0)
        }
        return "\(megabytes) MB"
    }

    static func compactMemoryText(megabytes: Int) -> String {
        if megabytes >= 1024 {
            return String(format: "%.1fG", Double(megabytes) / 1024.0)
        }
        return "\(megabytes)M"
    }
}
