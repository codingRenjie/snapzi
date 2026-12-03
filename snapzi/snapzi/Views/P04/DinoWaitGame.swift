import SwiftUI

/// 生图等待时的小恐龙。点一下跳起来，绊到了继续跑。照片一到，这个画面会直接卸掉。
struct DinoWaitGame: View {
    @State private var jumpStart: TimeInterval?
    @State private var stumbleUntil: TimeInterval = 0
    @State private var stumbledIDs: Set<Int> = []
    @State private var hasJumped = false

    private let jumpDuration = 0.64

    var body: some View {
        TimelineView(.animation) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            GeometryReader { geo in
                let height = jumpHeight(at: time)
                let rocks = obstacles(at: time, width: geo.size.width)
                let dinoX = geo.size.width * 0.18
                ZStack(alignment: .bottomLeading) {
                    VStack(spacing: 14) {
                        WaitSpinner(time: time)
                        Text("正在变出一张照片")
                            .font(.title.bold())
                            .foregroundStyle(.white)
                        if !hasJumped {
                            Text("点一下，跳起来")
                                .font(.title3.bold())
                                .foregroundStyle(.white.opacity(0.9))
                        }
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(.top, 28)

                    Rectangle()
                        .fill(Color.white.opacity(0.92))
                        .frame(height: 10)

                    Ellipse()
                        .fill(Color.black.opacity(0.22))
                        .frame(width: max(26, 64 - height * 0.22), height: 12)
                        .offset(x: dinoX + 22, y: -2)

                    ForEach(rocks) { rock in
                        WaitRock()
                            .offset(x: rock.x)
                    }

                    WaitDino(time: time, stumble: stumbleAmount(at: time))
                        .offset(x: dinoX, y: -height)
                }
                .padding(.bottom, 28)
                .contentShape(Rectangle())
                .onTapGesture {
                    jump(at: time, height: height)
                }
                .onChange(of: time) { _, time in
                    guard geo.size.width > 100 else { return }
                    collide(at: time, jump: height, dinoX: dinoX, rocks: rocks)
                }
            }
        }
    }

    private func jump(at time: TimeInterval, height: CGFloat) {
        guard height < 8 else { return }
        jumpStart = time
        hasJumped = true
        FeedbackSound.shared.playTap()
    }

    private func jumpHeight(at time: TimeInterval) -> CGFloat {
        guard let jumpStart else { return 0 }
        let elapsed = time - jumpStart
        guard elapsed >= 0, elapsed < jumpDuration else { return 0 }
        return sin(elapsed / jumpDuration * .pi) * 150
    }

    private func stumbleAmount(at time: TimeInterval) -> CGFloat {
        let remaining = stumbleUntil - time
        guard remaining > 0 else { return 0 }
        let progress = 1 - remaining / 0.38
        return sin(min(1, max(0, progress)) * .pi)
    }

    private func obstacles(at time: TimeInterval, width: CGFloat) -> [WaitObstacle] {
        let speed: CGFloat = 240
        let spacing: CGFloat = 540
        let lead = CGFloat(time) * speed
        let first = Int(floor(lead / spacing)) - 1
        return (0..<5).compactMap { offset in
            let id = first + offset
            let x = width + 40 - (lead - CGFloat(id) * spacing)
            guard x > -80, x < width + 80 else { return nil }
            return WaitObstacle(id: id, x: x)
        }
    }

    private func collide(at time: TimeInterval, jump: CGFloat, dinoX: CGFloat, rocks: [WaitObstacle]) {
        guard jump < 62, time >= stumbleUntil else { return }
        let dinoLeft = dinoX + 24
        let dinoRight = dinoX + 96
        for rock in rocks where !stumbledIDs.contains(rock.id) {
            let overlaps = dinoRight > rock.x + 10 && dinoLeft < rock.x + 40
            guard overlaps else { continue }
            stumbledIDs.insert(rock.id)
            stumbleUntil = time + 0.38
            return
        }
    }
}

private struct WaitObstacle: Identifiable {
    let id: Int
    let x: CGFloat
}

private struct WaitSpinner: View {
    var time: TimeInterval

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.white)
                .frame(width: 168, height: 168)
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(AppTheme.sky)
                .frame(width: 144, height: 144)
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(AppTheme.orange)
                    .frame(width: 22, height: 22)
                    .offset(y: -28)
                    .rotationEffect(.degrees(time * 80 + Double(index) * 120))
            }
            Circle()
                .fill(Color.white)
                .frame(width: 42, height: 42)
                .scaleEffect(1 + 0.08 * sin(time * 3))
        }
    }
}

private struct WaitDino: View {
    var time: TimeInterval
    var stumble: CGFloat

    var body: some View {
        let step = sin(time * 14) * (1 - stumble)
        ZStack(alignment: .bottom) {
            Capsule()
                .fill(AppTheme.orangeDark)
                .frame(width: 40, height: 14)
                .rotationEffect(.degrees(24))
                .offset(x: -34, y: -30)
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(AppTheme.orange)
                .frame(width: 82, height: 46)
                .offset(y: -20)
            Capsule()
                .fill(Color.white.opacity(0.9))
                .frame(width: 34, height: 16)
                .offset(x: 8, y: -26)
            Circle()
                .fill(AppTheme.orange)
                .frame(width: 42, height: 42)
                .offset(x: 34, y: -54)
            Capsule()
                .fill(AppTheme.orangeDark)
                .frame(width: 18, height: 12)
                .offset(x: 52, y: -48)
            Circle()
                .fill(Color.white)
                .frame(width: 12, height: 12)
                .offset(x: 42, y: -64)
            Circle()
                .fill(Color.black)
                .frame(width: 5, height: 5)
                .offset(x: 44, y: -64)
            Capsule()
                .fill(AppTheme.orangeDark)
                .frame(width: 11, height: 24)
                .offset(x: -6, y: step * 7)
            Capsule()
                .fill(AppTheme.orangeDark)
                .frame(width: 11, height: 24)
                .offset(x: 16, y: -step * 7)
        }
        .frame(width: 110, height: 96, alignment: .bottom)
        .rotationEffect(.degrees(stumble * -18), anchor: .bottom)
        .offset(y: stumble * 8)
    }
}

private struct WaitRock: View {
    var body: some View {
        ZStack(alignment: .bottom) {
            Capsule()
                .fill(AppTheme.sky)
                .frame(width: 16, height: 46)
                .offset(x: -12)
            Capsule()
                .fill(Color.white)
                .frame(width: 20, height: 62)
            Capsule()
                .fill(AppTheme.sky)
                .frame(width: 14, height: 36)
                .offset(x: 12)
        }
        .frame(width: 48, height: 68, alignment: .bottom)
    }
}
