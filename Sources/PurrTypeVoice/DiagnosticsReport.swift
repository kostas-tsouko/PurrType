import Foundation
import AppKit
import Darwin
import ApplicationServices
import AVFoundation

// Assembles the opt-in diagnostics report. Metrics and system info only —
// never dictated text, never audio. The report leaves the Mac only when
// the user explicitly exports or copies it.
enum DiagnosticsReport {
    // Public issue tracker for user bug reports (activates for external
    // users when the repository becomes public).
    static let issuesURLString = "https://github.com/kostas-tsouko/PurrType/issues/new"

    static func supportDirectory() -> URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PurrType", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func machineModel() -> String {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var model = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.model", &model, &size, nil, 0)
        return String(cString: model)
    }

    static func systemInfo() -> [String] {
        let info = ProcessInfo.processInfo
        return [
            "app version: \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?")",
            "macOS: \(info.operatingSystemVersionString)",
            "machine: \(machineModel())",
            "RAM: \(info.physicalMemory / 1024 / 1024 / 1024) GB",
            "cores: \(info.activeProcessorCount)"
        ]
    }

    static func permissionInfo() -> [String] {
        [
            "accessibility: \(AXIsProcessTrusted() ? "granted" : "denied")",
            "post events: \(CGPreflightPostEventAccess() ? "granted" : "denied")",
            "microphone: \(AVCaptureDevice.authorizationStatus(for: .audio) == .authorized ? "granted" : "denied")"
        ]
    }

    static func build(extra: [String]) -> String {
        var lines = [
            "PurrType diagnostics report",
            "date: \(ISO8601DateFormatter().string(from: Date()))",
            ""
        ]
        lines += systemInfo()
        lines.append("")
        lines += permissionInfo()
        lines.append("")
        lines += extra
        lines.append("")
        lines.append("recent events (metrics only, no dictated text):")
        lines += Diagnostics.recentEvents()
        return lines.joined(separator: "\n")
    }

    @discardableResult
    static func export(extra: [String]) -> URL? {
        let report = build(extra: extra)
        let stamp = ISO8601DateFormatter().string(from: Date())
            .replacingOccurrences(of: ":", with: "-")
        let url = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PurrType-diagnostics-\(stamp).txt")
        guard (try? report.write(to: url, atomically: true, encoding: .utf8)) != nil else { return nil }
        return url
    }
}
