import Foundation
import UIKit
import WebKit
import Capacitor
import UserNotifications

/// ThumbBridgePlugin — iOS counterpart of the Android shell's native surface
/// for ThumbLog (MainActivity.java): `BillingBridge` (Play Billing) +
/// `AndroidBridge` (care-reminder alarms, notification permission, the
/// app-private photo store, camera capture, blob-download export shim).
/// A document-start user script defines both objects with the exact
/// JS-facing names/signatures the shipped web core already calls, so the
/// core runs unchanged apart from the approved iOS cuts (promo-code entry
/// removed; store wording).
///
/// Synchronous-return methods on Android (BillingBridge.getState,
/// AndroidBridge.notifStatus / savePhoto / photoData / allPhotos) cannot be
/// synchronous through the Capacitor promise bridge, so the shim serves
/// them from JS-side caches/mirrors that native seeds at document start and
/// refreshes on every state change — the same mirror pattern as the
/// Vialera/HeartFund ports. The photo mirror holds raw base64 per photo id
/// (the Android `allPhotos` shape); the native store is JPEG files in
/// Documents/photos, exactly like the Android app-private photos dir.
@objc(ThumbBridgePlugin)
public class ThumbBridgePlugin: CAPPlugin, CAPBridgedPlugin,
    UNUserNotificationCenterDelegate, UIImagePickerControllerDelegate,
    UINavigationControllerDelegate {

    public let identifier = "ThumbBridgePlugin"
    public let jsName = "ThumbBridge"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "billingBuy", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "billingRestore", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "billingRefresh", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "scheduleAlarm", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "cancelAlarm", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "requestNotifs", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "syncNotifStatus", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "pvSaveFile", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "pvDeleteFile", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "saveBlob", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "saveTextFile", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "takePhoto", returnType: CAPPluginReturnPromise)
    ]

    // MARK: - JS shim (document start)

    private static let shimJS = #"""
