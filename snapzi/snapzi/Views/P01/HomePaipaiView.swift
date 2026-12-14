import SwiftUI

/// 首页举机拍拍。身体、双手、快门分三层，跳入和落地压扁作用在整组上。
struct HomePaipaiView: View {
    var scale: CGFloat
    var panelWidth: CGFloat
    var isHome: Bool

    @State private var landed = false
    @State private var blinking = false
    @State private var handsShift: CGFloat = 0
    @State private var shutterScale: CGFloat = 1

    var body: some View {
        PaipaiEntrance(
            scale: scale,
            side: PaipaiHop.side(scale),
            panelWidth: panelWidth,
            runID: isHome ? 1 : 0,
            ground: Self.ground,
            opaqueRight: Self.opaqueRight,
            hit: .camera,
            onTap: { SpeechService.shared.speak(Self.tapLine, screen: .home) },
            landed: $landed
        ) {
            layers
        }
        .task(id: landed) {
            guard landed else {
                handsShift = 0
                shutterScale = 1
                blinking = false
                return
            }
            await withTaskGroup(of: Void.self) { group in
                group.addTask { @MainActor in await sway() }
                group.addTask { @MainActor in await breathe() }
                group.addTask { @MainActor in await blinkLoop() }
            }
        }
        .onDisappear {
            landed = false
            SpeechService.shared.stop(screen: .home)
        }
    }

    static func side(_ scale: CGFloat) -> CGFloat {
        PaipaiHop.side(scale)
    }

    private var layers: some View {
        ZStack {
            Image(blinking ? "PaipaiCameraBodyBlink" : "PaipaiCameraBody")
                .resizable()
                .scaledToFit()
            Image("PaipaiCameraHands")
                .resizable()
                .scaledToFit()
                .offset(y: (landed ? handsShift : 0) * PaipaiHop.sway * scale)
            Image("PaipaiCameraShutter")
                .resizable()
                .scaledToFit()
                .scaleEffect(landed ? shutterScale : 1, anchor: Self.shutterAnchor)
        }
    }

    private func sway() async {
        var dir: CGFloat = -1
        while !Task.isCancelled {
            withAnimation(.easeInOut(duration: 1.05)) {
                handsShift = dir
            }
            dir = dir == -1 ? 1 : -1
            do {
                try await Task.sleep(for: .seconds(1.05))
            } catch {
                return
            }
        }
    }

    private func breathe() async {
        var big = true
        while !Task.isCancelled {
            withAnimation(.easeInOut(duration: 1.2)) {
                shutterScale = big ? 1.3 : 0.9
            }
            big.toggle()
            do {
                try await Task.sleep(for: .seconds(1.2))
            } catch {
                return
            }
        }
    }

    private func blinkLoop() async {
        while !Task.isCancelled {
            let wait = Double.random(in: 1...3)
            do {
                try await Task.sleep(for: .seconds(wait))
            } catch {
                return
            }
            blinking = true
            do {
                try await Task.sleep(for: .milliseconds(120))
            } catch {
                return
            }
            blinking = false
        }
    }

    private static let ground: CGFloat = 1637.0 / 2048
    private static let shutterAnchor = UnitPoint(x: 1312.5 / 2048.0, y: 521.5 / 2048.0)
    private static let opaqueRight: CGFloat = 1682.0 / 2048
    private static let tapLine = "我是拍拍，一起拍照片识字吧"
}
