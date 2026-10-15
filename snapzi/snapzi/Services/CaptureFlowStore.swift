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
}
