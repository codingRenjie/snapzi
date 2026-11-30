import Foundation
import SwiftUI

enum Segment2Kind: Hashable {
    case listenPickPhoto(word: String, correctPath: String)
    case tapGlyph(path: String, word: String)
    case rememberGlyph(path: String, word: String)
    case threePhotosPickChar(paths: [String], words: [String])
    case readCharacter
}

enum Segment1Step: Hashable {
    case read(word: String, path: String, isReturn: Bool)
    case tap(path: String, word: String)
}

struct Segment1Session {
    private var upcoming: [Segment1Step]
    private var missed: [Segment1Step] = []
    private var streak = 0
    private let canDefer: Bool
    private var currentItem: Segment1Step?

    let character: String

    init(character: String, items: [(word: String, path: String)]) {
        self.character = character
        canDefer = items.count > 1
        let reads = items.map { Segment1Step.read(word: $0.word, path: $0.path, isReturn: false) }
        if items.count <= 2, let last = items.last {
            upcoming = reads + [.tap(path: last.path, word: last.word)]
        } else if items.count >= 3 {
            upcoming = Array(reads.prefix(2))
            upcoming.append(.tap(path: items[1].path, word: items[1].word))
            upcoming.append(contentsOf: reads.dropFirst(2))
            let last = items[items.count - 1]
            upcoming.append(.tap(path: last.path, word: last.word))
        } else {
            upcoming = reads
        }
        pull(preferMissed: false)
    }

    var current: Segment1Step? { currentItem }

    var isReturn: Bool {
        if case let .read(_, _, isReturn) = currentItem { return isReturn }
        return false
    }

    /// 答对往后走。答错的跟读先搁下，连续答对两题后再回来一次。点选认字答错不重做。
    mutating func resolve(passed: Bool) {
        guard let item = currentItem else { return }
        switch item {
        case let .read(word, path, isReturn):
            if passed {
                streak = isReturn ? 0 : streak + 1
            } else {
                if !isReturn, canDefer {
                    missed.append(.read(word: word, path: path, isReturn: true))
                }
                streak = 0
            }
        case .tap:
            streak = passed ? streak + 1 : 0
        }
        pull(preferMissed: streak >= 2)
    }

    private mutating func pull(preferMissed: Bool) {
        if preferMissed, !missed.isEmpty {
            currentItem = missed.removeFirst()
            streak = 0
            return
        }
        if !upcoming.isEmpty {
            currentItem = upcoming.removeFirst()
            return
        }
        if !missed.isEmpty {
            currentItem = missed.removeFirst()
            streak = 0
            return
        }
        currentItem = nil
    }
}

struct Segment2Session {
    enum Answer { case correct, wrong, released }
    enum Move { case retry, next, done }

    let character: String
    private(set) var questions: [Segment2Kind]
    private(set) var index: Int = 0
    private var streak = 0
    private var readDeferred = false
    private(set) var readIsReturn = false

    var current: Segment2Kind? {
        guard questions.indices.contains(index) else { return nil }
        return questions[index]
    }

    /// 点选题答错留在原题。读字答错先换题，连续答对两题后再回来一次。
    mutating func take(_ feedback: Answer) -> Move {
        guard let question = current else { return .done }
        switch question {
        case .readCharacter:
            if feedback == .correct {
                streak = readIsReturn ? 0 : streak + 1
                readDeferred = false
                readIsReturn = false
                return stepForward()
            }
            streak = 0
            if readIsReturn || questions.count < 2 {
                readDeferred = false
                readIsReturn = false
                return stepForward()
            }
            readDeferred = true
            readIsReturn = false
            return stepForward()
        case .tapGlyph, .rememberGlyph:
            streak = feedback == .correct ? streak + 1 : 0
            return stepForward()
        default:
            if feedback == .correct {
                streak += 1
                return stepForward()
            }
            streak = 0
            return .retry
        }
    }

    private mutating func stepForward() -> Move {
        if streak >= 2, readDeferred {
            questions.insert(.readCharacter, at: index + 1)
            readDeferred = false
            readIsReturn = true
            streak = 0
        }
        if index + 1 < questions.count {
            index += 1
            return .next
        }
        if readDeferred {
            questions.append(.readCharacter)
            readDeferred = false
            readIsReturn = true
            streak = 0
            index += 1
            return .next
        }
        return .done
    }

    static func build(character: String, photos: [CapturedWordPhoto]) -> Segment2Session {
        let listenPhotos = Array(photos.shuffled().prefix(min(3, photos.count)))
        var listenQueue = listenPhotos.map {
            Segment2Kind.listenPickPhoto(word: $0.wordPhrase, correctPath: $0.relativePath)
        }
        let tapCount = photos.count >= 3 ? 2 : min(1, photos.count)
        var tapQueue = photos.shuffled().prefix(tapCount).map {
            Segment2Kind.tapGlyph(path: $0.relativePath, word: $0.wordPhrase)
        }
        var questions: [Segment2Kind] = []
        if !listenQueue.isEmpty {
            questions.append(listenQueue.removeFirst())
        }
        while !listenQueue.isEmpty || !tapQueue.isEmpty {
            if !tapQueue.isEmpty { questions.append(tapQueue.removeFirst()) }
            if !listenQueue.isEmpty { questions.append(listenQueue.removeFirst()) }
        }
        if let photo = photos.randomElement() {
            let insertAt = min(max(questions.count / 2, 1), questions.count)
            questions.insert(
                .rememberGlyph(path: photo.relativePath, word: photo.wordPhrase),
                at: insertAt
            )
        }
        if photos.count >= 3 {
            let slice = Array(photos.prefix(3))
            questions.append(.threePhotosPickChar(
                paths: slice.map(\.relativePath),
                words: slice.map(\.wordPhrase)
            ))
        }
        if photos.count >= 4 {
            let slice = Array(photos.suffix(3))
            questions.append(.threePhotosPickChar(
                paths: slice.map(\.relativePath),
                words: slice.map(\.wordPhrase)
            ))
        }
        questions.append(.readCharacter)
        return Segment2Session(character: character, questions: questions)
    }
}