(function(){
  if (window.BillingBridge) return;
  function plugin(){ return window.Capacitor && window.Capacitor.Plugins && window.Capacitor.Plugins.ThumbBridge; }
  function callNative(name, opts){ var p = plugin(); if (p && p[name]) { try { var r = p[name](opts || {}); if (r && r.catch) r.catch(function(){}); } catch(e){} } }
  window.__tlBillingState = '';
  window.__tlNotifStatus = 'granted';
  window.__tlPhotos = {};
  window.__tlSeed = function(map){ if (map) { for (var k in map) window.__tlPhotos[k] = map[k]; } };
  window.__tlSeedOne = function(id, b64){ if (id) { if (b64) window.__tlPhotos[id] = b64; else delete window.__tlPhotos[id]; } };
  window.BillingBridge = {
    getState: function(){ callNative('billingRefresh', {}); return window.__tlBillingState || ''; },
    refresh: function(){ callNative('billingRefresh', {}); },
    buy: function(){ callNative('billingBuy', {}); },
    restore: function(){ callNative('billingRestore', {}); }
  };
  window.AndroidBridge = {
    setBackState: function(consumed){ window.__tlBack = consumed; },
    scheduleAlarm: function(id, delayMs, title, body){ callNative('scheduleAlarm', {id: id, delayMs: delayMs, title: title || '', body: body || ''}); },
    cancelAlarm: function(id){ callNative('cancelAlarm', {id: id}); },
    notifStatus: function(){ callNative('syncNotifStatus', {}); return window.__tlNotifStatus || 'granted'; },
    requestNotifs: function(){ callNative('requestNotifs', {}); },
    savePhoto: function(b64){ var id = 'p' + Date.now() + Math.floor(Math.random()*65536).toString(16); window.__tlPhotos[id] = b64; callNative('pvSaveFile', {id: id, base64: b64}); return id; },
    savePhotoWithId: function(id, b64){ window.__tlPhotos[id] = b64; callNative('pvSaveFile', {id: id, base64: b64}); return true; },
    photoData: function(id){ var b = window.__tlPhotos[id]; return b ? ('data:image/jpeg;base64,' + b) : ''; },
    allPhotos: function(){ return JSON.stringify(window.__tlPhotos); },
    deletePhoto: function(id){ delete window.__tlPhotos[id]; callNative('pvDeleteFile', {id: id}); },
    takePhoto: function(){ callNative('takePhoto', {}); },
    saveBlob: function(b64, name){ callNative('saveBlob', {name: name || 'export.txt', base64: b64 || ''}); },
    saveTextFile: function(name, content){ callNative('saveTextFile', {name: name || 'export.txt', content: content || ''}); }
  };
  function blobToB64(blob, cb){ var r = new FileReader(); r.onload = function(){ cb(((r.result || '') + '').split(',')[1] || ''); }; r.readAsDataURL(blob); }
  document.addEventListener('click', function(e){
    var a = e.target && e.target.closest ? e.target.closest('a[download]') : null;
    if (!a) return;
    var href = a.getAttribute('href') || '';
    if (href.indexOf('blob:') === 0) {
      e.preventDefault();
      fetch(href).then(function(r){ return r.blob(); }).then(function(b){
        blobToB64(b, function(b64){ try { window.AndroidBridge.saveBlob(b64, a.getAttribute('download') || 'export.txt'); } catch(x){} });
      }).catch(function(){});
    }
  }, true);
})();
"""#

    // MARK: - State

    private let store = StoreKitManager()

    private var photosDir: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let d = docs.appendingPathComponent("photos", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    override public func load() {
        if let webView = bridge?.webView {
            let ucs = webView.configuration.userContentController
            ucs.addUserScript(WKUserScript(source: ThumbBridgePlugin.shimJS,
                                           injectionTime: .atDocumentStart, forMainFrameOnly: true))
            ucs.addUserScript(WKUserScript(source: seedScript(),
                                           injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        UNUserNotificationCenter.current().delegate = self

        store.onState = { [weak self] json in self?.pushBilling(json) }
        store.onToast = { [weak self] msg in self?.toast(msg) }
        store.refresh()
        refreshNotifCache()

        NotificationCenter.default.addObserver(self, selector: #selector(appDidBecomeActive),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
        for delay in [0.5, 2.0, 5.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self else { return }
                self.pushBilling(self.store.stateJSON())
                self.refreshNotifCache()
                self.pushInsets()
            }
        }
    }

    @objc private func appDidBecomeActive() {
        store.refresh()
        refreshNotifCache()
        pushInsets()
        eval("window.__onNativeResume&&window.__onNativeResume()")
    }

    // MARK: - Pushes into the page

    private func eval(_ js: String) {
        DispatchQueue.main.async { [weak self] in
            self?.bridge?.webView?.evaluateJavaScript(js, completionHandler: nil)
        }
    }

    private func jsStringLiteral(_ s: String) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: [s]),
              let arr = String(data: data, encoding: .utf8),
              arr.count >= 2 else { return "\"\"" }
        return String(arr.dropFirst().dropLast())
    }

    private func pushBilling(_ json: String) {
        eval("window.__tlBillingState=\(jsStringLiteral(json));window.__onBilling&&window.__onBilling(\(jsStringLiteral(json)))")
    }

    private func pushNotifStatus(_ status: String) {
        eval("window.__tlNotifStatus=\(jsStringLiteral(status))")
    }

    private func pushInsets() {
        guard let webView = bridge?.webView else { return }
        let top = Int(webView.safeAreaInsets.top.rounded())
        let bottom = Int(webView.safeAreaInsets.bottom.rounded())
        eval("window.__setInsets&&window.__setInsets(\(top),\(bottom))")
    }

    private func toast(_ msg: String) {
        eval("window.toast&&window.toast(\(jsStringLiteral(msg)))")
    }

    private func refreshNotifCache() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            let s: String
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral: s = "granted"
            case .denied: s = "denied"
            default: s = "prompt"
            }
            self?.pushNotifStatus(s)
        }
    }

    // MARK: - Photo store (Android: app-private photos dir, JS holds ids only)

    private func seedScript() -> String {
        var map: [String: String] = [:]
        if let files = try? FileManager.default.contentsOfDirectory(at: photosDir, includingPropertiesForKeys: nil) {
            for f in files where f.pathExtension == "jpg" {
                if let data = try? Data(contentsOf: f), !data.isEmpty, data.count <= 12_000_000 {
                    map[f.deletingPathExtension().lastPathComponent] = data.base64EncodedString()
                }
            }
        }
        guard let data = try? JSONSerialization.data(withJSONObject: map),
              let s = String(data: data, encoding: .utf8) else { return "" }
        return "window.__tlSeed&&window.__tlSeed(\(s));"
    }

    private func validPhotoID(_ id: String) -> Bool {
        return !id.isEmpty && id.range(of: "^[A-Za-z0-9_-]+$", options: .regularExpression) != nil
    }

    @objc func pvSaveFile(_ call: CAPPluginCall) {
        guard let id = call.getString("id"), validPhotoID(id),
              let b64 = call.getString("base64"),
              let data = Data(base64Encoded: b64) else { call.resolve(); return }
        try? data.write(to: photosDir.appendingPathComponent(id + ".jpg"), options: .atomic)
        call.resolve()
    }

    @objc func pvDeleteFile(_ call: CAPPluginCall) {
        if let id = call.getString("id"), validPhotoID(id) {
            try? FileManager.default.removeItem(at: photosDir.appendingPathComponent(id + ".jpg"))
        }
        call.resolve()
    }

    // MARK: - Camera (Android: ACTION_IMAGE_CAPTURE into the photo store)

    @objc func takePhoto(_ call: CAPPluginCall) {
        DispatchQueue.main.async { [weak self] in
            guard let self, let vc = self.bridge?.viewController else { call.resolve(); return }
            guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
                self.pushPhotoTaken("")
                call.resolve()
                return
            }
            let picker = UIImagePickerController()
            picker.sourceType = .camera
            picker.delegate = self
            vc.present(picker, animated: true, completion: nil)
            call.resolve()
        }
    }

    private func pushPhotoTaken(_ id: String) {
        eval("window.__onPhotoTaken&&window.__onPhotoTaken(\(jsStringLiteral(id)))")
    }

    public func imagePickerController(_ picker: UIImagePickerController,
                                      didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        picker.dismiss(animated: true, completion: nil)
        guard let image = info[.originalImage] as? UIImage else { pushPhotoTaken(""); return }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let maxDim: CGFloat = 1200
            let scale = min(1.0, maxDim / max(image.size.width, image.size.height))
            var out = image
            if scale < 1.0 {
                let size = CGSize(width: max(1, (image.size.width * scale).rounded()),
                                  height: max(1, (image.size.height * scale).rounded()))
                let renderer = UIGraphicsImageRenderer(size: size)
                out = renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
            }
            guard let data = out.jpegData(compressionQuality: 0.82) else {
                self.pushPhotoTaken("")
                return
            }
            let id = "p" + String(Int(Date().timeIntervalSince1970 * 1000)) + String(Int.random(in: 0..<65536), radix: 16)
            do {
                try data.write(to: self.photosDir.appendingPathComponent(id + ".jpg"), options: .atomic)
            } catch {
                self.pushPhotoTaken("")
                return
            }
            let b64 = data.base64EncodedString()
            self.eval("window.__tlSeedOne&&window.__tlSeedOne(\(self.jsStringLiteral(id)),\(self.jsStringLiteral(b64)))")
            self.pushPhotoTaken(id)
        }
    }

    public func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true, completion: nil)
        pushPhotoTaken("")
    }

    // MARK: - Plugin methods (JS -> native)

    @objc func billingBuy(_ call: CAPPluginCall) { store.buy(); call.resolve() }
    @objc func billingRestore(_ call: CAPPluginCall) { store.restore(); call.resolve() }
    @objc func billingRefresh(_ call: CAPPluginCall) { store.refresh(); call.resolve() }

    @objc func scheduleAlarm(_ call: CAPPluginCall) {
        let id = call.getInt("id") ?? 0
        let delayMs = call.getDouble("delayMs") ?? 0
        let content = UNMutableNotificationContent()
        content.title = call.getString("title") ?? "ThumbLog"
        content.body = call.getString("body") ?? ""
        content.sound = .default
        let seconds = max(delayMs / 1000.0, 1.0)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
        let request = UNNotificationRequest(identifier: "care-\(id)", content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
        call.resolve()
    }

    @objc func cancelAlarm(_ call: CAPPluginCall) {
        let id = call.getInt("id") ?? 0
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["care-\(id)"])
        call.resolve()
    }

    @objc func requestNotifs(_ call: CAPPluginCall) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] _, _ in
            self?.refreshNotifCache()
        }
        call.resolve()
    }

    @objc func syncNotifStatus(_ call: CAPPluginCall) {
        refreshNotifCache()
        call.resolve()
    }

    private func presentShare(items: [Any], _ call: CAPPluginCall) {
        DispatchQueue.main.async { [weak self] in
            guard let vc = self?.bridge?.viewController else { call.resolve(); return }
            let activity = UIActivityViewController(activityItems: items, applicationActivities: nil)
            if let pop = activity.popoverPresentationController {
                pop.sourceView = vc.view
                pop.sourceRect = CGRect(x: vc.view.bounds.midX, y: vc.view.bounds.midY, width: 0, height: 0)
            }
            vc.present(activity, animated: true, completion: nil)
            call.resolve()
        }
    }

    @objc func saveTextFile(_ call: CAPPluginCall) {
        let name = call.getString("name") ?? "export.txt"
        let content = call.getString("content") ?? ""
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try content.write(to: url, atomically: true, encoding: .utf8)
            presentShare(items: [url], call)
        } catch {
            presentShare(items: [content], call)
        }
    }

    @objc func saveBlob(_ call: CAPPluginCall) {
        let name = call.getString("name") ?? "export.txt"
        let base64 = call.getString("base64") ?? ""
        guard let data = Data(base64Encoded: base64) else {
            presentShare(items: [base64], call)
            return
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try data.write(to: url, options: .atomic)
            presentShare(items: [url], call)
        } catch {
            call.resolve()
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    public func userNotificationCenter(_ center: UNUserNotificationCenter,
                                       willPresent notification: UNNotification,
                                       withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
