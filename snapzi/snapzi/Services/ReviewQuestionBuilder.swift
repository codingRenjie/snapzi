import Foundation
import SwiftData

struct ReviewChoice: Hashable, Identifiable {
    enum Face: Hashable {
        case character(String)
        case photo(String)
        case word(String)
    }

    let id: String
    let face: Face
    let isCorrect: Bool
}

enum ReviewStyle: Hashable {
    /// 左边提示，右边点选。
    case standard
    /// 照片亮一下就收起，再选字。
    case flash
    /// 气球从下方升起，点破写着目标字的气球。
    case balloons
    /// 把字拖回它的照片。
    case deliver
}

struct ReviewQuestion: Hashable, Identifiable {
    let id: Int
    let spoken: String
    /// 左边的实物照片。听音题、看字题为空。
    let imagePath: String?
    /// 左边展示的字或词。看图题、听音题为空。
    let glyph: String?
    /// 作答后才显示的词，避免听音题提前漏出答案。
    let wordReveal: String?
    let choices: [ReviewChoice]
    var style: ReviewStyle = .standard

    /// 错题重做时换一个 id，并打乱选项位置。
    func replaying(id: Int) -> ReviewQuestion {
        ReviewQuestion(
            id: id,
            spoken: spoken,
            imagePath: imagePath,
            glyph: glyph,
            wordReveal: wordReveal,
            choices: choices.shuffled(),
            style: style
        )
    }
}

struct ReviewRound: Hashable {
    let character: String
    let questions: [ReviewQuestion]
}

enum ReviewQuestionBuilder {
    private enum Difficulty {
        case easy, medium, hard
    }

    static func load(isEarly: Bool, in context: ModelContext) -> ReviewRound? {
        guard let record = ReviewSchedule.nextRecord(isEarly: isEarly, in: context) else { return nil }
        let pool = ReviewSchedule.pool(in: context)
        var cards: [String: [ReviewCard]] = [:]
        for item in pool {
            let photos = CharacterProgressStore.photos(for: item.character, in: context)
            cards[item.character] = photos.map {
                ReviewCard(character: item.character, word: $0.wordPhrase, path: $0.relativePath)
            }
        }
        return make(
            core: record.character,
            pool: pool.map(\.character),
            cards: cards
        )
    }

    static func make(
        core: String,
        pool: [String],
        cards: [String: [ReviewCard]]
    ) -> ReviewRound? {
        let own = cards[core] ?? []
        guard !own.isEmpty else { return nil }
        let others = pool.filter { $0 != core && !(cards[$0] ?? []).isEmpty }
        let distractors = Array(others.shuffled().prefix(2))
        let plan = activityPlan(
            includeBalloons: canMakeBalloons(core: core, own: own, distractors: distractors),
            includeDeliver: !distractors.isEmpty
        )
        let questions = plan.enumerated().map { index, slot in
            build(
                slot: slot,
                id: index,
                index: index,
                core: core,
                own: own,
                distractors: distractors,
                cards: cards,
                singleCharacter: others.isEmpty
            )
        }
        return ReviewRound(character: core, questions: questions)
    }

    private enum Slot {
        case flash
        case balloons
        case deliver
        case classic(Difficulty)
    }

    /// 开头是闪照，结尾是看图认字。中间一定放进气球和拖拽（做得到的时候），其余用原来的题穿插。
    private static func activityPlan(includeBalloons: Bool, includeDeliver: Bool) -> [Slot] {
        let count = Int.random(in: 5...7)
        var middle: [Slot] = []
        if includeBalloons { middle.append(.balloons) }
        if includeDeliver { middle.append(.deliver) }
        let fillers: [Slot] = [.classic(.hard), .classic(.medium)]
        var fillerIndex = 0
        while middle.count < count - 2 {
            middle.append(fillers[fillerIndex % fillers.count])
            fillerIndex += 1
        }
        middle.shuffle()
        return [.flash] + middle + [.classic(.easy)]
    }

