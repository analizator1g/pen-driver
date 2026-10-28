// Finds the tablet's pen interface, switches it to Wacom mode and feeds reports to the driver.
import Foundation
import IOKit.hid

final class HIDReader {
    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private let driver: PenDriver
    private var buffers: [UnsafeMutablePointer<UInt8>] = []

    init(driver: PenDriver) { self.driver = driver }

    /// Runs on its own thread so the driver keeps working while this app's own window
    /// is tracking a click (minimize button, sliders), which blocks the main run loop.
    func start() {
        let thread = Thread { [self] in
            run()
            CFRunLoopRun()
        }
        thread.name = "PenDriver.HID"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    private func run() {
        IOHIDManagerSetDeviceMatching(manager, [
            kIOHIDVendorIDKey: Tablet.vendorID,
            kIOHIDProductIDKey: Tablet.productID,
            kIOHIDPrimaryUsagePageKey: 0xFF0D,
        ] as CFDictionary)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, device in
            Unmanaged<HIDReader>.fromOpaque(ctx!).takeUnretainedValue().attach(device)
        }, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { _, _, _, _ in
            log("tablet disconnected")
            DispatchQueue.main.async {
                LiveState.shared.connected = false
                LiveState.shared.inProximity = false
            }
        }, ctx)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        let result = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        log("IOHIDManagerOpen 0x\(String(UInt32(bitPattern: result), radix: 16))")
    }

    private func attach(_ device: IOHIDDevice) {
        var mode: [UInt8] = [2, 2] // feature report 2 = Wacom mode (otherwise the tablet acts as a plain mouse)
        let r = IOHIDDeviceSetReport(device, kIOHIDReportTypeFeature, 2, &mode, mode.count)
        log("tablet attached, set Wacom mode 0x\(String(UInt32(bitPattern: r), radix: 16))")
        DispatchQueue.main.async { LiveState.shared.connected = true }
        let size = 64
        let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: size)
        buffers.append(buf)
        IOHIDDeviceRegisterInputReportCallback(device, buf, size, { ctx, _, _, _, _, report, length in
            let me = Unmanaged<HIDReader>.fromOpaque(ctx!).takeUnretainedValue()
            let bytes = Array(UnsafeBufferPointer(start: report, count: length))
            if let parsed = Tablet.parse(bytes) { me.driver.handle(parsed) }
        }, Unmanaged.passUnretained(self).toOpaque())
    }
}
