import SwiftUI
import SwiftData
import UIKit

struct CharacterHubView: View {
    @Environment(\.modelContext) private var modelContext
    @Binding var path: NavigationPath
    let character: String

    @Query private var photos: [CapturedWordPhoto]
    @Query private var records: [LearnedCharacter]

    @State private var showNeedPhotoAlert = false
    @State private var deleteMarkedPath: String?
    @State private var photoPendingDelete: CapturedWordPhoto?
    @State private var showDeleteConfirm = false

    init(path: Binding<NavigationPath>, character: String) {
        self.character = character
        _path = path
        let keyword = character
        _photos = Query(
            filter: #Predicate<CapturedWordPhoto> { $0.keywordCharacter == keyword },
            sort: [SortDescriptor(\.createdAt)]
        )
        _records = Query(
            filter: #Predicate<LearnedCharacter> { $0.character == keyword }
        )
    }

    private var entry: KeywordEntry? { KeywordCatalog.shared.entry(for: character) }

    /// 待拍词是一条队列。已拍过的词出队，后面的词补上，右边始终尽量保持 3 个。
    private var pendingWords: [String] {
        let captured = Set(photos.map(\.wordPhrase))
        let related = entry?.relatedWords ?? []
        return Array(related.filter { !captured.contains($0) }.prefix(3))
    }

