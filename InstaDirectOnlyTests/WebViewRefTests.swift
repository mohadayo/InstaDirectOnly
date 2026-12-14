import XCTest
import WebKit
@testable import InstaDirectOnly

/// `WebViewRef` の単体テスト。
///
/// `WebViewRef` は `WKWebView` と `Coordinator` を `weak` で保持するだけの
/// 軽量な参照キャリアだが、以下の 2 点が挙動として重要なので回帰テストで固定する:
///
/// 1. 初期化直後は両プロパティが `nil`（呼び出し側が「まだ用意されていない」状態を
///    安全に扱える）
/// 2. `webView` プロパティが `weak` 参照であること（`WKWebView` の解放後に自動で
///    `nil` に戻る）。強参照になってしまうと `UIViewRepresentable` の解体後も
///    `WKWebView` が生存し続け、リソースリーク（Web Content Process の常駐、
///    メモリ・CPU の解放遅延）につながる。
final class WebViewRefTests: XCTestCase {

    func test_defaultInit_hasNilWebView() {
        let ref = WebViewRef()
        XCTAssertNil(ref.webView, "初期化直後の webView は nil であるべき")
    }

    func test_defaultInit_hasNilCoordinator() {
        let ref = WebViewRef()
        XCTAssertNil(ref.coordinator, "初期化直後の coordinator は nil であるべき")
    }

    func test_canAssignAndReadWebView() {
        let ref = WebViewRef()
        // `autoreleasepool` の外で保持することで、代入→即読み出しの生存性を担保する。
        let webView = WKWebView()
        ref.webView = webView
        XCTAssertNotNil(ref.webView)
        XCTAssertTrue(ref.webView === webView, "同一インスタンスが読み出せるはず")
    }

    /// `webView` が `weak` 参照であることを確認する。
    /// `autoreleasepool` で `WKWebView` の強参照を局所化し、pool を抜けた
    /// タイミングで解放されたときに `ref.webView` が自動で `nil` に戻ることを検証する。
    func test_webView_isWeakReference() {
        let ref = WebViewRef()

        autoreleasepool {
            let webView = WKWebView()
            ref.webView = webView
            XCTAssertNotNil(ref.webView, "代入直後は生存しているはず")
        }

        XCTAssertNil(
            ref.webView,
            "autoreleasepool を抜けた後は weak 参照により nil に戻るはず"
        )
    }

    func test_canAssignAndReadCoordinator() {
        // `coordinator` も `webView` と同様に代入直後に同一インスタンスとして
        // 読み出せる契約を固定する。`webView` 側の
        // `test_canAssignAndReadWebView` と対称な回帰テスト。
        let ref = WebViewRef()
        let coordinator = makeCoordinator()
        ref.coordinator = coordinator
        XCTAssertNotNil(ref.coordinator)
        XCTAssertTrue(
            ref.coordinator === coordinator,
            "同一 Coordinator インスタンスが読み出せるはず"
        )
    }

    /// `coordinator` が `weak` 参照であることを確認する。
    /// `WebViewRef` は `WKWebView` と `Coordinator` を両方 `weak` で保持する契約だが、
    /// 既存テストは `webView` 側しか回帰していなかった。`weak var coordinator` を
    /// 誤って strong 参照 (`var coordinator`) に書き換えた場合、
    /// `Coordinator` が内部に保持する `parent: InstagramWebView` ごと寿命が延び、
    /// UIViewRepresentable の解体後も残り続けるリソースリーク（Web Content Process・
    /// KVO observation・progress observation 等の解放遅延）を生む。
    /// `autoreleasepool` の内側で `Coordinator` を生成・代入し、pool を抜けた
    /// あとに `ref.coordinator` が自動で `nil` に戻ることで weak 契約を固定する。
    func test_coordinator_isWeakReference() {
        let ref = WebViewRef()

        autoreleasepool {
            let coordinator = makeCoordinator()
            ref.coordinator = coordinator
            XCTAssertNotNil(ref.coordinator, "代入直後は生存しているはず")
        }

        XCTAssertNil(
            ref.coordinator,
            "autoreleasepool を抜けた後は weak 参照により nil に戻るはず"
        )
    }

    // MARK: - Helper

    /// 最小構成の `InstagramWebView.Coordinator` を生成するテストヘルパー。
    ///
    /// `Coordinator` は `InstagramWebView` を強く保持するため、インスタンス化には
    /// `InstagramWebView` の `@Binding` 群が必要になる。`InstagramWebViewURLPolicyTests`
    /// 側の `makeCoordinatorForReset` と同じく `.constant(...)` で埋めることで、
    /// SwiftUI の View 階層外・ネットワーク・WKWebView 実体なしに Coordinator を
    /// 作れる。`WebViewRef` の weak 契約検証にだけ使う最小ヘルパー。
    private func makeCoordinator() -> InstagramWebView.Coordinator {
        let view = InstagramWebView(
            isLoading: .constant(false),
            webViewRef: .constant(nil),
            loadError: .constant(nil),
            loadProgress: .constant(0.0)
        )
        return view.makeCoordinator()
    }
}
