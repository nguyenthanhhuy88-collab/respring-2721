// SPDX-License-Identifier: GPL-3.0-only
// AppDelegate.swift — Respring v1.4: entry point UIKit, KHÔNG SwiftUI.
//
// Bấm icon là respring luôn: không SwiftUI, không scene, không màn hình chờ,
// không nút, không chữ.
//
// V1.4 — PRE-WARM: tạo WKWebView và nạp payload HTML TRƯỚC khi window hiện
// lên (trong didFinishLaunching, trước makeKeyAndVisible). Tiến trình
// WebContent khởi động và trang parse song song với lúc app dựng window,
// thay vì nối tiếp sau đó — tới lúc view hiện thì trang thường đã load xong
// và cò startNeoSpring bấm ngay. AppDelegate tạo UIWindow đen +
// RespringViewController làm root; view controller nhận web view đã
// pre-warm và chạy payload ngay khi trang load xong VÀ view đã hiện lên.

import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Pre-warm: tạo web view + nạp HTML trước khi dựng window.
        // RespringViewController.init gán navigationDelegate rồi nạp trang
        // ngay, nên didFinish không bao giờ lỡ nhịp.
        let rootViewController = RespringViewController(webView: RespringViewController.makeWebView())
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.backgroundColor = .black
        window.rootViewController = rootViewController
        window.makeKeyAndVisible()
        self.window = window
        return true
    }
}
