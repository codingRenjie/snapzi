import SwiftUI
import SwiftData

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
                let topInset = max(geo.safeAreaInsets.top, 20)
                let trailingInset = max(geo.safeAreaInsets.trailing, 28)
                ZStack(alignment: .topTrailing) {
                    HStack(spacing: 0) {
                        VStack(alignment: .leading, spacing: 24) {
                            HStack(alignment: .center, spacing: 28) {
                                Text(character)
                                    .font(.system(size: 168, weight: .black))
                                    .foregroundStyle(.black)
                                    .minimumScaleFactor(0.7)
                                if !pendingWords.isEmpty {
                                    VStack(alignment: .leading, spacing: 10) {
                                        ForEach(pendingWords, id: \.self) { word in
                                            Text(word)
                                                .font(.system(size: 26, weight: .regular))
                                                .foregroundStyle(.black)
                                        }
                                    }
                                }
                            }

                            photoGrid(photos: photos)
                                .layoutPriority(1)
                        }
                        .padding(.leading, max(geo.safeAreaInsets.leading, 48))
                        .padding(.top, topInset + 8)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                        actionRail(record: record)
                            .frame(width: 188)
                            .padding(.trailing, trailingInset)
                    }

                    SnapZiCircleButton(
                        systemName: "face.smiling",
                        size: 72,
                        color: AppTheme.hubOrange,
                        raised: true,
                        iconScale: 0.46,
                        accessibilityTitle: "徽章"
                    ) {
                        path.append(SnapZiRoute.characterLibrary)
                    }
                    .padding(.top, topInset + 6)
                    .padding(.trailing, trailingInset + 8)
                }
            }
            .ignoresSafeArea()
        }
        .navigationBarHidden(true)
        .alert("请先拍至少一张照片", isPresented: $showNeedPhotoAlert) {
            Button("好", role: .cancel) {}
        }
        .alert("删除这张照片？", isPresented: $showDeleteConfirm) {
            Button("删除", role: .destructive) {
                if let photoPendingDelete {
                    deletePhoto(photoPendingDelete)
                }
            }
            Button("取消", role: .cancel) {
                photoPendingDelete = nil
            }
        } message: {
            if let photoPendingDelete {
                Text("「\(photoPendingDelete.wordPhrase)」将从本字和照片库中移除，无法恢复。")
            }
        }
        .onAppear {
            if records.isEmpty {
                _ = CharacterProgressStore.record(for: character, in: modelContext)
            }
        }
    }

    /// 右侧功能列只有返回、拍照、练习。三颗垂直居中，边距相等，拍照最大。
    private func actionRail(record: LearnedCharacter?) -> some View {
        VStack(spacing: 32) {
            SnapZiCircleButton(
                systemName: "arrow.left",
                size: 78,
                color: AppTheme.hubOrange,
                raised: true,
                iconScale: 0.42,
                accessibilityTitle: "返回"
            ) {
                path.removeLast()
            }

            SnapZiCircleButton(
                systemName: "camera.fill",
                size: 132,
                color: AppTheme.hubOrange,
                raised: true,
                iconScale: 0.44,
                accessibilityTitle: "拍照"
            ) {
                path.append(SnapZiRoute.camera(character))
            }

            PracticeRingButton(
                segment1Done: record?.segment1Complete ?? false,
                segment2Done: record?.segment2Complete ?? false,
                segment3Done: record?.segment3Complete ?? false,
                enabled: !photos.isEmpty
            ) {
                startPractice(record: record, photos: photos)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    @ViewBuilder
    private func photoGrid(photos: [CapturedWordPhoto]) -> some View {
        GeometryReader { proxy in
            let spacing: CGFloat = 22
            let bottomSlack: CGFloat = 16
            let widthTile = (proxy.size.width - spacing * 2) / 3
            let heightTile = (proxy.size.height - spacing - bottomSlack) / 2
            let tile = max(120, min(widthTile, heightTile))
            let columns = Array(repeating: GridItem(.fixed(tile), spacing: spacing), count: 3)
            ScrollView {
                LazyVGrid(columns: columns, alignment: .leading, spacing: spacing) {
                    ForEach(photos, id: \.persistentModelID) { photo in
                        HubPhotoTile(
                            photo: photo,
                            side: tile,
                            showsDelete: deleteMarkedPath == photo.relativePath,
                            onLongPress: {
                                deleteMarkedPath = photo.relativePath
                            },
                            onDelete: {
                                photoPendingDelete = photo
                                showDeleteConfirm = true
                            }
                        )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(photos.count > 6 ? .visible : .hidden, axes: .vertical)
            .scrollIndicatorsFlash(onAppear: photos.count > 6)
            .onTapGesture {
                deleteMarkedPath = nil
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.bottom, 28)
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
            try? modelContext.save()
        }
    }

    private func startPractice(record: LearnedCharacter?, photos: [CapturedWordPhoto]) {
        guard !photos.isEmpty else {
            showNeedPhotoAlert = true
            return
        }
        let progress = record ?? CharacterProgressStore.record(for: character, in: modelContext)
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
        case .segment3Free:
            path.append(SnapZiRoute.segment3Free(character))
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
    var onLongPress: () -> Void
    var onDelete: () -> Void

    var body: some View {
        let image = PhotoStorage.load(relativePath: photo.relativePath)
        let corner = max(18, side * 0.12)
        ZStack(alignment: .topTrailing) {
            ZStack {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                    Text(photo.wordPhrase)
                        .font(.system(size: side * 0.16, weight: .bold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
                } else {
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .fill(Color.white.opacity(0.92))
                    Text(photo.wordPhrase)
                        .font(.system(size: side * 0.16, weight: .bold))
                        .foregroundStyle(.black.opacity(0.82))
                }
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .shadow(color: .black.opacity(0.16), radius: 6, y: 3)
            .contentShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .onLongPressGesture(minimumDuration: 0.45) {
                onLongPress()
            }

            if showsDelete {
                Button(action: onDelete) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Color.red)
                        .shadow(radius: 2)
                }
                .buttonStyle(.plain)
                .offset(x: 8, y: -8)
                .accessibilityLabel("删除照片")
            }
        }
    }
}
