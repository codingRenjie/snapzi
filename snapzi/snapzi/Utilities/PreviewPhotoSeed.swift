#if DEBUG
import Foundation
import SwiftData

/// 调试运行时，把「门」摆成 8 个圆角占位，方便看页面 03 的两行照片和待拍词队列。
enum PreviewPhotoSeed {
    private static let flagKey = "snapzi.doorLayoutPreview.v8"
    private static let placeholderWords = ["房门", "柜门", "车门", "冰箱门", "大门", "校门", "木门", "天安门"]

    static func seedDoorFamilyIfNeeded(in context: ModelContext) {
        guard !UserDefaults.standard.bool(forKey: flagKey) else { return }
        let character = "门"
        for photo in CharacterProgressStore.photos(for: character, in: context) {
            CharacterProgressStore.deletePhoto(photo, in: context)
        }
        for (index, word) in placeholderWords.enumerated() {
            context.insert(
                CapturedWordPhoto(
                    keywordCharacter: character,
                    wordPhrase: word,
                    relativePath: "layout-placeholder-\(index)",
                    createdAt: Date().addingTimeInterval(TimeInterval(index))
                )
            )
        }
        try? context.save()
        UserDefaults.standard.set(true, forKey: flagKey)
    }
}
#endif
