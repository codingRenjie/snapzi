import Foundation

/// 读音是否还需要少开口，以及一段练习做到哪一题。放在 UserDefaults，避免改 SwiftData 模型时清掉照片。
enum PracticeMemory {
    struct Bookmark: Codable {
        var segment: Int
        var photoPaths: [String]
        var segment1Steps: [Segment1Step]
        var segment1Index: Int
        var segment1Pending: Segment1Step?
        var segment2Questions: [Segment2Kind]
        var segment2Index: Int
    }

    private struct Store: Codable {
        var needsPractice: [String: Bool] = [:]
        var bookmarks: [String: Bookmark] = [:]
    }

    private static let key = "snapzi.practiceMemory.v1"

    static func needsPractice(_ character: String) -> Bool {
        load().needsPractice[character] == true
    }

    static func setNeedsPractice(_ character: String, _ value: Bool) {
        update { store in
            if value {
                store.needsPractice[character] = true
            } else {
                store.needsPractice[character] = nil
            }
        }
    }

    static func bookmark(for character: String) -> Bookmark? {
        load().bookmarks[character]
    }

    static func segment1Restore(for character: String) -> (steps: [Segment1Step], index: Int, pending: Segment1Step?)? {
        guard let mark = bookmark(for: character), mark.segment == 1, !mark.segment1Steps.isEmpty else { return nil }
        let index = mark.segment1Steps.indices.contains(mark.segment1Index) ? mark.segment1Index : 0
        return (mark.segment1Steps, index, mark.segment1Pending)
    }

    static func segment2Restore(for character: String) -> (questions: [Segment2Kind], index: Int)? {
        guard let mark = bookmark(for: character), mark.segment == 2, !mark.segment2Questions.isEmpty else { return nil }
        let index = mark.segment2Questions.indices.contains(mark.segment2Index) ? mark.segment2Index : 0
        return (mark.segment2Questions, index)
    }

    static func saveSegment1(
        character: String,
        photoPaths: [String],
        steps: [Segment1Step],
        index: Int,
        pending: Segment1Step?
    ) {
        update { store in
            var mark = store.bookmarks[character] ?? Bookmark.empty
            mark.segment = 1
            mark.photoPaths = photoPaths
            mark.segment1Steps = steps
            mark.segment1Index = index
            mark.segment1Pending = pending
            store.bookmarks[character] = mark
        }
    }

    static func saveSegment2(
        character: String,
        photoPaths: [String],
        questions: [Segment2Kind],
        index: Int
    ) {
        update { store in
            var mark = store.bookmarks[character] ?? Bookmark.empty
            mark.segment = 2
            mark.photoPaths = photoPaths
            mark.segment2Questions = questions
            mark.segment2Index = index
            store.bookmarks[character] = mark
        }
    }

    static func clearBookmark(_ character: String) {
        update { store in
            store.bookmarks[character] = nil
        }
    }

    private static func load() -> Store {
        guard let data = UserDefaults.standard.data(forKey: key),
              let store = try? JSONDecoder().decode(Store.self, from: data) else {
            return Store()
        }
        return store
    }

    private static func update(_ change: (inout Store) -> Void) {
        var store = load()
        change(&store)
        if let data = try? JSONEncoder().encode(store) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

private extension PracticeMemory.Bookmark {
    static var empty: PracticeMemory.Bookmark {
        PracticeMemory.Bookmark(
            segment: 1,
            photoPaths: [],
            segment1Steps: [],
            segment1Index: 0,
            segment1Pending: nil,
            segment2Questions: [],
            segment2Index: 0
        )
    }
}
