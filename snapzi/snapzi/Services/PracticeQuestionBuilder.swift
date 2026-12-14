import Foundation
import SwiftUI

enum Segment2Kind: Hashable, Codable {
    case listenPickPhoto(word: String, correctPath: String)
    case tapGlyph(path: String, word: String)
    case rememberGlyph(path: String, word: String)
    case threePhotosPickChar(paths: [String], words: [String])
    case readCharacter
    /// 这一轮已经对不上读音，或下次只留一道开口题时，看字听读音，不再要求开口。
    case hearCharacter
}

enum Segment1Step: Hashable, Codable {
    case read(word: String, path: String, isReturn: Bool)
    case tap(path: String, word: String)
    /// 看照片、听正确读音，字亮出来，然后过。不再开口。
    case listen(word: String, path: String)
}

struct Segment1Session {
    private(set) var steps: [Segment1Step]
    private(set) var index: Int
    /// 发音还不稳时，唯一的开口题先留着，等一道非开口题答对后再放出来。
    private(set) var pendingSpeaking: Segment1Step?

    let character: String

    init(
        character: String,
        items: [(word: String, path: String)],
        speakingLimited: Bool,
        restored: (steps: [Segment1Step], index: Int, pending: Segment1Step?)? = nil
    ) {
        self.character = character
        if let restored, !restored.steps.isEmpty {
            steps = restored.steps
            index = restored.steps.indices.contains(restored.index) ? restored.index : 0
            pendingSpeaking = restored.pending
            return
        }
        steps = Self.plan(items: items)
        pendingSpeaking = nil
        index = 0
        if speakingLimited {
            pendingSpeaking = Self.holdOneRead(&steps)
        }
    }

    var current: Segment1Step? {
        steps.indices.contains(index) ? steps[index] : nil
    }

    var isReturn: Bool {
        if case let .read(_, _, isReturn) = current { return isReturn }
        return false
    }

    /// 开口题没对上：后面的开口题改成看和听，不再把这一题塞回来重读。
    /// 返回 true 表示这一题是开口题并且没有读对。
    @discardableResult
    mutating func resolve(passed: Bool) -> Bool {
        guard let item = current else { return false }
        var releasedPronunciation = false
        switch item {
        case .read:
            if !passed {
                releasedPronunciation = true
                softenUpcomingReads()
                pendingSpeaking = nil
            }
        case .tap, .listen:
            if passed, let pending = pendingSpeaking {
                steps.insert(pending, at: index + 1)
                pendingSpeaking = nil
            }
        }
        index += 1
        if !steps.indices.contains(index), let pending = pendingSpeaking {
            steps.append(pending)
            pendingSpeaking = nil
        }
        return releasedPronunciation
    }

    private static func plan(items: [(word: String, path: String)]) -> [Segment1Step] {
        let reads = items.map { Segment1Step.read(word: $0.word, path: $0.path, isReturn: false) }
        if items.count <= 2, let last = items.last {
            return reads + [.tap(path: last.path, word: last.word)]
        }
        if items.count >= 3 {
            var steps = Array(reads.prefix(2))
            steps.append(.tap(path: items[1].path, word: items[1].word))
            steps.append(contentsOf: reads.dropFirst(2))
            let last = items[items.count - 1]
            steps.append(.tap(path: last.path, word: last.word))
            return steps
        }
        return reads
    }

    /// 只留一道开口题，其余跟读改成看和听。开口题先不放进队列。
    private static func holdOneRead(_ steps: inout [Segment1Step]) -> Segment1Step? {
        var held: Segment1Step?
        var rest: [Segment1Step] = []
        for step in steps {
            guard case let .read(word, path, _) = step else {
                rest.append(step)
                continue
            }
            if held == nil {
                held = .read(word: word, path: path, isReturn: false)
            } else {
                rest.append(.listen(word: word, path: path))
            }
        }
        if rest.isEmpty, let held {
            steps = [held]
            return nil
        }
        steps = rest
        return held
    }

