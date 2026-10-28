// Turns pen reports into tablet-flavoured macOS mouse events.
import AppKit
import Combine

/// Live pen state shown in the settings window preview.
final class LiveState: ObservableObject {
    static let shared = LiveState()
    @Published var connected = false
    @Published var canControl = true         // Accessibility: allowed to move the cursor and click
    @Published var canListen = true          // Input Monitoring: allowed to read the tablet
    @Published var inProximity = false
    @Published var position = CGPoint.zero   // 0…1 on the tablet
    @Published var pressure = 0.0
    @Published var tip = false
    @Published var lower = false
    @Published var upper = false
    @Published var eraser = false
}

final class PenDriver {
    private let settings = Settings.shared
    private let live = LiveState.shared
    private let source = CGEventSource(stateID: .hidSystemState)
    private let deviceID: Int64 = 1

    private var inProximity = false
    private var isEraser = false
    private var contact: CGEventType?               // mouse-up type of the current tip contact, if any
    private var lastPoint = CGPoint.zero
    private var anchor: CGPoint?                     // tap-stability anchor while the tip is pressed
    private var held: [ButtonSlot: ButtonAction] = [:]
    private var scrollOrigin: CGPoint?
    private var scrollRemainder = CGPoint.zero
    private var clickCount = 1
    private var eventNumber: Int64 = 0              // shared by a mouse-down and its drags/up, like real hardware
    private var lastReport: PenReport?
    private var lastClick = (time: Date.distantPast, point: CGPoint.zero)
    private var lastPreview = Date.distantPast
    private var previewed = (tip: false, lower: false, upper: false)

    enum ButtonSlot { case lower, upper }

    init() { source?.localEventsSuppressionInterval = 0 }

    func handle(_ r: PenReport) {
        switch r.kind {
        case .enter(let tool):
            isEraser = Tablet.isEraser(toolID: tool)
            log("enter tool=0x\(String(tool, radix: 16)) eraser=\(isEraser)")
            setProximity(true)
        case .leave:
            releaseAll()
            setProximity(false)
            log("leave")
        case .motion:
            if !inProximity { setProximity(true) }
            motion(r)
        }
    }

    // MARK: Motion

    private func mapToScreen(_ r: PenReport) -> CGPoint {
        let screen = settings.targetBounds, area = settings.activeArea
        let nx = min(max((Double(r.x) / Tablet.maxX - area.minX) / area.width, 0), 1)
        let ny = min(max((Double(r.y) / Tablet.maxY - area.minY) / area.height, 0), 1)
        return CGPoint(x: screen.minX + nx * (screen.width - 1), y: screen.minY + ny * (screen.height - 1))
    }

    private func motion(_ report: PenReport) {
        var r = report
        if settings.keysOnRight {
            r.x = Int(Tablet.maxX) - r.x
            r.y = Int(Tablet.maxY) - r.y
            r.tiltX = min(128 - r.tiltX, 127)
            r.tiltY = min(128 - r.tiltY, 127)
        }
        lastReport = r
        let pressure = Double(r.pressure) / Tablet.maxPressure
        let threshold = settings.clickThreshold
        let touching = contact != nil ? pressure > threshold * 0.5 : pressure > threshold
        updatePreview(r, pressure: pressure, touching: touching)

        guard settings.penEnabled else { releaseAll(); return }
        let raw = mapToScreen(r)

        updateButton(.lower, pressed: r.lowerButton, action: settings.lowerButton)
        updateButton(.upper, pressed: r.upperButton, action: settings.upperButton)

        if held.values.contains(.scroll) {
            scroll(to: raw, touching: touching)
            return
        }
        scrollOrigin = nil

        if contact == nil && touching { tipDown(at: lastPoint == .zero ? raw : lastPoint, r: r, pressure: pressure); return }
        if contact != nil && !touching { tipUp(); return }

        var point = raw
        if let a = anchor {
            if hypot(raw.x - a.x, raw.y - a.y) < settings.tapStabilityPx { point = a } else { anchor = nil }
        }
        let type: CGEventType
        switch contact {
        case .leftMouseUp?: type = .leftMouseDragged
        case .rightMouseUp?: type = .rightMouseDragged
        default: type = held.values.contains(.rightClick) ? .rightMouseDragged
            : held.values.contains(.middleClick) ? .otherMouseDragged : .mouseMoved
        }
        postMouse(type, at: point, r: r, pressure: contact != nil ? pressure : 0)
        lastPoint = point
    }

