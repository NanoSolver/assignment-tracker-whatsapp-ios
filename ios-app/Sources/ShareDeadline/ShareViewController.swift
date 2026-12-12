#if SWIFT_PACKAGE
import SharedStorage
#endif
import UIKit
import UniformTypeIdentifiers

@objc(ShareViewController)
final class ShareViewController: UIViewController {
    private let editor = UITextView()
    private let save = UIButton(type:.system)
    private let info = UILabel()
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        editor.font = .preferredFont(forTextStyle:.body)
        editor.backgroundColor = .secondarySystemBackground
        editor.layer.cornerRadius = 12
        info.numberOfLines = 0
        info.text = "Review the excerpt, then open Assignment Sync to import it. Nothing is sent to AI here."
        save.setTitle("Save for Assignment Sync",for:.normal)
        save.addTarget(self,action:#selector(storeText),for:.touchUpInside)
        let cancel = UIButton(type:.system)
        cancel.setTitle("Cancel",for:.normal)
        cancel.addTarget(self,action:#selector(stop),for:.touchUpInside)
        let stack = UIStackView(arrangedSubviews:[info,editor,save,cancel])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo:view.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo:view.layoutMarginsGuide.trailingAnchor),
            stack.topAnchor.constraint(equalTo:view.safeAreaLayoutGuide.topAnchor,constant:20),
            stack.bottomAnchor.constraint(equalTo:view.keyboardLayoutGuide.topAnchor,constant:-12)
        ])
        guard let item = extensionContext?.inputItems.first as? NSExtensionItem else { return }
        editor.text = item.attributedContentText?.string ?? ""
        guard let provider = item.attachments?.first(where:{ $0.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) }) else { return }
        provider.loadItem(forTypeIdentifier:UTType.plainText.identifier,options:nil) { [weak self] value,_ in
            var text = value as? String
            if let url = value as? URL, url.isFileURL, let handle = try? FileHandle(forReadingFrom:url) {
                defer { try? handle.close() }
                if let bytes = try? handle.read(upToCount:2_000_001), bytes.count <= 2_000_000 { text = String(data:bytes,encoding:.utf8) }
            }
            if let bytes = value as? Data { text = String(data:bytes,encoding:.utf8) }
            guard let text else { return }
            Task { @MainActor in
                self?.editor.text = String(text.suffix(20000))
                if text.count > 20000 { self?.info.text = "Only the last 20,000 characters are shown. Review before saving." }
            }
        }
    }
    @objc private func stop() { extensionContext?.cancelRequest(withError:CocoaError(.userCancelled)) }
    @objc private func storeText() {
        guard let value = editor.text?.trimmingCharacters(in:.whitespacesAndNewlines), !value.isEmpty, value.count <= 20000 else {
            info.text = "Enter between 1 and 20,000 characters."; return
        }
        guard let dir = SharedStorage.folder else {
            info.text = "Shared storage unavailable. Copy the text into Assignment Sync instead."; return
        }
        do {
            try Data(value.utf8).write(to:dir.appendingPathComponent("inbox-\(UUID().uuidString).txt"),options:[.atomic,.completeFileProtection])
            extensionContext?.completeRequest(returningItems:nil)
        } catch { info.text = error.localizedDescription }
    }
}
