import SpriteKit
import SwiftUI

@main
struct RulyApp: App {
    @StateObject private var menus = MenuState()
    var body: some Scene {
        WindowGroup {
            ZStack {
                GameView(menus: menus)
                    .accessibilityHidden(menus.page != .playing)
                MenuOverlay(state: menus)
            }
                .ignoresSafeArea()
                .statusBarHidden()
                .persistentSystemOverlays(.hidden)
                .defersSystemGestures(on: .all)
                .preferredColorScheme(.dark)
        }
    }
}

struct GameView: UIViewControllerRepresentable {
    let menus: MenuState
    func makeUIViewController(context: Context) -> GameViewController {
        let controller = GameViewController()
        controller.scene.menus = menus
        menus.scene = controller.scene
        return controller
    }
    func updateUIViewController(_ controller: GameViewController, context: Context) {}
}

final class GameViewController: UIViewController {
    let scene = GameScene()
    /// Hides the empty game view until the first real frame is ready.
    private let cover = UIView()

    override func loadView() { view = SKView() }

    override func viewDidLoad() {
        super.viewDidLoad()
        let v = view as! SKView
        v.preferredFramesPerSecond = 120
        v.ignoresSiblingOrder = true
        v.backgroundColor = Palette.navy
        cover.backgroundColor = Palette.navy
        cover.isUserInteractionEnabled = false
        v.addSubview(cover)
        scene.onFirstFrames = { [cover] in
            UIView.animate(withDuration: 0.2, animations: { cover.alpha = 0 }, completion: { _ in cover.removeFromSuperview() })
        }
        NotificationCenter.default.addObserver(self, selector: #selector(leaving),
                                               name: UIApplication.willResignActiveNotification, object: nil)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let v = view as! SKView
        guard v.bounds.width > 0, v.bounds.height > 0 else { return }
        cover.frame = v.bounds
        scene.layout(size: v.bounds.size, insets: view.window?.safeAreaInsets ?? view.safeAreaInsets)
        if v.scene == nil { v.presentScene(scene) }
    }

    @objc private func leaving() { scene.pauseGame() }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
}
