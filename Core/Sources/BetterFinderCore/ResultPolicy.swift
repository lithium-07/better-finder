import Foundation

public enum ResultPolicy {
    /// Always rank the full collection, even when changing the sort column on a limited view.
    public static func page<T>(_ rows: [T], limit: Int, by less: (T, T) -> Bool) -> [T] {
        Array(rows.sorted(by: less).prefix(limit))
    }

    /// A mixed selection must be rejected in full, without acting on just part of it.
    public static func permitsActions(_ selection: [URL], visible: Set<URL>, groups: Set<URL>) -> Bool {
        !selection.isEmpty && selection.allSatisfy { visible.contains($0) && !groups.contains($0) }
    }
}
