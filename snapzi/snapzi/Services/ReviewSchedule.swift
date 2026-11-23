import Foundation
import SwiftData

/// 复习日按自然日计算。周一晚上学完，下次复习日是周二。
enum ReviewCalendar {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    static var today: Date { calendar.startOfDay(for: .now) }

    static func startOfDay(_ date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    static func addingDays(_ days: Int, to date: Date) -> Date {
        calendar.date(byAdding: .day, value: days, to: startOfDay(date)) ?? date
    }

    static func isDue(_ date: Date?) -> Bool {
        guard let date else { return false }
        return startOfDay(date) <= today
    }

    static func overdueDays(of date: Date) -> Int {
        calendar.dateComponents([.day], from: startOfDay(date), to: today).day ?? 0
    }

    static func dayLabel(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日"
        return formatter.string(from: date)
    }
}

/// 上次复习未通过。不放进 SwiftData，避免给已有字库做迁移。
enum ReviewMemory {
    private static let key = "snapzi.review.lastFailedCharacters"

    static func isFailed(_ character: String) -> Bool {
        failedSet().contains(character)
    }

    static func setFailed(_ character: String, _ failed: Bool) {
        var set = failedSet()
        if failed {
            set.insert(character)
        } else {
            set.remove(character)
        }
        UserDefaults.standard.set(Array(set).sorted(), forKey: key)
    }

    private static func failedSet() -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
    }
}

/// 学完一个新字、回到 Hub 后，是否要问家长要不要复习。只在内存里记一次。
enum ReviewPromptCenter {
    private static var armed = false

    static func arm() { armed = true }

    static func take() -> Bool {
        let value = armed
        armed = false
        return value
    }
}

enum ReviewSchedule {
    /// 已经三段完成、并且还有照片的字。
    static func pool(in context: ModelContext) -> [LearnedCharacter] {
        CharacterProgressStore.masteredCharacters(in: context).filter { record in
            !CharacterProgressStore.photos(for: record.character, in: context).isEmpty
        }
    }

    /// 今天到期或已经逾期的字，按逾期更久、间隔更短、上次答错、汉字顺序排列。
    static func dueRecords(in context: ModelContext) -> [LearnedCharacter] {
        pool(in: context)
            .filter { ReviewCalendar.isDue($0.nextReviewAt) }
            .sorted { comesBefore($0, $1) }
    }

    static func earliestUpcoming(in context: ModelContext) -> Date? {
        pool(in: context)
            .filter { !ReviewCalendar.isDue($0.nextReviewAt) }
            .sorted { comesBefore($0, $1) }
            .first?
            .nextReviewAt
    }

    static func nextRecord(isEarly: Bool, in context: ModelContext) -> LearnedCharacter? {
        prepare(in: context)
        if isEarly {
            return pool(in: context)
                .filter { !ReviewCalendar.isDue($0.nextReviewAt) }
                .sorted { comesBefore($0, $1) }
                .first
        }
        return dueRecords(in: context).first
    }

    static func hasDueCharacters(excluding character: String, in context: ModelContext) -> Bool {
        prepare(in: context)
        return dueRecords(in: context).contains { $0.character != character }
    }

    /// 旧数据里已经全橙、但还没有复习日的字，记成今天就可以复习。
    static func prepare(in context: ModelContext) {
        var changed = false
        for record in pool(in: context) where record.nextReviewAt == nil {
            record.reviewIntervalDays = 1
            record.nextReviewAt = ReviewCalendar.today
            record.mastery = .recognizing
            ReviewMemory.setFailed(record.character, false)
            changed = true
        }
        if changed {
            try? context.save()
        }
    }

    /// 第一次三段学完。间隔 1 天，明天才到期，先不算稳固。
    static func enrollNewlyMastered(_ record: LearnedCharacter) {
        record.reviewIntervalDays = 1
        record.nextReviewAt = ReviewCalendar.addingDays(1, to: .now)
        record.mastery = .recognizing
        record.lastStudiedAt = .now
        ReviewMemory.setFailed(record.character, false)
    }

    /// 新照片或照片删光后离开复习池。
    static func clearSchedule(_ record: LearnedCharacter) {
        record.nextReviewAt = nil
        record.reviewIntervalDays = 1
        ReviewMemory.setFailed(record.character, false)
        if record.mastery == .solid {
            record.mastery = .recognizing
        }
    }

    /// 三题全对则升一档；有错则回到 1 天。日期从今天起算。
    @discardableResult
    static func apply(passed: Bool, to record: LearnedCharacter) -> String {
        if passed {
            let previous = record.reviewIntervalDays
            let next = previous >= 3 ? 7 : 3
            record.reviewIntervalDays = next
            record.nextReviewAt = ReviewCalendar.addingDays(next, to: .now)
            record.lastStudiedAt = .now
            ReviewMemory.setFailed(record.character, false)
            record.mastery = previous >= 3 ? .solid : .recognizing
            return next == 7 ? "这个字 7 天后再复习" : "这个字 3 天后再复习"
        }
        record.reviewIntervalDays = 1
        record.nextReviewAt = ReviewCalendar.addingDays(1, to: .now)
        record.lastStudiedAt = .now
        record.mastery = .recognizing
        ReviewMemory.setFailed(record.character, true)
        return "这个字明天再见面"
    }

    /// 逾期更久在前；同样逾期时间隔短的在前；再看上次是否答错；最后按汉字。
    private static func comesBefore(_ lhs: LearnedCharacter, _ rhs: LearnedCharacter) -> Bool {
        let leftOver = overdueDays(lhs)
        let rightOver = overdueDays(rhs)
        if leftOver != rightOver { return leftOver > rightOver }
        if lhs.reviewIntervalDays != rhs.reviewIntervalDays {
            return lhs.reviewIntervalDays < rhs.reviewIntervalDays
        }
        let leftFailed = ReviewMemory.isFailed(lhs.character)
        let rightFailed = ReviewMemory.isFailed(rhs.character)
        if leftFailed != rightFailed { return leftFailed && !rightFailed }
        return lhs.character < rhs.character
    }

    private static func overdueDays(_ record: LearnedCharacter) -> Int {
        guard let next = record.nextReviewAt else { return .max }
        return ReviewCalendar.overdueDays(of: next)
    }
}

enum ReviewEntry {
    /// 有到期字就进会话；池子是空的返回 nil；都还没到期则进入提前复习说明。
    static func route(in context: ModelContext) -> SnapZiRoute? {
        ReviewSchedule.prepare(in: context)
        if !ReviewSchedule.dueRecords(in: context).isEmpty {
            return .reviewSession(false)
        }
        if ReviewSchedule.pool(in: context).isEmpty {
            return nil
        }
        let date = ReviewSchedule.earliestUpcoming(in: context) ?? ReviewCalendar.addingDays(1, to: .now)
        return .reviewNotYet(date)
    }
}
