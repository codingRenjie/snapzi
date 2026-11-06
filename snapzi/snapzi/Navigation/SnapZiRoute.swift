import Foundation

enum SnapZiRoute: Hashable {
    case keywordPick
    case characterHub(String)
    case camera(String)
    case photoConfirm(String)
    case photoWordLink(String)
    case segment1(String)
    case segment2(String)
    case segment3Intro(String)
    case segment3Fixed(String)
    /// 参数：字、刚完成的段号（1…3）。
    case segmentCelebration(String, Int)
    case characterLibrary
    case photoLibrary
}
