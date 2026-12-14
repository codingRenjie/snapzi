import SwiftUI

/// 生图等待时的小恐龙。灰色方块像素，点一下跳起来，绊到仙人掌会顿一下。照片一到，这个画面会直接卸掉。
struct DinoWaitGame: View {
    @State private var jumpStart: TimeInterval?
    @State private var stumbleUntil: TimeInterval = 0
    @State private var stumbledIDs: Set<Int> = []

    private let jumpDuration = 0.58

    var body: some View {
        GeometryReader { geo in
            let scale = geo.size.width / 1153
            let pixel = 2.5 * scale
            TimelineView(.animation) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    draw(context: &context, size: size, time: time, scale: scale, pixel: pixel)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    jump(at: time, scale: scale, pixel: pixel)
                }
                .onChange(of: time) { _, time in
                    collide(at: time, size: geo.size, scale: scale, pixel: pixel)
                }
            }
        }
    }

    private func draw(context: inout GraphicsContext, size: CGSize, time: TimeInterval, scale: CGFloat, pixel: CGFloat) {
        let groundTop = size.height - 56 * scale
        let scroll = (CGFloat(time) * 170 * scale / pixel).rounded(.down) * pixel
        let jumping = jumpHeight(at: time, scale: scale, pixel: pixel)
        let stumbling = stumbleAmount(at: time) > 0

        drawClouds(context: &context, size: size, scroll: scroll * 0.28, scale: scale, pixel: pixel)
        drawGround(context: &context, size: size, groundTop: groundTop, scroll: scroll, scale: scale, pixel: pixel)

        let rocks = obstacles(at: scroll, scale: scale)
        for rock in rocks {
            let sprite = rock.cluster ? PixelSprites.cluster : PixelSprites.smallCactus
            let origin = CGPoint(
                x: rock.x,
                y: groundTop - CGFloat(sprite.count) * pixel
            )
            stamp(sprite, at: origin, pixel: pixel, color: PixelSprites.ink, into: &context)
        }

        let dino = jumping > pixel ? PixelSprites.dinoJump : (legFrame(at: time, moving: !stumbling) ? PixelSprites.dinoRunA : PixelSprites.dinoRunB)
        let sink = stumbling ? pixel * 2 : 0
        let dinoX = 520 * scale
        // 脚在第 22 行，踩在地平线上。
        let origin = CGPoint(x: dinoX, y: groundTop - 22 * pixel + sink - jumping)
        stamp(dino, at: origin, pixel: pixel, color: PixelSprites.ink, into: &context)
    }

    private func drawClouds(context: inout GraphicsContext, size: CGSize, scroll: CGFloat, scale: CGFloat, pixel: CGFloat) {
        let sprite = PixelSprites.cloud
        let width = CGFloat(sprite[0].count) * pixel
        let span = size.width + width + 80 * scale
        let starts = [427 * scale, 996 * scale]
        for start in starts {
            var x = start - scroll
            x = x.truncatingRemainder(dividingBy: span)
            if x < -width { x += span }
            let origin = CGPoint(x: x, y: 48 * scale)
            stamp(sprite, at: origin, pixel: pixel, color: PixelSprites.cloudInk, into: &context)
        }
    }

    private func drawGround(context: inout GraphicsContext, size: CGSize, groundTop: CGFloat, scroll: CGFloat, scale: CGFloat, pixel: CGFloat) {
        let tile = Array(PixelSprites.groundTile)
        let count = tile.count
        let inset = 28 * scale
        var x = inset
        let startIndex = Int((scroll / pixel).rounded(.down))
        var column = 0
        while x < size.width - inset {
            let mark = tile[(startIndex + column) % count]
            if mark != "." {
                let tall = mark == "^"
                let rect = CGRect(x: x, y: groundTop - (tall ? pixel * 2 : pixel), width: pixel + 0.35, height: tall ? pixel * 2 : pixel)
                context.fill(Path(rect), with: .color(PixelSprites.ink))
            }
            x += pixel
            column += 1
        }
    }

    private func stamp(_ sprite: [String], at origin: CGPoint, pixel: CGFloat, color: Color, into context: inout GraphicsContext) {
        let ox = (origin.x / pixel).rounded(.down) * pixel
        let oy = (origin.y / pixel).rounded(.down) * pixel
        for (y, row) in sprite.enumerated() {
            for (x, ch) in row.enumerated() where ch != "." {
                let rect = CGRect(
                    x: ox + CGFloat(x) * pixel,
                    y: oy + CGFloat(y) * pixel,
                    width: pixel + 0.35,
                    height: pixel + 0.35
                )
                let fill: Color = ch == "o" ? .white : color
                context.fill(Path(rect), with: .color(fill))
            }
        }
    }

    private func legFrame(at time: TimeInterval, moving: Bool) -> Bool {
        guard moving else { return true }
        return Int(time / 0.14) % 2 == 0
    }

    private func jump(at time: TimeInterval, scale: CGFloat, pixel: CGFloat) {
        guard jumpHeight(at: time, scale: scale, pixel: pixel) < pixel * 2 else { return }
        jumpStart = time
        FeedbackSound.shared.playTap()
    }

    private func jumpHeight(at time: TimeInterval, scale: CGFloat, pixel: CGFloat) -> CGFloat {
        guard let jumpStart else { return 0 }
        let elapsed = time - jumpStart
        guard elapsed >= 0, elapsed < jumpDuration else { return 0 }
        let height = sin(elapsed / jumpDuration * .pi) * 112 * scale
        return (height / pixel).rounded(.down) * pixel
    }

    private func stumbleAmount(at time: TimeInterval) -> CGFloat {
        let remaining = stumbleUntil - time
        guard remaining > 0 else { return 0 }
        return remaining / 0.36
    }

    private struct Rock {
        var id: Int
        var x: CGFloat
        var cluster: Bool
    }

    private func obstacles(at scroll: CGFloat, scale: CGFloat) -> [Rock] {
        let spacing = 285 * scale
        let first = Int(floor(scroll / spacing)) - 1
        return (0..<6).map { offset in
            let id = first + offset
            let x = 113 * scale + CGFloat(id) * spacing - scroll
            return Rock(id: id, x: x, cluster: id % 2 == 1)
        }
    }

    private func collide(at time: TimeInterval, size: CGSize, scale: CGFloat, pixel: CGFloat) {
        guard size.width > 100 else { return }
        let jump = jumpHeight(at: time, scale: scale, pixel: pixel)
        guard time >= stumbleUntil else { return }
        let scroll = (CGFloat(time) * 170 * scale / pixel).rounded(.down) * pixel
        let dinoLeft = 520 * scale + 8 * pixel
        let dinoRight = 520 * scale + 22 * pixel
        for rock in obstacles(at: scroll, scale: scale) where !stumbledIDs.contains(rock.id) {
            let sprite = rock.cluster ? PixelSprites.cluster : PixelSprites.smallCactus
            let cactusHeight = CGFloat(sprite.count) * pixel
            guard jump < cactusHeight * 0.62 else { continue }
            let cactusLeft = rock.x + pixel
            let cactusRight = rock.x + CGFloat(sprite[0].count - 1) * pixel
            guard dinoRight > cactusLeft, dinoLeft < cactusRight else { continue }
            stumbledIDs.insert(rock.id)
            stumbleUntil = time + 0.36
            return
        }
    }
}

