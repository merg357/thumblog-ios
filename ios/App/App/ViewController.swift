import UIKit
import Capacitor

/// Bridge view controller for ThumbLog. Registers the app-local
/// ThumbBridgePlugin plugin before the page loads.
class ViewController: CAPBridgeViewController {
    override func capacitorDidLoad() {
        bridge?.registerPluginInstance(ThumbBridgePlugin())
    }
}