    private func scroll(to point: CGPoint, touching: Bool) {
        guard touching || !settings.scrollOnlyWhileTouching else { scrollOrigin = nil; return }
        guard let origin = scrollOrigin else { scrollOrigin = point; return }
        let m = settings.scrollMultiplier
        let dx = (point.x - origin.x) * m + scrollRemainder.x, dy = (point.y - origin.y) * m + scrollRemainder.y
        let ix = dx.rounded(.towardZero), iy = dy.rounded(.towardZero)
        scrollRemainder = CGPoint(x: dx - ix, y: dy - iy)
        scrollOrigin = point
        guard ix != 0 || iy != 0 else { return }
        CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2, wheel1: Int32(iy), wheel2: Int32(ix), wheel3: 0)?
            .post(tap: .cghidEventTap)
    }

    // MARK: Tip

    private func tipDown(at point: CGPoint, r: PenReport, pressure: Double) {
        let down: CGEventType, up: CGEventType
        if isEraser {
            switch settings.eraser {
            case .eraser, .leftClick: (down, up) = (.leftMouseDown, .leftMouseUp)
            case .rightClick: (down, up) = (.rightMouseDown, .rightMouseUp)
            case .none: return
            }
        } else {
            (down, up) = (.leftMouseDown, .leftMouseUp)
        }
        let now = Date()
        let near = hypot(lastClick.point.x - point.x, lastClick.point.y - point.y) < 6
        clickCount = now.timeIntervalSince(lastClick.time) < NSEvent.doubleClickInterval && near ? clickCount + 1 : 1
        lastClick = (now, point)
        contact = up
        anchor = point
        eventNumber += 1
        postMouse(down, at: point, r: r, pressure: pressure)
        log("tip down p=\(String(format: "%.2f", pressure)) clicks=\(clickCount) eraser=\(isEraser)")
    }

    private func tipUp() {
        guard let up = contact else { return }
        contact = nil
        anchor = nil
        postMouse(up, at: lastPoint, r: lastReport, pressure: 0)
        log("tip up")
    }

    // MARK: Side buttons

    private func updateButton(_ slot: ButtonSlot, pressed: Bool, action: ButtonAction) {
        if pressed, held[slot] == nil {
            held[slot] = action
            log("\(slot) down → \(action.rawValue)")
            switch action {
            case .rightClick: postClick(.rightMouseDown, button: .right)
            case .middleClick: postClick(.otherMouseDown, button: .center)
            case .doubleClick:
                for n in 1...2 {
                    postClick(.leftMouseDown, button: .left, clicks: n)
                    postClick(.leftMouseUp, button: .left, clicks: n)
                }
            case .scroll: tipUp(); scrollOrigin = nil; scrollRemainder = .zero
            case .none: break
            }
        } else if !pressed, let action = held.removeValue(forKey: slot) {
            log("\(slot) up")
            switch action {
            case .rightClick: postClick(.rightMouseUp, button: .right)
            case .middleClick: postClick(.otherMouseUp, button: .center)
            default: break
            }
        }
    }

    private func releaseAll() {
        tipUp()
        for slot in Array(held.keys) { updateButton(slot, pressed: false, action: .none) }
        scrollOrigin = nil
    }

    // MARK: Event posting

    private func postClick(_ type: CGEventType, button: CGMouseButton, clicks: Int = 1) {
        guard let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: lastPoint, mouseButton: button) else { return }
        e.setIntegerValueField(.mouseEventClickState, value: Int64(clicks))
        e.post(tap: .cghidEventTap)
    }

    private func postMouse(_ type: CGEventType, at p: CGPoint, r: PenReport?, pressure: Double) {
        let button: CGMouseButton = [.rightMouseDown, .rightMouseUp, .rightMouseDragged].contains(type) ? .right
            : type == .otherMouseDragged ? .center : .left
        guard let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: p, mouseButton: button) else { return }
        e.setIntegerValueField(.mouseEventSubtype, value: Int64(CGEventMouseSubtype.tabletPoint.rawValue))
        e.setDoubleValueField(.mouseEventPressure, value: pressure)
        e.setIntegerValueField(.mouseEventClickState, value: Int64(clickCount))
        e.setIntegerValueField(.mouseEventNumber, value: eventNumber)        // Tablet button mask (bit 0 = tip, 1 = lower, 2 = upper); macOS derives "is the button held" from it.
        var buttons: Int64 = 0
        if [.leftMouseDown, .leftMouseDragged, .rightMouseDown, .rightMouseDragged].contains(type) { buttons |= 1 }
        if r?.lowerButton == true { buttons |= 2 }
        if r?.upperButton == true { buttons |= 4 }
        e.setIntegerValueField(.tabletEventPointButtons, value: buttons)
        e.setIntegerValueField(.tabletEventDeviceID, value: deviceID)
        e.setDoubleValueField(.tabletEventPointPressure, value: pressure)
        if let r {
            e.setIntegerValueField(.tabletEventPointX, value: Int64(r.x))
            e.setIntegerValueField(.tabletEventPointY, value: Int64(r.y))
            e.setDoubleValueField(.tabletEventTiltX, value: (Double(r.tiltX) - 64) / 64)
            e.setDoubleValueField(.tabletEventTiltY, value: (Double(r.tiltY) - 64) / 64)
        }
        e.post(tap: .cghidEventTap)
    }

    // Proximity events tell apps like Photoshop which tool (pen/eraser) is in use.
    private func setProximity(_ entering: Bool) {
        inProximity = entering
        let eraserInUse = entering && isEraser
        if !entering { previewed = (false, false, false) }
        DispatchQueue.main.async { [live] in
            live.inProximity = entering
            live.eraser = eraserInUse
            if !entering { live.tip = false; live.lower = false; live.upper = false; live.pressure = 0 }
        }
        guard settings.penEnabled, let e = CGEvent(source: source) else { return }
        let eraser = isEraser && settings.eraser == .eraser
        e.type = .tabletProximity
        e.setIntegerValueField(.tabletProximityEventVendorID, value: Int64(Tablet.vendorID))
        e.setIntegerValueField(.tabletProximityEventTabletID, value: Int64(Tablet.productID))
        e.setIntegerValueField(.tabletProximityEventDeviceID, value: deviceID)
        e.setIntegerValueField(.tabletProximityEventSystemTabletID, value: 1)
        e.setIntegerValueField(.tabletProximityEventPointerID, value: eraser ? 2 : 1)
        e.setIntegerValueField(.tabletProximityEventVendorPointerType, value: eraser ? 0x80A : 0x802)
        e.setIntegerValueField(.tabletProximityEventCapabilityMask, value: 0x0FC7) // x, y, buttons, pressure, tilt
        e.setIntegerValueField(.tabletProximityEventPointerType, value: eraser ? 3 : 1) // NX_TABLET_POINTER_PEN / ERASER
        e.setIntegerValueField(.tabletProximityEventEnterProximity, value: entering ? 1 : 0)
        e.post(tap: .cghidEventTap)
    }

    private func updatePreview(_ r: PenReport, pressure: Double, touching: Bool) {
        let now = Date()
        let buttons = (tip: touching, lower: r.lowerButton, upper: r.upperButton)
        guard buttons != previewed || now.timeIntervalSince(lastPreview) > 1.0 / 60 else { return }
        lastPreview = now
        previewed = buttons
        let position = CGPoint(x: Double(r.x) / Tablet.maxX, y: Double(r.y) / Tablet.maxY)
        DispatchQueue.main.async { [live] in
            live.position = position
            live.pressure = pressure
            live.tip = buttons.tip
            live.lower = buttons.lower
            live.upper = buttons.upper
        }
    }
}
