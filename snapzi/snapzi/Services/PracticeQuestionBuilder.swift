import Foundation
import SwiftUI

enum Segment2Kind: Hashable {
    case listenPickPhoto(word: String, correctPath: String)
    case threePhotosPickChar(paths: [String], words: [String])
    case readCharacter
}

struct Segment1Session {
    let character: String
    let items: [(word: String, path: String)]
    var index: Int = 0

    var current: (word: String, path: String)? {
        guard items.indices.contains(index) else { return nil }
        return items[index]
    }

    var isLast: Bool { index >= items.count - 1 }

    mutating func advance() { index += 1 }
}

struct Segment2Session {
    let character: String
    let questions: [Segment2Kind]
    var index: Int = 0

    var current: Segment2Kind? {
        guard questions.indices.contains(index) else { return nil }
        return questions[index]
    }

    var isLast: Bool { index >= questions.count - 1 }

    mutating func advance() { index += 1 }

    static func build(character: String, photos: [CapturedWordPhoto]) -> Segment2Session {
        var questions: [Segment2Kind] = []
        for photo in photos {
            questions.append(.listenPickPhoto(word: photo.wordPhrase, correctPath: photo.relativePath))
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
        questions.shuffle()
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
    /// 每次从 Hub 开始练习递增，迫使 NavigationStack 重建练习页，避免重练时 `.task` / 语音状态残留。
    private(set) static var viewInstanceID = 0
    /// 段切换时递增；`SpeechService` 只播放与当前 epoch 一致的请求，丢弃上一段迟到的 TTS。
    private(set) static var speechEpoch = 0
    /// 进入练习前 Hub 在 `NavigationPath` 里的深度；段间跳转先收拢到此，避免旧一段页面留在栈里继续播 TTS。
    private static var hubPathDepth = 0

    static func bumpSpeechEpoch() {
        speechEpoch += 1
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
