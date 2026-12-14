import SwiftUI
import WebKit

/// Decks and designed surfaces in a Mac window: the phone page, served to this Mac only over loopback, signed in
/// as "This Mac". Keys press commands as a phone's do, and the window follows the app in front the same way.
struct DeckWindow: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @State private var address: (url: URL, token: String)?
    @State private var problem: String?

    var body: some View {
        Group {
            if !model.prefs.surfaceServerOn {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Decks in a window").font(p.ui(16, .semibold)).foregroundStyle(p.text)
                    Muted("This window shows your decks and surfaces as a phone does. It uses the same page, served to this Mac only, so phones and tablets need to be on.", size: 13)
                    Button("Turn on phones and tablets") { model.prefs.surfaceServerOn = true }.buttonStyle(.pbPrimary)
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else if let address {
                SurfacePage(url: address.url, token: address.token)
            } else {
                VStack(spacing: 12) {
                    if let problem { Text(problem).font(p.ui(13)).foregroundStyle(p.error) } else { ProgressView() }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(p.background)
        .task(id: model.surfaceURL) { load() }
    }

    func load() {
        guard model.prefs.surfaceServerOn, model.surfaceURL != nil else { address = nil; return }
        do { address = try model.deckWindowAddress(); problem = nil } catch { address = nil; problem = error.localizedDescription }
    }
}

/// The phone page in a web view, with its token put in place before the page's own script reads it.
struct SurfacePage: NSViewRepresentable {
    let url: URL
    let token: String

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let js = "localStorage.setItem('sf.token', \(Self.quoted(token))); localStorage.setItem('sf.deviceName', 'This Mac');"
        config.userContentController.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let view = WKWebView(frame: .zero, configuration: config)
        view.setValue(false, forKey: "drawsBackground")
        view.load(URLRequest(url: url))
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        if view.url?.host != url.host || view.url?.port != url.port { view.load(URLRequest(url: url)) }
    }

    /// A JavaScript string literal.
    static func quoted(_ s: String) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: [s])) ?? Data("[\"\"]".utf8)
        return String(String(decoding: data, as: UTF8.self).dropFirst().dropLast())
    }
}
