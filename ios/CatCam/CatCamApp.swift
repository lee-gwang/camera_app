import SwiftUI

@main
struct CatCamApp: App {
    @StateObject private var store = AppStore.shared

    init() {
        // GoogleService-Info.plist가 있으면 외부망(Firestore) 시그널링을 켠다.
        CloudSignaling.configureIfPossible()
        UsageLog.ensureSignedIn()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                // 카메라 폰 QR을 아이폰 기본 카메라로 찍으면 catcam://pair?... 로 앱이 열린다.
                .onOpenURL { store.handlePairingLink($0) }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        switch store.role {
        case .unset: RoleSelectView()
        case .camera: CameraModeView()
        case .viewer: ViewerView()
        }
    }
}

/// 처음 실행 시: 이 기기를 카메라(공기계)로 쓸지, 뷰어(내 폰)로 쓸지.
struct RoleSelectView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("냥캠 🧀").font(.largeTitle.bold())
            Text("이 기기를 어떻게 쓸까요?")
            roleCard("📷 카메라로 쓰기", "집에 두는 공기계. 반려동물을 촬영해요.") { store.role = .camera }
            roleCard("📱 보는 폰으로 쓰기", "밖에서 카메라 영상을 봐요.") { store.role = .viewer }
        }
        .padding(24)
        .frame(maxHeight: .infinity)
    }

    private func roleCard(_ title: String, _ desc: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(desc).font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}
