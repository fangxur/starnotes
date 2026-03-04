import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var speechChannel: SpeechChannel?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    // Register custom speech recognition channel.
    speechChannel = SpeechChannel(messenger: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }
}