    private static func build(
        slot: Slot,
        id: Int,
        index: Int,
        core: String,
        own: [ReviewCard],
        distractors: [String],
        cards: [String: [ReviewCard]],
        singleCharacter: Bool
    ) -> ReviewQuestion {
        switch slot {
        case .flash:
            return flashQuestion(id: id, index: index, core: core, own: own, distractors: distractors)
        case .balloons:
            return balloonQuestion(id: id, index: index, core: core, own: own, distractors: distractors)
        case .deliver:
            return deliverQuestion(id: id, index: index, core: core, own: own, distractors: distractors, cards: cards)
        case let .classic(difficulty):
            if singleCharacter {
                if own.count >= 2 {
                    return familyQuestion(id: id, difficulty: difficulty, index: index, core: core, own: own)
                }
                return confirmQuestion(id: id, difficulty: difficulty, card: own[0])
            }
            return choiceQuestion(
                id: id,
                difficulty: difficulty,
                index: index,
                core: core,
                own: own,
                distractors: distractors,
                cards: cards
            )
        }
    }

    private static func flashQuestion(
        id: Int,
        index: Int,
        core: String,
        own: [ReviewCard],
        distractors: [String]
    ) -> ReviewQuestion {
        let card = own[index % own.count]
        let choices = ([core] + distractors).shuffled().map { name in
            ReviewChoice(id: "ch-\(name)", face: .character(name), isCorrect: name == core)
        }
        return ReviewQuestion(
            id: id,
            spoken: "这张照片里的字是哪一个？",
            imagePath: card.path,
            glyph: nil,
            wordReveal: nil,
            choices: choices,
            style: .flash
        )
    }

    private static func balloonQuestion(
        id: Int,
        index: Int,
        core: String,
        own: [ReviewCard],
        distractors: [String]
    ) -> ReviewQuestion {
        let card = own[index % own.count]
        var fillers = card.word.map(String.init).filter { $0 != core && $0 != " " }
        for name in distractors where !fillers.contains(name) {
            fillers.append(name)
        }
        fillers.shuffle()
        let correctCount = Int.random(in: 2...3)
        var glyphs = Array(repeating: core, count: correctCount)
        var cursor = 0
        while glyphs.count < 6, !fillers.isEmpty {
            glyphs.append(fillers[cursor % fillers.count])
            cursor += 1
        }
        let choices = glyphs.shuffled().enumerated().map { offset, glyph in
            ReviewChoice(id: "bl-\(id)-\(offset)", face: .character(glyph), isCorrect: glyph == core)
        }
        return ReviewQuestion(
            id: id,
            spoken: "点破所有包含了\(core)字的气球",
            imagePath: nil,
            glyph: nil,
            wordReveal: nil,
            choices: choices,
            style: .balloons
        )
    }

    private static func canMakeBalloons(core: String, own: [ReviewCard], distractors: [String]) -> Bool {
        guard let card = own.first else { return false }
        let wordOthers = card.word.map(String.init).contains { $0 != core && $0 != " " }
        return wordOthers || !distractors.isEmpty
    }

    private static func deliverQuestion(
        id: Int,
        index: Int,
        core: String,
        own: [ReviewCard],
        distractors: [String],
        cards: [String: [ReviewCard]]
    ) -> ReviewQuestion {
        let card = own[index % own.count]
        let extras = distractors.compactMap { name -> ReviewCard? in
            guard let list = cards[name], !list.isEmpty else { return nil }
            return list[(index + name.count) % list.count]
        }
        return ReviewQuestion(
            id: id,
            spoken: "拖动这个字到跟它有关的一张照片上",
            imagePath: nil,
            glyph: core,
            wordReveal: nil,
            choices: shuffledPhotos(correct: card, extras: extras),
            style: .deliver
        )
    }

    private static func choiceQuestion(
        id: Int,
        difficulty: Difficulty,
        index: Int,
        core: String,
        own: [ReviewCard],
        distractors: [String],
        cards: [String: [ReviewCard]]
    ) -> ReviewQuestion {
        let card = own[index % own.count]
        let extras = distractors.compactMap { name -> ReviewCard? in
            guard let list = cards[name], !list.isEmpty else { return nil }
            return list[(index + name.count) % list.count]
        }
        switch difficulty {
        case .easy:
            let characters = ([core] + distractors).shuffled().map { name in
                ReviewChoice(id: "ch-\(name)", face: .character(name), isCorrect: name == core)
            }
            return ReviewQuestion(
                id: id,
                spoken: "这张照片里的字是哪一个？",
                imagePath: card.path,
                glyph: nil,
                wordReveal: nil,
                choices: characters
            )
        case .medium:
            return ReviewQuestion(
                id: id,
                spoken: "哪一张图是\(card.word)？",
                imagePath: nil,
                glyph: nil,
                wordReveal: card.word,
                choices: shuffledPhotos(correct: card, extras: extras)
            )
        case .hard:
            return ReviewQuestion(
                id: id,
                spoken: "跟这个字有关的图片是哪一张？",
                imagePath: nil,
                glyph: core,
                wordReveal: nil,
                choices: shuffledPhotos(correct: card, extras: extras)
            )
        }
    }

