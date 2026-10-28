// Wacom Intuos Pro M (PTH-651) report format, as in the Intuos path of the Linux wacom driver (wacom_wac.c).
import Foundation

struct PenReport {
    enum Kind { case enter(toolID: Int), leave, motion }
    var kind: Kind
    var x = 0, y = 0, pressure = 0, tiltX = 0, tiltY = 0
    var lowerButton = false, upperButton = false
}

enum Tablet {
    static let name = "Wacom Intuos Pro M"
    static let vendorID = 0x056A
    static let productID = 0x0315
    static let maxX = 44704.0
    static let maxY = 27940.0
    static let maxPressure = 2047.0

    // Wacom tool IDs end in 0xA/0xB for the eraser end of a pen (e.g. 0x80A, 0x1080A).
    static func isEraser(toolID: Int) -> Bool { [0xA, 0xB].contains(toolID & 0xF) }

    static func parse(_ b: [UInt8]) -> PenReport? {
        guard b.count >= 10, b[0] == 2 else { return nil }
        let s = b[1]
        if s & 0xFC == 0xC0 {
            let tool = (Int(b[2]) << 4) | (Int(b[3]) >> 4) | ((Int(b[7]) & 0x0F) << 16) | ((Int(b[8]) & 0xF0) << 8)
            return PenReport(kind: .enter(toolID: tool))
        }
        if s & 0xFE == 0x80 { return PenReport(kind: .leave) }
        guard s & 0xB8 == 0xA0 else { return nil }
        var r = PenReport(kind: .motion)
        r.x = (Int(b[2]) << 9) | (Int(b[3]) << 1) | ((Int(b[9]) >> 1) & 1)
        r.y = (Int(b[4]) << 9) | (Int(b[5]) << 1) | (Int(b[9]) & 1)
        r.pressure = (Int(b[6]) << 3) | ((Int(b[7]) & 0xC0) >> 5) | (Int(s) & 1)
        r.tiltX = ((Int(b[7]) << 1) & 0x7E) | (Int(b[8]) >> 7)
        r.tiltY = Int(b[8]) & 0x7F
        r.lowerButton = s & 0x02 != 0
        r.upperButton = s & 0x04 != 0
        return r
    }
}
