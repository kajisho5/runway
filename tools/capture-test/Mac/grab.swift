// 2通りの方法で画面全体を撮る（ScreenCaptureKit と、古い CGDisplayCreateImage）。
//   ./grab 出力先の頭
import AppKit
import ScreenCaptureKit

let prefix = CommandLine.arguments[1]

func save(_ image: CGImage, _ name: String) {
    let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    try? data?.write(to: URL(fileURLWithPath: "\(prefix)-\(name).png"))
    print("\(name) \(image.width)x\(image.height)")
}

let symbol = dlsym(dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_NOW), "CGDisplayCreateImage")
if let symbol {
    typealias Function = @convention(c) (CGDirectDisplayID) -> Unmanaged<CGImage>?
    if let image = unsafeBitCast(symbol, to: Function.self)(CGMainDisplayID())?.takeRetainedValue() {
        save(image, "old")
    } else { print("古い方法では撮れなかった") }
} else { print("古い方法は無い") }

let done = DispatchSemaphore(value: 0)
Task {
    do {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let filter = SCContentFilter(display: content.displays[0], excludingWindows: [])
        let configuration = SCStreamConfiguration()
        configuration.width = content.displays[0].width
        configuration.height = content.displays[0].height
        save(try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration), "sck")
    } catch { print("ScreenCaptureKit では撮れなかった：\(error)") }
    done.signal()
}
done.wait()
