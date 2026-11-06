import UIKit

/// 首次唤起系统键盘前会冷启动 2–3 秒；在进选词页前预热一次。
enum KeyboardWarmup {
    private static var didWarm = false

    static func prewarmIfNeeded() {
        guard !didWarm else { return }
        didWarm = true
        DispatchQueue.main.async {
            guard
                let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                let window = scene.windows.first(where: \.isKeyWindow)
            else { return }
            let field = UITextField(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
            field.alpha = 0.01
            field.autocorrectionType = .no
            window.addSubview(field)
            field.becomeFirstResponder()
            field.resignFirstResponder()
            field.removeFromSuperview()
        }
    }
}