    private mutating func softenUpcomingReads() {
        for cursor in (index + 1)..<steps.count {
            guard case let .read(word, path, _) = steps[cursor] else { continue }
            steps[cursor] = .listen(word: word, path: path)
        }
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

    /// 点选题答错留在原题。读字对不上就过去，这一轮不再塞回来重读。
    mutating func take(_ feedback: Answer) -> Move {
        guard let question = current else { return .done }
        switch question {
        case .readCharacter:
            readDeferred = false
            readIsReturn = false
            streak = feedback == .correct ? streak + 1 : 0
            return stepForward()
        case .hearCharacter:
            return stepForward()
        case .rememberGlyph:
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
        if index + 1 < questions.count {
            index += 1
            return .next
        }
        return .done
    }

    static func build(
        character: String,
        photos: [CapturedWordPhoto],
        hearInsteadOfRead: Bool = false,
        restored: (questions: [Segment2Kind], index: Int)? = nil
    ) -> Segment2Session {
        if let restored, !restored.questions.isEmpty {
            let questions = restored.questions.filter { question in
                if case .tapGlyph = question { return false }
                return true
            }
            var session = Segment2Session(character: character, questions: questions)
            let index = restored.questions.indices.contains(restored.index) ? restored.index : 0
            let removedBefore = restored.questions.prefix(index).filter {
                if case .tapGlyph = $0 { return true }
                return false
            }.count
            let adjusted = index - removedBefore
            session.index = questions.indices.contains(adjusted) ? adjusted : 0
            return session
        }
        let listenPhotos = Array(photos.shuffled().prefix(min(3, photos.count)))
        var questions: [Segment2Kind] = listenPhotos.map {
            Segment2Kind.listenPickPhoto(word: $0.wordPhrase, correctPath: $0.relativePath)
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
        questions.append(hearInsteadOfRead ? .hearCharacter : .readCharacter)
        return Segment2Session(character: character, questions: questions)
    }
}

enum PracticeRouter {
    static func segment1Session(character: String, photos: [CapturedWordPhoto]) -> Segment1Session {
        Segment1Session(
            character: character,
            items: photos.map { ($0.wordPhrase, $0.relativePath) },
            speakingLimited: false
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

    /// 这一轮开始时，这个字的读音还不稳定，整轮只留一道开口题。
    private(set) static var limitSpeakingThisRound = false
    /// 这一轮里已经有开口题两次都没对上，后面的开口题改成看和听。
    private(set) static var pronunciationReleasedThisRound = false

    /// 每次从 Hub 开始练习递增，迫使 NavigationStack 重建练习页，避免重练时 `.task` / 语音状态残留。
    private(set) static var viewInstanceID = 0
    /// 段切换时递增；`SpeechService` 只播放与当前 epoch 一致的请求，丢弃上一段迟到的 TTS。
    private(set) static var speechEpoch = 0
    /// 进入练习前 Hub 在 `NavigationPath` 里的深度；段间跳转先收拢到此，避免旧一段页面留在栈里继续播 TTS。
    private static var hubPathDepth = 0

    static func bumpSpeechEpoch() {
        speechEpoch += 1
    }

    static var roundPhotoPaths: [String] { roundPaths }

    static func setLimitSpeaking(_ value: Bool) {
        limitSpeakingThisRound = value
    }

    static func notePronunciationReleased() {
        pronunciationReleasedThisRound = true
    }

    static func setStage(_ value: Int) {
        stage = value
    }

    static func selectRound(character: String, photos: [CapturedWordPhoto]) {
        if let saved = PracticeMemory.bookmark(for: character)?.photoPaths {
            let available = Set(photos.map(\.relativePath))
            let kept = saved.filter { available.contains($0) }
            if !kept.isEmpty {
                roundCharacter = character
                roundPaths = kept
                return
            }
        }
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
        limitSpeakingThisRound = false
        pronunciationReleasedThisRound = false
        bumpSpeechEpoch()
        SpeechService.shared.stop()
    }

    static func popToPracticeHub(path: inout NavigationPath) {
        guard hubPathDepth > 0 else { return }
        while path.count > hubPathDepth {
            path.removeLast()
        }
    }

    /// 练习中途离开，回到进入练习前的 1-3。
    static func returnToHub(path: inout NavigationPath) {
        if hubPathDepth > 0, path.count > hubPathDepth {
            popToPracticeHub(path: &path)
        } else if !path.isEmpty {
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