enum PracticeRouter {
    static func segment1Session(character: String, photos: [CapturedWordPhoto]) -> Segment1Session {
        Segment1Session(
            character: character,
            items: photos.map { ($0.wordPhrase, $0.relativePath) }
        )
    }

    static func nextSegmentEntry(record: LearnedCharacter) -> SegmentEntry? {
        if !record.segment1Complete { return .segment1 }
        if !record.segment2Complete { return .segment2 }
        if !record.segment3Complete { return .segment3Intro }
        return nil
    }
}

enum SegmentEntry: Hashable {
    case segment1
    case segment2
    case segment3Intro
    case segment3Fixed
}

/// 三段都已完成后从头再练。只记当前走到哪一段，不改页面 03 上的橙色标记。
@MainActor
enum PracticeReplay {
    private static var character: String?
    private static var stage = 0
    /// 一次练习里第一段、第二段共用的照片，最多 5 张。
    static let practicePhotoLimit = 5
    private static var roundCharacter: String?
    private static var roundPaths: [String] = []

    /// 每次从 Hub 开始练习递增，迫使 NavigationStack 重建练习页，避免重练时 `.task` / 语音状态残留。
    private(set) static var viewInstanceID = 0
    /// 段切换时递增；`SpeechService` 只播放与当前 epoch 一致的请求，丢弃上一段迟到的 TTS。
    private(set) static var speechEpoch = 0
    /// 进入练习前 Hub 在 `NavigationPath` 里的深度；段间跳转先收拢到此，避免旧一段页面留在栈里继续播 TTS。
    private static var hubPathDepth = 0

    static func bumpSpeechEpoch() {
        speechEpoch += 1
    }

    static func selectRound(character: String, photos: [CapturedWordPhoto]) {
        roundCharacter = character
        let chosen = photos.count > practicePhotoLimit
            ? Array(photos.shuffled().prefix(practicePhotoLimit))
            : photos
        roundPaths = chosen.map(\.relativePath)
    }

    static func roundPhotos(for character: String, in photos: [CapturedWordPhoto]) -> [CapturedWordPhoto] {
        guard roundCharacter == character, !roundPaths.isEmpty else {
            return capped(photos)
        }
        let byPath = Dictionary(photos.map { ($0.relativePath, $0) }, uniquingKeysWith: { first, _ in first })
        let selected = roundPaths.compactMap { byPath[$0] }
        return selected.isEmpty ? capped(photos) : selected
    }

    private static func capped(_ photos: [CapturedWordPhoto]) -> [CapturedWordPhoto] {
        guard photos.count > practicePhotoLimit else { return photos }
        return Array(photos.shuffled().prefix(practicePhotoLimit))
    }

    static func beginPracticeSession(path: inout NavigationPath) {
        if hubPathDepth > 0 {
            popToPracticeHub(path: &path)
        }
        hubPathDepth = path.count
        viewInstanceID += 1
        bumpSpeechEpoch()
        SpeechService.shared.stop()
    }

    static func popToPracticeHub(path: inout NavigationPath) {
        guard hubPathDepth > 0 else { return }
        while path.count > hubPathDepth {
            path.removeLast()
        }
    }

    static func begin(character: String) {
        self.character = character
        stage = 1
    }

    static func cancel() {
        character = nil
        stage = 0
    }

    /// 重练中：一段结束后进入二段，二段结束后进入三段。否则按 `pops` 退回。
    static func finish(path: inout NavigationPath, character: String, finished: Int, pops: Int = 1) {
        bumpSpeechEpoch()
        SpeechService.shared.stop()
        if let next = nextRoute(after: finished, character: character) {
            popToPracticeHub(path: &path)
            path.append(next)
            return
        }
        if finished >= 3 { cancel() }
        popToPracticeHub(path: &path)
        for _ in 0..<pops where path.count > hubPathDepth {
            path.removeLast()
        }
    }

    /// 鼓励页点确认：收拢到 Hub 深度，再进入下一段或回到 Hub。
    static func finishAfterCelebration(path: inout NavigationPath, character: String, finished: Int) {
        bumpSpeechEpoch()
        SpeechService.shared.stop()
        popToPracticeHub(path: &path)

        if let next = nextRoute(after: finished, character: character) {
            path.append(next)
            return
        }
        if finished >= 3 { cancel() }
    }

    private static func nextRoute(after finished: Int, character: String) -> SnapZiRoute? {
        guard self.character == character, stage == finished else { return nil }
        switch finished {
        case 1:
            stage = 2
            return .segment2(character)
        case 2:
            stage = 3
            return .segment3Intro(character)
        default:
            cancel()
            return nil
        }
    }
}
