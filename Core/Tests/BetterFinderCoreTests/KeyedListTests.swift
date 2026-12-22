import Testing
@testable import BetterFinderCore

@Suite struct KeyedListTests {
    @Test func setReplacesAndRemoveKeepsTheRest() {
        var list = KeyedList<String, Int>()
        for (i, key) in ["a", "b", "c", "d"].enumerated() { list.set(i, for: key) }
        list.set(20, for: "c")
        #expect(list["c"] == 20 && list.count == 4)
        list.remove("a")        // first: the last element moves into its slot
        list.remove("zzz")      // unknown keys are ignored
        #expect(list.count == 3)
        #expect(list["a"] == nil && list["b"] == 1 && list["c"] == 20 && list["d"] == 3)
        #expect(Set(list.values) == [1, 20, 3])
        list.remove("d")        // the element that was moved
        list.remove("c")
        list.remove("b")
        #expect(list.count == 0 && list.values.isEmpty)
        list.set(7, for: "b")
        #expect(list["b"] == 7 && list.values == [7])
    }

    @Test func matchesADictionaryUnderRandomEdits() {
        var list = KeyedList<Int, Int>()
        var reference: [Int: Int] = [:]
        var rng = SystemRandomNumberGenerator()
        for step in 0..<5_000 {
            let key = Int.random(in: 0..<200, using: &rng)
            if Bool.random(using: &rng) {
                list.set(step, for: key); reference[key] = step
            } else {
                list.remove(key); reference[key] = nil
            }
        }
        #expect(list.count == reference.count)
        for (key, value) in reference { #expect(list[key] == value) }
        #expect(list.values.sorted() == reference.values.sorted())
    }

    @Test func publishedValuesShareStorage() {
        var list = KeyedList<Int, Int>()
        for i in 0..<1_000 { list.set(i, for: i) }
        let published = list.values
        published.withUnsafeBufferPointer { a in
            list.values.withUnsafeBufferPointer { b in #expect(a.baseAddress == b.baseAddress) }
        }
        list.set(-1, for: 0)    // copy-on-write: the published array is unaffected
        #expect(published[0] == 0 && list[0] == -1)
    }
}
