// SPDX-License-Identifier: GPL-3.0-only
// RespringViewController.swift — Respring v1.4
//
// Harness WKWebView cho kỹ thuật NeoSpring (WebKit GPU process respring).
//
// Nguồn và credit:
// - Kỹ thuật gốc (WebKit GPU process respring): @neonmodder123
// - Swift implementation: @skadz108
// - Dự án NeoSpring: @rooootdev — https://github.com/rooootdev/neospring
// - Bản thích ứng tham chiếu (cấu trúc harness, chờ view có kích thước thật
//   rồi mới start): GestaltX, file GestaltX/NeoSpringView.swift, GPL-3.0 —
//   https://github.com/huamidev/GestaltX (xem THIRD_PARTY_NOTICES.md).
//
// Payload HTML/JS thật của NeoSpring (định nghĩa window.startNeoSpring() /
// window.stopNeoSpring()) nằm trong file bundle `NeoSpringPayload.html` —
// file này KHÔNG chứa payload gây crash.
//
// V1.3 — QUAY LẠI CÒ TRIGGER ĐÃ CHỨNG MINH CHẠY ĐƯỢC (v1.0/v1.1):
// v1.2 cho payload tự chạy trong lúc parse đã HỎNG — mở app chỉ đen thui,
// không respring. Nguyên nhân: startNeoSpring() chờ 2 nhịp
// requestAnimationFrame mới nạp iframe, mà rAF chỉ tick khi trang đã được
// vẽ lên màn hình thật; gọi trong lúc parse (trang chưa vẽ lần nào) thì
// rAF không tick, iframe không bao giờ nạp, không có gì xảy ra. Bài học:
// KHÔNG tự chạy trong lúc parse — phải chờ trang load xong VÀ view đã hiện
// (window != nil, bounds > 0) rồi mới gọi, đúng như GestaltX.
//
// V1.4 — TỐI ƯU TỐC ĐỘ (chỉ sửa phía Swift, KHÔNG động vào payload):
// - Pre-warm WKWebView: AppDelegate tạo web view và nạp HTML TRƯỚC khi
//   window hiện lên, thay vì chờ tới viewDidLoad. Tiến trình WebContent
//   khởi động và trang parse song song với lúc app dựng window, thay vì
//   nối tiếp sau đó — tới lúc viewDidAppear thì trang thường đã load xong,
//   startNeoSpring bấm cò ngay thay vì phải chờ didFinish.
// - Web view opaque (nền đen sẵn): khỏi tốn một lượt compositing alpha.
// - Bỏ setNeedsLayout/layoutIfNeeded/CATransaction.flush trong startIfReady:
//   viewDidAppear đã đảm bảo frame đầu tiên được present, flush là thừa.
// - Payload HTML đọc 1 lần duy nhất (static let).
// Cò trigger giữ nguyên như v1.3 (đã chứng minh chạy được): chờ trang load
// xong VÀ view đã hiện, window != nil, bounds > 0, rồi 1 lần
// evaluateJavaScript duy nhất. Không SwiftUI, không delay, không animation.

import UIKit
import WebKit

final class RespringViewController: UIViewController, WKNavigationDelegate {
    private var webView: WKWebView!
    private var loadStarted = false
    private var pageLoaded = false
    private var viewAppeared = false
    private var startRequested = false

    /// Tạo web view đã cấu hình, chưa nạp trang. AppDelegate gọi hàm này
    /// TRƯỚC khi window hiện lên để pre-warm tiến trình WebContent.
    static func makeWebView() -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        // Non-persistent: không để lại dữ liệu web sau lần chạy (theo GestaltX).
        configuration.websiteDataStore = .nonPersistent()

        let webView = WKWebView(frame: UIScreen.main.bounds, configuration: configuration)
        webView.isOpaque = true
        webView.backgroundColor = .black
        webView.scrollView.backgroundColor = .black
        webView.scrollView.isScrollEnabled = false
        webView.allowsLinkPreview = false
        return webView
    }

    init(webView: WKWebView) {
        self.webView = webView
        super.init(nibName: nil, bundle: nil)
        // Gán delegate TRƯỚC khi nạp trang để không lỡ didFinish.
        webView.navigationDelegate = self
        loadPayload()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        webView.frame = view.bounds
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(webView)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        viewAppeared = true
        startIfReady()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        startIfReady()
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        pageLoaded = true
        startIfReady()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        // Trang local gần như không lỗi; thử load lại 1 lần.
        if !startRequested {
            loadStarted = false
            loadPayload()
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if !startRequested {
            loadStarted = false
            loadPayload()
        }
    }

    // MARK: - Start

    /// Trang coi như sẵn sàng khi didFinish đã về, hoặc khi lượt load đã
    /// chạy xong mà không thấy isLoading nữa (phòng trường hợp didFinish
    /// lỡ nhịp — không bao giờ được kẹt ở màn đen vì chờ một callback).
    private var pageReady: Bool {
        pageLoaded || (loadStarted && !webView.isLoading)
    }

    private func startIfReady() {
        guard pageReady, viewAppeared, !startRequested,
              let webView, webView.window != nil,
              webView.bounds.width > 0, webView.bounds.height > 0 else { return }
        startRequested = true
        // 1 lần evaluateJavaScript duy nhất: kiểm tra + start trong cùng 1 lượt.
        // viewDidAppear đã đảm bảo frame đầu tiên được present nên không cần
        // layoutIfNeeded/CATransaction.flush thêm nữa.
        webView.evaluateJavaScript(
            "typeof window.startNeoSpring === 'function' ? (window.startNeoSpring(), 'started') : 'missing'"
        ) { _, _ in
            // Không có callback thành công: nếu chạy đúng thì SpringBoard đã
            // restart rồi. Nếu không, app cứ đen — mở lại là thử lại.
        }
    }

    // MARK: - Payload

    private func loadPayload() {
        guard !loadStarted else { return }
        loadStarted = true
        webView.loadHTMLString(Self.payloadHTML, baseURL: nil)
    }

    private static let payloadHTML: String = {
        if let url = Bundle.main.url(forResource: "NeoSpringPayload", withExtension: "html"),
           let html = try? String(contentsOf: url, encoding: .utf8),
           !html.isEmpty {
            return html
        }
        return "<!DOCTYPE html><html><body style='background:#000'></body></html>"
    }()
}