private enum PixelSprites {
    static let ink = Color(red: 73.0 / 255, green: 73.0 / 255, blue: 73.0 / 255)
    static let cloudInk = Color(white: 0.74)

    /// `#` 是灰块，`o` 是眼睛，`.` 空。每行 24 格。
    static let dinoRunA = [
        "........................",
        "...............########.",
        "...............########.",
        "...............##o#####.",
        "...............#####....",
        "...............########.",
        "...............########.",
        "..............########..",
        "............##########..",
        "##........###########...",
        "##......##############..",
        "#####.#############.##..",
        ".##################.....",
        ".##################.....",
        "...################.....",
        "......#############.....",
        "......#############.....",
        ".........##...##........",
        ".........##...##........",
        ".........##...##........",
        "........###...##........",
        "..............###.......",
        "........................",
        "........................",
    ]

    static let dinoRunB = [
        "........................",
        "...............########.",
        "...............########.",
        "...............##o#####.",
        "...............#####....",
        "...............########.",
        "...............########.",
        "..............########..",
        "............##########..",
        "##........###########...",
        "##......##############..",
        "#####.#############.##..",
        ".##################.....",
        ".##################.....",
        "...################.....",
        "......#############.....",
        "......#############.....",
        "........##.....##.......",
        "........##.....##.......",
        "........##.....###......",
        "........##..............",
        "........###.............",
        "........................",
        "........................",
    ]

    static let dinoJump = [
        "........................",
        "...............########.",
        "...............########.",
        "...............##o#####.",
        "...............#####....",
        "...............########.",
        "...............########.",
        "..............########..",
        "............##########..",
        "##........###########...",
        "##......##############..",
        "#####.#############.##..",
        ".##################.....",
        ".##################.....",
        "...################.....",
        "......#############.....",
        "......##.....##.........",
        "......##.....##.........",
        "........................",
        "........................",
        "........................",
        "........................",
        "........................",
        "........................",
    ]

    static let smallCactus = [
        "...##...",
        "...##...",
        "##.##...",
        "##.##...",
        "#####...",
        "#####.##",
        "...##.##",
        "...#####",
        "...#####",
        "...##...",
        "...##...",
        "...##...",
        "...##...",
        "...##...",
        "...##...",
        "...##...",
        "...##...",
        "...##...",
    ]

    static let cluster = [
        "........................................",
        "........................................",
        ".....###.......................###......",
        ".....###.......................###......",
        ".....###.......................###......",
        ".##..###.......................###......",
        ".##..###......###..............###..##..",
        ".##..###......###..............###..##..",
        ".#######......###..............###..##..",
        ".#######......###..##..........#######..",
        ".....###......###..##..........#######..",
        ".....###......###..##..........###......",
        ".....###......#######..##......###......",
        ".....###......#######..##......###......",
        ".....###......###....####......###......",
        ".....###......###....######....###......",
        ".....###......###....######....###......",
        ".....###......###....######....###......",
        ".....###......###......####....###......",
        ".....###......###......##......###......",
        ".....###......###......##......###......",
        ".....###......###......##......###......",
        ".....###......###......##......###......",
        ".....###......###......##......###......",
        ".....###......###......##......###......",
        ".....###......###......##......###......",
    ]

    static let cloud = [
        ".......cccccc...........",
        "....ccc......ccc........",
        "..cc............cc......",
        ".c................c.....",
        "..cc............cc......",
        "....ccc......ccc........",
        ".......cccccc...........",
    ]

    /// `#` 地面，`^` 高出一格的小土包，`.` 断开。
    static let groundTile = "##..#...##....#..##...#....##..^...#...##.....#..##...#.."
}
