#if DEBUG
import AppKit
import SwiftUI

/// 화면 확인용: 패널 화면들을 ImageRenderer 로 그려 PNG 로 저장하고 앱을 끝낸다.
/// 화면이 꺼져 있거나 잠겨 있어도 된다. 글 입력칸 같은 AppKit 부분은 비어 보일 수 있다.
@MainActor
enum DebugSnapshots {
    static func run(model: NotchViewModel, slack: SlackWatcher, to folder: URL) async {
        RiseIn.instant = true
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let prefix = AppLanguage.code
        func wait() async { try? await Task.sleep(for: .milliseconds(400)) }
        await wait()

        model.expand()
        for tab in [NotchTab.home, .shelf, .memo, .timer, .notices] {
            model.select(tab)
            await wait()
            save(panel(model), "\(prefix)-tab-\(tab.rawValue)", to: folder)
        }
        model.select(.home)
        model.openCalendar()
        await wait()
        save(panel(model), "\(prefix)-calendar", to: folder)
        model.isAddingEvent = true
        await wait()
        save(panel(model), "\(prefix)-calendar-add", to: folder)
        model.isAddingEvent = false
        model.collapse()
        model.expand()
        for page in [NotchViewModel.SettingsPage.main, .apps, .more] {
            model.openSettings(page)
            await wait()
            save(panel(model), "\(prefix)-settings-\(page)", to: folder)
        }
        model.collapse()

        // 손 흔드는 고양이: 눈 뜨기 → 앞발 올라오기 → 흔들기(왼쪽 · 오른쪽)
        let poses = [CatPose.sleeping, CatPose(eyes: 0.5, rise: 50, angle: 0), .waving,
                     CatPose(eyes: 1, rise: 0, angle: -12), CatPose(eyes: 1, rise: 0, angle: 10)]
        save(HStack(spacing: 16) { ForEach(poses.indices, id: \.self) { CatCanvas(pose: poses[$0], size: 168) } }
            .padding(16).background(Theme.panel), "cat-poses", to: folder)

        // 처음 설정 마법사 6단계
        let wasDone = Onboarding.isDone
        let flow = OnboardingFlow()
        model.startOnboarding(flow)
        for step in OnboardingStep.allCases {
            await wait()
            if step == .hello { try? await Task.sleep(for: .seconds(2.5)) }
            save(panel(model), "\(prefix)-setup-\(step.rawValue)-\(step)", to: folder)
            if step == .notices {
                flow.waitingForDiskAccess = true
                await wait()
                save(panel(model), "\(prefix)-setup-\(step.rawValue)-notices-waiting", to: folder)
            }
            if step == .login { flow.launchAtLogin = LoginItem.isEnabled }
            flow.next()
        }
        model.finishOnboarding()
        if !wasDone { UserDefaults.standard.removeObject(forKey: Onboarding.doneKey) }

        // 접힌 노치: 메신저 알림 · 타이머 끝
        slack.debugShow(SlackMessage(
            id: 1, sender: "Mina", text: "Uploaded the slides, please take a look", date: Date(),
            bundleID: "com.kakao.KakaoTalkMac", body: "Uploaded the slides, please take a look"
        ))
        await wait()
        save(root(model), "\(prefix)-collapsed-notice", to: folder)
        NSApp.terminate(nil)
    }

    private static func panel(_ model: NotchViewModel) -> some View {
        ExpandedPanelView(model: model)
            .frame(width: Metrics.expandedWidth, height: model.panelHeight, alignment: .top)
            .background(Theme.panel)
            .environment(\.colorScheme, .dark)
            .environment(\.locale, AppLanguage.locale)
    }

    private static func root(_ model: NotchViewModel) -> some View {
        NotchRootView(model: model)
            .frame(width: Metrics.windowWidth, height: 160, alignment: .top)
            .background(Color(white: 0.35))
    }

    private static func save(_ view: some View, _ name: String, to folder: URL) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: folder.appendingPathComponent(name + ".png"))
    }
}
#endif
