import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    self.title = "回响"
    self.titleVisibility = .hidden
    self.titlebarAppearsTransparent = true
    self.styleMask.insert(.fullSizeContentView)
    self.isMovableByWindowBackground = false
    self.setContentSize(NSSize(width: 1120, height: 760))
    self.contentMinSize = NSSize(width: 640, height: 480)

    RegisterGeneratedPlugins(registry: flutterViewController)

    let storage = FlutterMethodChannel(
      name: "dev.echotodo/storage",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    storage.setMethodCallHandler { call, result in
      guard call.method == "applicationSupport" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let directory = FileManager.default.urls(
        for: .applicationSupportDirectory, in: .userDomainMask).first else {
        result(FlutterError(code: "storage_path", message: "无法找到本机应用数据目录", details: nil))
        return
      }
      result(directory.appendingPathComponent("EchoTodoDesktop", isDirectory: true).path)
    }

    super.awakeFromNib()
  }
}