    var body: some View {
        let record = records.first
        ZStack {
            AppTheme.hubCyan.ignoresSafeArea()
            GeometryReader { geo in
                let scale = SnapZiCanvas.scale(for: geo.size.width)
                ZStack(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 95 * scale) {
                        HStack(alignment: .center, spacing: 28 * scale) {
                            if photos.isEmpty {
                                Text(character)
                                    .font(.system(size: 176 * scale, weight: .black))
                                    .foregroundStyle(.black)
                                    .minimumScaleFactor(0.7)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        SpeechService.shared.speak(character, screen: .hub)
                                    }
                                    .accessibilityAddTraits(.isButton)
                                    .accessibilityLabel("\(character)的读音")
                            } else {
                                Button {
                                    FeedbackSound.shared.playTap()
                                    path.append(SnapZiRoute.characterIntro(character))
                                } label: {
                                    Text(character)
                                        .font(.system(size: 116 * scale, weight: .black))
                                        .foregroundStyle(.white)
                                        .frame(width: 176 * scale, height: 176 * scale)
                                        .background(
                                            AppTheme.hubOrange,
                                            in: RoundedRectangle(cornerRadius: 40 * scale, style: .continuous)
                                        )
                                }
                                .buttonStyle(RaisedPressButtonStyle())
                                .accessibilityLabel("认识\(character)")
                            }
                            if !pendingWords.isEmpty {
                                VStack(alignment: .leading, spacing: 6 * scale) {
                                    ForEach(pendingWords, id: \.self) { word in
                                        Text(word)
                                            .font(.system(size: 32 * scale, weight: .regular))
                                            .foregroundStyle(.black)
                                    }
                                }
                            }
                        }

                        photoGrid(photos: photos, scale: scale)
                    }
                    .padding(.leading, 88 * scale)
                    .padding(.top, 69 * scale)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                    actionRail(scale: scale, record: record)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)

                    if deleteMarkedPath == nil {
                        SnapZiCircleButton(
                            assetName: "IconLibrary",
                            size: SnapZiCanvas.CornerButton.diameter * scale,
                            accessibilityTitle: "已学"
                        ) {
                            path.append(SnapZiRoute.characterLibrary)
                        }
                        .padding(.top, SnapZiCanvas.CornerButton.top * scale)
                        .padding(.trailing, SnapZiCanvas.CornerButton.edge * scale)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    }
                }
            }
            .ignoresSafeArea()
        }
        .navigationBarHidden(true)
        .alert("请先拍至少一张照片", isPresented: $showNeedPhotoAlert) {
            Button("好", role: .cancel) {
                FeedbackSound.shared.playTap()
            }
        }
        .alert("删除这张照片？", isPresented: $showDeleteConfirm) {
            Button("删除", role: .destructive) {
                FeedbackSound.shared.playTap()
                if let photoPendingDelete {
                    deletePhoto(photoPendingDelete)
                }
            }
            Button("取消", role: .cancel) {
                FeedbackSound.shared.playTap()
                photoPendingDelete = nil
            }
        } message: {
            if let photoPendingDelete {
                Text("「\(photoPendingDelete.wordPhrase)」将从本字中移除，无法恢复。")
            }
        }
        .onAppear {
            if records.isEmpty {
                _ = CharacterProgressStore.record(for: character, in: modelContext)
            }
            if ReviewPromptCenter.take() {
                path.append(SnapZiRoute.reviewOffer)
            }
        }
        .onDisappear {
            SpeechService.shared.stop(screen: .hub)
        }
    }

    /// 右侧一列：首页、拍照、练习。以拍照为中心收拢。学过是角上那颗小按钮，和这一列分开。
    private func actionRail(scale: CGFloat, record: LearnedCharacter?) -> some View {
        let round = SnapZiCanvas.SideRail.diameter * scale
        let ring = SnapZiCanvas.SideRail.ring * scale
        // 练习环比圆按钮大，空隙按边缘算，两段一样长，拍照会看起来居中。
        let gapAboveCamera = SnapZiCanvas.SideRail.gap * scale
        let gapBelowCamera = SnapZiCanvas.SideRail.gap * scale
        let cornerBottom = (SnapZiCanvas.CornerButton.top + SnapZiCanvas.CornerButton.diameter) * scale
        return VStack(spacing: 0) {
            SnapZiCircleButton(assetName: "IconHome", size: round, accessibilityTitle: "首页") {
                path = NavigationPath()
            }
            Color.clear.frame(height: gapAboveCamera)
            SnapZiCircleButton(assetName: "IconCamera", size: round, iconInset: 0.15, accessibilityTitle: "拍照") {
                path.append(SnapZiRoute.camera(character))
            }
            Color.clear.frame(height: gapBelowCamera)
            PracticeRingButton(
                segment1Done: record?.segment1Complete ?? false,
                segment2Done: record?.segment2Complete ?? false,
                segment3Done: record?.segment3Complete ?? false,
                enabled: !photos.isEmpty,
                ringDiameter: ring,
                centerDiameter: SnapZiCanvas.SideRail.center * scale
            ) {
                startPractice(record: record, photos: photos)
            }
        }
        .frame(width: ring)
        .padding(.top, cornerBottom + SnapZiCanvas.SideRail.belowCorner * scale)
        .padding(.trailing, SnapZiCanvas.SideRail.columnTrailing * scale)
    }

    @ViewBuilder
    private func photoGrid(photos: [CapturedWordPhoto], scale: CGFloat) -> some View {
        let side = 178 * scale
        let spacing = 22 * scale
        let columns = Array(repeating: GridItem(.fixed(side), spacing: spacing), count: 3)
        ScrollView {
            LazyVGrid(columns: columns, alignment: .leading, spacing: spacing) {
                ForEach(photos, id: \.persistentModelID) { photo in
                    let marked = deleteMarkedPath == photo.relativePath
                    HubPhotoTile(
                        photo: photo,
                        side: side,
                        showsDelete: marked,
                        onTap: {
                            if deleteMarkedPath != nil {
                                deleteMarkedPath = nil
                                return
                            }
                            SpeechService.shared.speak(photo.wordPhrase, screen: .hub)
                        },
                        onLongPress: {
                            FeedbackSound.shared.playTap()
                            deleteMarkedPath = photo.relativePath
                        },
                        onDelete: {
                            photoPendingDelete = photo
                            showDeleteConfirm = true
                        }
                    )
                    .zIndex(marked ? 2 : 0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(.top, deleteMarkedPath == nil ? 0 : 6)
            .background {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        deleteMarkedPath = nil
                    }
            }
        }
        .scrollClipDisabled(deleteMarkedPath != nil)
        .scrollIndicators(photos.count > 6 ? .visible : .hidden, axes: .vertical)
        .scrollIndicatorsFlash(onAppear: photos.count > 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func deletePhoto(_ photo: CapturedWordPhoto) {
        CharacterProgressStore.deletePhoto(photo, in: modelContext)
        deleteMarkedPath = nil
        photoPendingDelete = nil
        NotificationCenter.default.post(name: .snapziPhotosDidUpdate, object: character)

        let remaining = CharacterProgressStore.photos(for: character, in: modelContext)
        if remaining.isEmpty {
            let record = CharacterProgressStore.record(for: character, in: modelContext)
            record.segment1Complete = false
            record.segment2Complete = false
            record.segment3Complete = false
            ReviewSchedule.clearSchedule(record)
            try? modelContext.save()
        }
    }

    private func startPractice(record: LearnedCharacter?, photos: [CapturedWordPhoto]) {
        guard !photos.isEmpty else {
            showNeedPhotoAlert = true
            return
        }
        PracticeReplay.beginPracticeSession(path: &path)
        PracticeReplay.setLimitSpeaking(PracticeMemory.needsPractice(character))
        PracticeReplay.selectRound(character: character, photos: photos)
        let progress = record ?? CharacterProgressStore.record(for: character, in: modelContext)
        if progress.fullyMastered {
            PracticeReplay.begin(character: character)
            if PracticeMemory.bookmark(for: character)?.segment == 2 {
                PracticeReplay.setStage(2)
                path.append(SnapZiRoute.segment2(character))
            } else {
                path.append(SnapZiRoute.segment1(character))
            }
            return
        }
        PracticeReplay.cancel()
        guard let entry = PracticeRouter.nextSegmentEntry(record: progress) else { return }
        switch entry {
        case .segment1:
            path.append(SnapZiRoute.segment1(character))
        case .segment2:
            path.append(SnapZiRoute.segment2(character))
        case .segment3Intro:
            path.append(SnapZiRoute.segment3Intro(character))
        case .segment3Fixed:
            path.append(SnapZiRoute.segment3Fixed(character))
        }
    }
}

struct PhotoTile: View {
    let relativePath: String
    let label: String

    var body: some View {
        VStack(spacing: 6) {
            if let ui = PhotoStorage.load(relativePath: relativePath) {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 140, height: 120)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                RoundedRectangle(cornerRadius: 12)
                    .fill(AppTheme.card)
                    .frame(width: 140, height: 120)
            }
            if !label.isEmpty {
                Text(label)
                    .font(.caption.bold())
            }
        }
    }
}

private struct HubPhotoTile: View {
    let photo: CapturedWordPhoto
    let side: CGFloat
    let showsDelete: Bool
    var onTap: () -> Void
    var onLongPress: () -> Void
    var onDelete: () -> Void

    @State private var pressed = false
    @State private var pressStartedAt: Date?
    @State private var shakeRight = false
    @State private var shakeTask: Task<Void, Never>?

    var body: some View {
        let image = PhotoStorage.load(relativePath: photo.relativePath)
        let corner = max(18, side * 0.18)
        ZStack(alignment: .topTrailing) {
            ZStack(alignment: .bottom) {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Color.white.opacity(0.92)
                }
                Text(photo.wordPhrase)
                    .font(.system(size: side * 0.18, weight: .bold))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .foregroundStyle(.white)
                    .padding(.vertical, side * 0.06)
                    .frame(maxWidth: .infinity)
                    .background(Color.black.opacity(0.38))
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .onLongPressGesture(minimumDuration: 0.45, maximumDistance: 24, pressing: { isPressing in
                if isPressing {
                    pressStartedAt = Date()
                    pressed = true
                } else {
                    let elapsed = Date().timeIntervalSince(pressStartedAt ?? .distantPast)
                    pressStartedAt = nil
                    pressed = false
                    if elapsed < 0.4 {
                        onTap()
                    }
                }
            }, perform: {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                onLongPress()
            })

            if showsDelete {
                Button {
                    FeedbackSound.shared.playTap()
                    onDelete()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 30))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Color.red)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .offset(x: 10, y: -10)
                .accessibilityLabel("删除照片")
            }
        }
        .scaleEffect(pressed ? 0.9 : 1)
        .offset(y: pressed ? 3 : 0)
        .rotationEffect(.degrees(showsDelete ? (shakeRight ? 1.8 : -1.8) : 0))
        .animation(showsDelete ? .easeInOut(duration: 0.13) : nil, value: shakeRight)
        .animation(showsDelete ? nil : .easeOut(duration: 0.12), value: showsDelete)
        .shadow(
            color: .black.opacity(pressed ? 0.16 : 0.28),
            radius: pressed ? 2 : 7,
            x: 0,
            y: pressed ? 1 : 6
        )
        .animation(.spring(response: 0.22, dampingFraction: 0.62), value: pressed)
        .accessibilityLabel("朗读\(photo.wordPhrase)")
        .accessibilityHint("长按可以删除")
        .onAppear { syncShakeAnimation(active: showsDelete) }
        .onChange(of: showsDelete) { _, active in
            syncShakeAnimation(active: active)
        }
        .onDisappear {
            stopShakeAnimation()
        }
    }

    private func syncShakeAnimation(active: Bool) {
        stopShakeAnimation()
        guard active else {
            shakeRight = false
            return
        }
        shakeRight = false
        shakeTask = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(130))
                guard !Task.isCancelled else { return }
                shakeRight.toggle()
            }
        }
    }

    private func stopShakeAnimation() {
        shakeTask?.cancel()
        shakeTask = nil
    }
}
