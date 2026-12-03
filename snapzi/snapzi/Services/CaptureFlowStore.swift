import UIKit
import Observation

@Observable
final class CaptureFlowStore {
    var keywordCharacter: String = ""
    /// 相机或相册里的原图，裁切时用它，避免只能在已经切过的正方形里再切。
    var sourceImage: UIImage?
    var squareImage: UIImage?
    /// 当前正方形在原图上的范围，再次打开裁切时沿用。
    var appliedCrop: CGRect?
    var suggestedWords: [String] = []
    var selectedWord: String = ""
    /// 这张图是 AI 生成的。确认页左边回到生图，而不是重拍。
    var imageIsGenerated = false
    /// 生图对话框里的那句话。再生成时还留着。
    var aiPrompt = ""
    /// 从确认页回到拍照页时，重新打开生图对话框。
    var reopenAIGenerate = false
}
