import Foundation

/// Tells the first launch after an install. The Keychain outlives the app and its files do not: without this,
/// reinstalling KApp signs the last person in again.
///
/// The mark is an empty file, and not a value of `UserDefaults`: iOS may start the app before the phone's first
/// unlock, when `UserDefaults` reads as empty and can stay so for that process. Whether a file is there can be asked
/// locked, and the file goes with an uninstall.
///
/// **An update from a build without the mark looks the same**, so it signs out once. From then on an update closes
/// nothing.
struct InstallMark {
    let file: URL

    static let standard = InstallMark(
        file: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("installed")
    )

    /// Runs `wipe` if this is the first launch of the install. The mark is written only when it says it went well:
    /// otherwise the next launch tries again.
    func check(_ wipe: () -> Bool) {
        guard !FileManager.default.fileExists(atPath: file.path), wipe() else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data().write(to: file, options: .noFileProtection)
        var target = file
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? target.setResourceValues(values)
    }
}
