import UIKit
import SwiftUI

class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    @MainActor
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }

        window = UIWindow(windowScene: windowScene)
        // 诊断日志：启动时先核对上次是否正常结束，再写本次运行环境。
        Diagnostics.start()
        window?.rootViewController = UIHostingController(rootView: RootView().environmentObject(AppState()))
        window?.makeKeyAndVisible()
    }
}
