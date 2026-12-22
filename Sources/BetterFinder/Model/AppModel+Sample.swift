import AppKit
import BetterFinderCore

extension AppModel {
    nonisolated static let sampleName = "BetterFinder Sample.pdf"

    /// Saves a small PDF into ~/Downloads marked as downloaded from the web (without opening it),
    /// then shows Recents › Downloaded, where it should appear at once. Doubles as a smoke test.
    func addSampleDownload() {
        guard accessState(for: downloadsURL) == .granted else {
            alertMessage = "BetterFinder needs access to Downloads to add the sample. "
                + "Allow it in Settings › Folder Access, then try again."
            return
        }
        let target: URL
        do {
            target = try Self.writeSample(in: downloadsURL)
        } catch {
            alertMessage = "Couldn’t add the sample: \(error.localizedDescription)"
            return
        }
        pendingSelection = target.standardizedFileURL
        if selection == .recents(.downloaded) { reload(preservingRows: true) } else { selection = .recents(.downloaded) }
    }

    /// Writes the sample PDF into `folder` with browser-style download metadata. Returns its URL.
    nonisolated static func writeSample(in folder: URL) throws -> URL {
        let target = FileNaming.unique(sampleName, in: folder)
        try samplePDF().write(to: target)
        // The same metadata a browser leaves: where it came from, and the quarantine flag.
        setExtendedAttribute(target, "com.apple.metadata:kMDItemWhereFroms",
                             try PropertyListSerialization.data(fromPropertyList: ["https://example.com/betterfinder-sample.pdf"],
                                                                format: .binary, options: 0))
        let quarantine = "0083;\(String(Int(Date().timeIntervalSince1970), radix: 16));BetterFinder;"
        setExtendedAttribute(target, "com.apple.quarantine", Data(quarantine.utf8))
        return target
    }

    nonisolated private static func setExtendedAttribute(_ url: URL, _ name: String, _ data: Data) {
        _ = data.withUnsafeBytes { buffer in
            setxattr(url.path, name, buffer.baseAddress, buffer.count, 0, 0)
        }
    }

    /// A one-page PDF that says what it is.
    nonisolated static func samplePDF() -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { return Data() }
        context.beginPDFPage(nil)
        let text = NSAttributedString(
            string: "BetterFinder sample download\n\nThis file was saved by Help › Add a Sample Download. "
                + "It was never opened, yet it appears in Recents › Downloaded and All Activity.\n\n"
                + "Move it to the Trash with ⌘⌫ and undo with ⌘Z.",
            attributes: [.font: NSFont.systemFont(ofSize: 18)])
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        text.draw(in: CGRect(x: 72, y: 72, width: 468, height: 648))
        NSGraphicsContext.restoreGraphicsState()
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }
}
