import Foundation

public enum FileNaming {
    /// "name.ext", then "name 2.ext", "name 3.ext"… until free.
    public static func unique(_ name: String, in folder: URL, suffix: String = "") -> URL {
        let base = (name as NSString).deletingPathExtension + suffix
        let ext = (name as NSString).pathExtension
        func make(_ b: String) -> URL { folder.appendingPathComponent(ext.isEmpty ? b : b + "." + ext) }
        var candidate = make(base)
        var n = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = make("\(base) \(n)")
            n += 1
        }
        return candidate
    }
}