    /// 只有一个已学字、但有多张照片：在这个字自己的词和照片里选。
    private static func familyQuestion(
        id: Int,
        difficulty: Difficulty,
        index: Int,
        core: String,
        own: [ReviewCard]
    ) -> ReviewQuestion {
        let card = own[index % own.count]
        switch difficulty {
        case .easy:
            let words = uniqueWords(in: capped(own, including: card)).shuffled().map { item in
                ReviewChoice(id: "wd-\(item.path)", face: .word(item.word), isCorrect: item.path == card.path)
            }
            return ReviewQuestion(
                id: id,
                spoken: "这张照片是哪一个词？",
                imagePath: card.path,
                glyph: nil,
                wordReveal: nil,
                choices: words
            )
        case .medium:
            let extras = capped(own, including: card).filter { $0.path != card.path }
            return ReviewQuestion(
                id: id,
                spoken: "哪一张图是\(card.word)？",
                imagePath: nil,
                glyph: nil,
                wordReveal: card.word,
                choices: shuffledPhotos(correct: card, extras: extras)
            )
        case .hard:
            let extras = capped(own, including: card).filter { $0.path != card.path }
            return ReviewQuestion(
                id: id,
                spoken: "哪一张是这个词？",
                imagePath: nil,
                glyph: card.word,
                wordReveal: nil,
                choices: shuffledPhotos(correct: card, extras: extras)
            )
        }
    }

    /// 只有一张照片：每题都是对着这一张的确认，仍然凑满一轮。
    private static func confirmQuestion(id: Int, difficulty: Difficulty, card: ReviewCard) -> ReviewQuestion {
        let character = ReviewChoice(id: "ch-\(card.character)", face: .character(card.character), isCorrect: true)
        let photo = ReviewChoice(id: "ph-\(card.path)", face: .photo(card.path), isCorrect: true)
        switch difficulty {
        case .easy:
            return ReviewQuestion(
                id: id,
                spoken: "这张照片里的字是哪一个？",
                imagePath: card.path,
                glyph: nil,
                wordReveal: nil,
                choices: [character]
            )
        case .medium:
            return ReviewQuestion(
                id: id,
                spoken: "哪一张图是\(card.word)？",
                imagePath: nil,
                glyph: nil,
                wordReveal: card.word,
                choices: [photo]
            )
        case .hard:
            return ReviewQuestion(
                id: id,
                spoken: "跟这个字有关的图片是哪一张？",
                imagePath: nil,
                glyph: card.character,
                wordReveal: nil,
                choices: [photo]
            )
        }
    }

    private static func shuffledPhotos(correct: ReviewCard, extras: [ReviewCard]) -> [ReviewChoice] {
        var seen = Set([correct.path])
        var cards = [correct]
        for extra in extras where seen.insert(extra.path).inserted {
            cards.append(extra)
        }
        return cards.shuffled().map { card in
            ReviewChoice(id: "ph-\(card.path)", face: .photo(card.path), isCorrect: card.path == correct.path)
        }
    }

    private static func capped(_ cards: [ReviewCard], including required: ReviewCard, limit: Int = 3) -> [ReviewCard] {
        var result = [required]
        for card in cards.shuffled() where card.path != required.path && result.count < limit {
            result.append(card)
        }
        return result
    }

    private static func uniqueWords(in cards: [ReviewCard]) -> [ReviewCard] {
        var seen = Set<String>()
        return cards.filter { seen.insert($0.word).inserted }
    }
}

struct ReviewCard: Hashable {
    let character: String
    let word: String
    let path: String
}
