// HID diagnostic for Wacom PTH-651: switches the tablet to Wacom mode and dumps raw input reports.
import Foundation
import IOKit.hid

let seconds = Double(CommandLine.arguments.dropFirst().first ?? "15") ?? 15
let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: 0x056A] as CFDictionary)
IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
let openResult = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
print("IOHIDManagerOpen: 0x\(String(UInt32(bitPattern: openResult), radix: 16))")

let devices = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>) ?? []
var buffers: [UnsafeMutablePointer<UInt8>] = []

for device in devices {
    let page = IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsagePageKey as CFString) as? Int ?? -1
    let usage = IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsageKey as CFString) as? Int ?? -1
    let maxIn = IOHIDDeviceGetProperty(device, kIOHIDMaxInputReportSizeKey as CFString) as? Int ?? 64
    let tag = String(format: "%04X/%02X", page, usage)
    print("Interface \(tag) maxInput=\(maxIn)")

    // Same as Linux wacom_set_device_mode: feature report 2, value 2 = Wacom (tablet) mode.
    if page == 0xFF0D {
        var report: [UInt8] = [2, 2]
        let r = IOHIDDeviceSetReport(device, kIOHIDReportTypeFeature, 2, &report, report.count)
        print("  set Wacom mode: 0x\(String(UInt32(bitPattern: r), radix: 16))")
    }

    let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: max(maxIn, 64))
    buffers.append(buf)
    let ctx = Unmanaged.passRetained(tag as NSString).toOpaque()
    IOHIDDeviceRegisterInputReportCallback(device, buf, max(maxIn, 64), { ctx, _, _, _, reportID, report, length in
        let tag = Unmanaged<NSString>.fromOpaque(ctx!).takeUnretainedValue()
        let hex = (0..<length).map { String(format: "%02X", report[$0]) }.joined(separator: " ")
        print("[\(tag)] id=\(reportID) len=\(length): \(hex)")
    }, ctx)
}

print("Listening for \(Int(seconds))s...")
CFRunLoopRunInMode(.defaultMode, seconds, false)
