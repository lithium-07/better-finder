/// An array whose elements can be replaced or removed by key in O(1), for live result sets.
///
/// `values` is a plain array, so publishing it shares its storage with the receiver instead of
/// copying (a dictionary's `values` would have to be copied into a new array on every publish).
/// Removal swaps the last element into the gap, so order is not preserved.
public struct KeyedList<Key: Hashable, Value> {
    public private(set) var values: [Value] = []
    private var keys: [Key] = []
    private var slots: [Key: Int] = [:]

    public init() {}

    public var count: Int { values.count }

    public mutating func reserveCapacity(_ n: Int) {
        values.reserveCapacity(n)
        keys.reserveCapacity(n)
        slots.reserveCapacity(n)
    }

    public subscript(key: Key) -> Value? {
        slots[key].map { values[$0] }
    }

    /// Inserts `value`, or replaces the value already stored for `key`.
    public mutating func set(_ value: Value, for key: Key) {
        if let slot = slots[key] {
            values[slot] = value
        } else {
            slots[key] = values.count
            values.append(value)
            keys.append(key)
        }
    }

    public mutating func remove(_ key: Key) {
        guard let slot = slots.removeValue(forKey: key) else { return }
        let last = values.count - 1
        if slot != last {
            values[slot] = values[last]
            keys[slot] = keys[last]
            slots[keys[slot]] = slot
        }
        values.removeLast()
        keys.removeLast()
    }
}

extension KeyedList: Sendable where Key: Sendable, Value: Sendable {}
