import Foundation

enum SnapZiRoute: Hashable {
    case keywordPick
    case characterHub(String)
    /// 拍过至少一张后，从字库页点这个字，先听介绍再看照片。
    case characterIntro(String)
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
    /// 学完一个新字后，问要不要复习。
    case reviewOffer
    /// 池里有字，但都还没到复习日。参数是最早的那一天。
    case reviewNotYet(Date)
    /// 参数：是否为还没到期时的提前复习。
    case reviewSession(Bool)
}
