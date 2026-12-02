import SwiftUI
import SwiftData

struct RootNavigationView: View {
    @State private var path = NavigationPath()
    @Environment(CaptureFlowStore.self) private var captureStore
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        NavigationStack(path: $path) {
            HomePageView(path: $path)
                .navigationDestination(for: SnapZiRoute.self) { route in
                    switch route {
                    case .keywordPick:
                        KeywordSelectionView(path: $path)
                    case let .characterHub(char):
                        CharacterHubView(path: $path, character: char)
                    case let .characterIntro(char):
                        CharacterIntroView(path: $path, character: char)
                    case let .camera(char):
                        CameraLandscapeView(path: $path, character: char)
                    case let .photoConfirm(char):
                        PhotoConfirmPageView(path: $path, character: char)
                    case let .photoWordLink(char):
                        PhotoWordLinkView(path: $path, character: char)
                    case let .segment1(char):
                        Segment1PracticeFlowLoader(path: $path, character: char)
                            .id("\(PracticeReplay.viewInstanceID)-s1")
                    case let .segment2(char):
                        Segment2PracticeFlowLoader(path: $path, character: char)
                            .id("\(PracticeReplay.viewInstanceID)-s2")
                    case let .segment3Intro(char):
                        Segment3IntroView(path: $path, character: char)
                            .id("\(PracticeReplay.viewInstanceID)-s3intro")
                    case let .segment3Fixed(char):
                        Segment3FixedWritingView(path: $path, character: char)
                            .id("\(PracticeReplay.viewInstanceID)-s3fixed")
                    case let .segmentCelebration(char, segment):
                        SegmentCelebrationView(path: $path, character: char, finishedSegment: segment)
                    case .characterLibrary:
                        CharacterLibraryView(path: $path)
                    case .photoLibrary:
                        PhotoLibraryView(path: $path)
                    case .reviewOffer:
                        ReviewOfferView(path: $path)
                    case let .reviewNotYet(date):
                        ReviewNotYetView(path: $path, earliest: date)
                    case let .reviewSession(isEarly):
                        ReviewSessionView(path: $path, isEarly: isEarly)
                    }
                }
        }
        .environment(captureStore)
        .task {
            await SnapZiPermissions.warmUpOnLaunch()
        }
        .onAppear {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-snapziPreviewPhotos") {
                PreviewPhotoSeed.seedDoorFamilyIfNeeded(in: modelContext)
                if path.isEmpty {
                    path.append(SnapZiRoute.characterHub("门"))
                }
            }
            #endif
        }
    }
}
