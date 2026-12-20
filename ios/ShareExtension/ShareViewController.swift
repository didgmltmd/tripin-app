// 트리핀 공유 확장: 인스타(또는 사파리)에서 공유 → 트리핀을 누르면 받은 주소·글을 tripin://save?url=… 로 앱에 넘긴다.
// 앱이 열리면 /save 화면이 서버에 저장한다(DM을 보내지 않아도 됨). 확장은 아무것도 저장하지 않고 화면도 그리지 않는다.
// 확장에서는 UIApplication.shared를 쓸 수 없어 응답자 사슬에서 UIApplication을 찾아 open(_:options:completionHandler:)을 부른다.
import UIKit
import UniformTypeIdentifiers

// 이름에 @objc(...)를 붙이지 않는다: Info.plist가 $(PRODUCT_MODULE_NAME).ShareViewController(모듈 이름 붙은 클래스)로 찾는다.
final class ShareViewController: UIViewController {
  private var handled = false

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .clear
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    guard !handled else { return }
    handled = true
    Task { @MainActor in
      let text = await sharedText()
      if let text, let url = Self.appURL(for: text) { openApp(url) }
      extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
  }

  /// tripin://save?url=<글>(2,000자까지)
  static func appURL(for text: String) -> URL? {
    var c = URLComponents()
    c.scheme = "tripin"
    c.host = "save"
    c.queryItems = [URLQueryItem(name: "url", value: String(text.prefix(2000)))]
    return c.url
  }

  /// 받은 것 가운데 첫 주소(없으면 첫 글)
  private func sharedText() async -> String? {
    let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
    var fallback: String?
    for item in items {
      for p in item.attachments ?? [] {
        if p.hasItemConformingToTypeIdentifier(UTType.url.identifier),
           let v = try? await p.loadItem(forTypeIdentifier: UTType.url.identifier) {
          if let u = v as? URL { return u.absoluteString }
          if let s = v as? String { return s }
        }
        if fallback == nil, p.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
           let v = try? await p.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String {
          fallback = v
        }
      }
      if fallback == nil, let t = item.attributedContentText?.string, !t.isEmpty { fallback = t }
    }
    return fallback
  }

  private func openApp(_ url: URL) {
    typealias OpenFn = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, AnyObject?) -> Void
    let sel = NSSelectorFromString("openURL:options:completionHandler:")
    var r: UIResponder? = self
    while let cur = r {
      if let app = cur as? UIApplication, app.responds(to: sel) {
        let fn = unsafeBitCast(app.method(for: sel), to: OpenFn.self)
        fn(app, sel, url as NSURL, NSDictionary(), nil)
        return
      }
      r = cur.next
    }
  }
}
