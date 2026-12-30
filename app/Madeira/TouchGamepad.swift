import Foundation
import SwiftUI
import UIKit

// MARK: - Pure touch state (also compiled by the host regression test)
struct GamepadSample: Equatable, Sendable {
    var buttons: UInt16 = 0
    var lt: UInt8 = 0, rt: UInt8 = 0
    var lx: Int16 = 0, ly: Int16 = 0, rx: Int16 = 0, ry: Int16 = 0

    static func axis(_ value: Double) -> Int16 {
        guard value.isFinite else { return 0 }
        let v = max(-1, min(1, value))
        return Int16((v * (v < 0 ? 32768 : 32767)).rounded())
    }

    /// Same arbitration as the fork: a physical stick outside its XInput
    /// dead zone wins; otherwise use a deflected touch stick. A resting touch
    /// stick must not erase a small physical deflection.
    static func merge(physical p: Self, touch t: Self) -> Self {
        var result = p
        result.buttons |= t.buttons
        result.lt = max(p.lt, t.lt); result.rt = max(p.rt, t.rt)
        if hypot(Double(p.lx), Double(p.ly)) <= 7849 && (t.lx != 0 || t.ly != 0) {
            result.lx = t.lx; result.ly = t.ly
        }
        if hypot(Double(p.rx), Double(p.ry)) <= 8689 && (t.rx != 0 || t.ry != 0) {
            result.rx = t.rx; result.ry = t.ry
        }
        return result
    }
}

enum TouchPadAction {
    static let buttons: [String: UInt16] = [
        "A": 0x1000, "B": 0x2000, "X": 0x4000, "Y": 0x8000,
        "D↑": 1, "D↓": 2, "D←": 4, "D→": 8,
        "LB": 0x0100, "RB": 0x0200, "L3": 0x0040, "R3": 0x0080,
        "Menu": 0x0010, "View": 0x0020, "Guide": 0x0400
    ]
    static func supported(_ name: String) -> Bool {
        buttons[name] != nil || ["LT", "RT", "LS", "RS", dpad8, SteeringWheel.action].contains(name)
    }

    // touch-dpad8 (Dec 21 2026, a player's "An Eight way D-pad"; the maintainer's go):
    // one round D-pad control that reads the thumb's angle from its centre and snaps it to
    // eight directions; a diagonal holds two D-pad buttons at once (up+right = 1|8), as a
    // real pad's rocker does. The thumb can roll between directions without lifting.
    // The four single D↑/D↓/D←/D→ buttons are unchanged (one finger = one direction).
    // Off: env.MADEIRA_TOUCH_DPAD8 = 0 hides it from the Controller list (saved ones still work).
    static let dpad8 = "D8"

    // pad-latch (Dec 21 2026, a player's "hold-hold function (toggle)"; the maintainer's go):
    // a controller button with Latch on is pressed by one tap and let go by the next, like the
    // key and mouse buttons' Latch. Sticks and the 8-way D-pad are directional and never latch.
    // Off: env.MADEIRA_PAD_LATCH = 0 (or env.MADEIRA_BUTTON_LATCH = 0) hides it and ignores saved ones.
    static func latchable(_ name: String) -> Bool { supported(name) && !["LS", "RS", dpad8, SteeringWheel.action].contains(name) }
    // touch-pad-min-hold (Dec 22 2026; the idea, "TouchTapLatch", from upstream Madeira PR 681 by
    // Muhammad Mugni Hadi): the game reads player 1 as a snapshot, so a tap shorter than the time
    // between two of its reads was never seen (33 ms apart at 30 fps, more in a slow scene). A quick
    // tap on a controller button now stays down for this long, like the key buttons' minimum hold.
    // Sticks follow the finger and are never held.
    static let defaultMinimumHoldMs = 60.0
    /// `env.MADEIRA_TOUCH_PAD_MIN_HOLD_MS`: 0 to 500 in milliseconds (0 = off), anything else the default.
    static func minimumHold(_ raw: String?) -> Double {
        let ms = raw.flatMap { Double($0.trimmingCharacters(in: .whitespaces)) } ?? defaultMinimumHoldMs
        return (ms.isFinite && ms >= 0 && ms <= 500 ? ms : defaultMinimumHoldMs) / 1000
    }
    /// Seconds a lifted button still has to stay down after being held for `held` seconds.
    static func remainingHold(_ name: String, held: Double, minimum: Double) -> Double {
        guard supported(name), !["LS", "RS", SteeringWheel.action].contains(name), held.isFinite else { return 0 }
        return max(0, minimum - max(0, held))
    }

    /// Fraction of the control's radius the thumb must leave the centre before a direction counts.
    static let dpad8DeadZone = 0.25
    /// D-pad bits clockwise from up: up, up+right, right, down+right, down, down+left, left, up+left.
    static let dpad8Bits: [UInt16] = [1, 1 | 8, 8, 2 | 8, 2, 2 | 4, 4, 1 | 4]
    /// The sector 0...7 (0 = up, clockwise) for a vector with y UP, or -1 inside the dead zone.
    static func dpad8Sector(x: Double, y: Double) -> Int {
        guard x.isFinite, y.isFinite, hypot(x, y) >= dpad8DeadZone else { return -1 }
        var a = atan2(x, y) * 180 / .pi
        if a < 0 { a += 360 }
        return Int((a + 22.5) / 45) % 8
    }
    static func vector(x: Double, y: Double) -> (Double, Double) {
        guard x.isFinite && y.isFinite else { return (0, 0) }
        let length = max(1, hypot(x, y))
        return (x / length, y / length)
    }
    static func sample(_ name: String, x: Double = 0, y: Double = 0) -> GamepadSample {
        var result = GamepadSample()
        result.buttons = buttons[name] ?? 0
        if name == dpad8 {
            let k = dpad8Sector(x: x, y: y)
            result.buttons = k < 0 ? 0 : dpad8Bits[k]
            return result
        }
        if name == "LT" { result.lt = 255 }
        if name == "RT" { result.rt = 255 }
        let (x, y) = vector(x: x, y: y)
        if name == "LS" { result.lx = GamepadSample.axis(x); result.ly = GamepadSample.axis(y) }
        if name == "RS" { result.rx = GamepadSample.axis(x); result.ry = GamepadSample.axis(y) }
        // The wheel steers the left stick's X axis only; `x` is its turn, -1...1.
        if name == SteeringWheel.action { result.lx = GamepadSample.axis(x) }
        return result
    }
}

/// touch-long-press (Dec 22 2026, a player's "Long Pressed Delay"; the maintainer's go): a button
/// with a delay set sends nothing while the finger has been down for less than the delay. Lifting
/// before that sends one short tap; still down after it, the button is pressed and stays pressed until
/// the lift. So every touch is either a tap or a hold, never both. Rapid fire and Latch start at the
/// same point: a tap stays one press, the long press starts the repeating or the latch.
/// Off: env.MADEIRA_TOUCH_LONG_PRESS = 0 hides the slider and saved ones act as plain buttons.
struct TouchLongPress {
    static let maxDelay = 1.5, step = 0.05
    /// The shortest tap sent on the lift, whatever the minimum hold switches say: the press and the
    /// release leave together here, so with no hold at all the game would never see it.
    static let tapHold = 0.06
    /// The stored delay in seconds, limited to the slider's range; nil = off.
    static func delay(_ stored: Double?) -> Double? {
        guard let d = stored, d.isFinite, d >= step / 2 else { return nil }
        return min(maxDelay, max(step, d))
    }

    enum Lift { case none, tap, release }
    private enum Phase { case idle, waiting, holding }
    private var phase = Phase.idle
    private var token = 0

    /// Finger down. Returns the token to hand to `due` once the delay has passed.
    mutating func down() -> Int { token &+= 1; phase = .waiting; return token }
    /// The delay has passed. True: press the button now. False: lifted, cancelled or a newer touch.
    mutating func due(_ t: Int) -> Bool {
        guard phase == .waiting, t == token else { return false }
        phase = .holding
        return true
    }
    /// Finger up: send a short tap, release the hold, or nothing.
    mutating func up() -> Lift {
        defer { phase = .idle }
        switch phase {
        case .idle: return .none
        case .waiting: return .tap
        case .holding: return .release
        }
    }
    /// Forgets the touch without a tap. True: the button was held and needs its release.
    mutating func cancel() -> Bool {
        defer { phase = .idle }
        return phase == .holding
    }
}

/// On-screen steering wheel (pad action "Wheel"). Turning the finger around the
/// wheel's centre, not dragging it, steers: the left stick's X axis follows the
/// wheel's angle in proportion, full deflection at `lockDegrees` either way.
/// The wheel starts straight under every new touch and the overlay drops the
/// hold on release, so the stick returns to centre when the finger lifts.
struct SteeringWheel: Equatable {
    static let action = "Wheel"
    /// Turn, in degrees, that gives full lock (stick X at ±1).
    static let lockDegrees = 90.0
    /// Inside this fraction of the radius the finger's angle swings wildly for a
    /// tiny move, so it is not tracked there; leaving the hub re-anchors without a jump.
    static let hubFraction = 0.2

    /// Current wheel angle in degrees, clockwise positive, within ±lockDegrees.
    private(set) var degrees = 0.0
    private var lastAngle: Double?

    /// -1 (full left) ... 1 (full right).
    var turn: Double { degrees / Self.lockDegrees }

    /// Feed the finger's offset from the wheel's centre in SCREEN coordinates
    /// (y grows downward, so a growing atan2 angle is a clockwise turn).
    /// Returns the new turn.
    @discardableResult
    mutating func track(dx: Double, dy: Double, radius: Double) -> Double {
        guard dx.isFinite, dy.isFinite, radius > 0,
              hypot(dx, dy) >= radius * Self.hubFraction else { lastAngle = nil; return turn }
        let angle = atan2(dy, dx) * 180 / .pi
        if let last = lastAngle {
            var delta = angle - last
            if delta > 180 { delta -= 360 } else if delta < -180 { delta += 360 }
            degrees = min(max(degrees + delta, -Self.lockDegrees), Self.lockDegrees)
        }
        lastAngle = angle
        return turn
    }
}

struct TouchGamepadState {
    private struct Hold { var control: UUID; var value: GamepadSample }
    private var allowed = Set<UUID>()
    private var holds: [UUID: Hold] = [:]
    private var suspendedConnection = false
    private(set) var acceptingInput = true
    /// Player 1 stays connected at rest for the whole session, even with no
    /// visible touch control (GamepadInput.reserveSessionSlot). Layout changes
    /// and lifecycle clearing release holds but keep the reservation.
    var reserved = false
    var connected: Bool { reserved || (!allowed.isEmpty && (acceptingInput || suspendedConnection)) }

    mutating func configure(_ controls: Set<UUID>, acceptingInput: Bool = true) {
        // Menus temporarily suppress controls, not the controller identity.
        // Preserve an already exposed pad, without connecting one early while
        // the session is still launching. Hiding/removing all controls disconnects.
        suspendedConnection = connected && !controls.isEmpty && !acceptingInput
        self.acceptingInput = acceptingInput
        allowed = controls
        // Layout changes invalidate all in-flight gestures, including remaps
        // which preserve the control's ID.
        clear()
    }
    mutating func update(owner: UUID, control: UUID, value: GamepadSample?) {
        guard acceptingInput, allowed.contains(control), let value else { holds[owner] = nil; return }
        holds[owner] = Hold(control: control, value: value)
    }
    mutating func clear() { holds.removeAll() }
    var sample: GamepadSample {
        var result = GamepadSample()
        for hold in holds.values {
            let s = hold.value
            result.buttons |= s.buttons
            result.lt = max(result.lt, s.lt); result.rt = max(result.rt, s.rt)
            // Duplicate stick controls choose the stronger vector; lexical
            // tie-breaking makes equal opposite inputs deterministic.
            func stronger(_ x: Int16, _ y: Int16, _ a: Int16, _ b: Int16) -> Bool {
                let n = Int64(x) * Int64(x) + Int64(y) * Int64(y)
                let m = Int64(a) * Int64(a) + Int64(b) * Int64(b)
                return n > m || (n == m && (x > a || (x == a && y > b)))
            }
            if stronger(s.lx, s.ly, result.lx, result.ly) { result.lx = s.lx; result.ly = s.ly }
            if stronger(s.rx, s.ry, result.rx, result.ry) { result.rx = s.rx; result.ry = s.ry }
        }
        return result
    }
}
/// Slide between controller buttons: a finger that leaves a button releases it,
/// and the button it slides onto is pressed, without lifting (A/B/A/B through a
/// cutscene, or B held then rolled onto A). Buttons and triggers only; sticks
/// and the wheel keep their finger. Frames are in one shared coordinate space.
enum PadSlideHit {
    /// A held button keeps the finger this far outside its edge, so a thumb
    /// resting on the rim does not flicker between pressed and released.
    static let keepSlop = 10.0

    static func isSlideButton(_ name: String) -> Bool {
        TouchPadAction.buttons[name] != nil || name == "LT" || name == "RT"
    }

    /// Round controls (a square frame) are hit as circles, the others
    /// (shoulders, Start/Select) as their rectangle.
    static func contains(_ r: CGRect, _ p: CGPoint, slop: Double) -> Bool {
        guard r.width > 0, r.height > 0, p.x.isFinite, p.y.isFinite else { return false }
        if abs(r.width - r.height) < 0.5 {
            return hypot(p.x - r.midX, p.y - r.midY) <= r.width / 2 + slop
        }
        return r.insetBy(dx: -slop, dy: -slop).contains(p)
    }

    /// Which frame the finger at `p` holds: the current one while it is still
    /// within `keepSlop`, else the frame it is inside whose centre is nearest,
    /// else none (the finger is between buttons: nothing is pressed).
    static func pick(_ p: CGPoint, frames: [CGRect], current: Int?) -> Int? {
        if let c = current, frames.indices.contains(c), contains(frames[c], p, slop: keepSlop) { return c }
        var best: (Int, Double)?
        for (i, r) in frames.enumerated() where contains(r, p, slop: 0) {
            let d = hypot(p.x - r.midX, p.y - r.midY)
            if best == nil || d < best!.1 { best = (i, d) }
        }
        return best?.0
    }
}

// MARK: - UIKit touch lifetime

/// Who holds which button while fingers slide between them (PadSlideHit).
/// env.MADEIRA_PAD_SLIDE = 0 turns sliding off: a finger then keeps the button
/// it went down on until it lifts, as before.
@MainActor final class PadSlide {
    static let shared = PadSlide()
    static var enabled: Bool { MadeiraConfig.flag("MADEIRA_PAD_SLIDE") }
    private let views = NSHashTable<TouchPadView>.weakObjects()
    /// Finger owner → the button view it presses now.
    private var target: [UUID: TouchPadView] = [:]

    func register(_ v: TouchPadView) { views.add(v) }
    func unregister(_ v: TouchPadView) { views.remove(v) }

    func holders(of v: TouchPadView) -> Int { target.values.filter { $0 === v }.count }

    /// The button under a finger at `p` (window coordinates).
    func view(at p: CGPoint, owner: UUID) -> TouchPadView? {
        let candidates = views.allObjects.filter { $0.window != nil && !$0.isHidden && PadSlideHit.isSlideButton($0.action) }
        let frames = candidates.map { $0.convert($0.bounds, to: nil) }
        let current = target[owner].flatMap { t in candidates.firstIndex { $0 === t } }
        return PadSlideHit.pick(p, frames: frames, current: current).map { candidates[$0] }
    }

    /// Point `owner`'s finger at `v` (nil: between buttons). The hold is keyed by
    /// the finger, so pressing the new button replaces the old one's hold.
    func move(_ owner: UUID, to v: TouchPadView?, haptic: Bool = true) {
        let old = target[owner]
        guard old !== v else { return }
        target[owner] = v
        if let v {
            GamepadInput.shared.touch(owner: owner, control: v.control, value: TouchPadAction.sample(v.action))
            if haptic, TouchControlsModel.shared.hapticsEnabled {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
        } else if let old {
            GamepadInput.shared.touch(owner: owner, control: old.control, value: nil)
        }
        old?.refreshDown(); v?.refreshDown()
    }
    func release(_ owner: UUID) { move(owner, to: nil) }
}

/// UIKit supplies explicit cancellation and independent finger identities;
/// SwiftUI's DragGesture.onEnded alone cannot release every interrupted press.
struct TouchPadSurface: UIViewRepresentable {
    let control: UUID
    let action: String
    var latch = false
    var screen = CGSize.zero   // (hunt-touch-feel)
    /// (touch-long-press) Seconds the finger must stay down before the button is held; nil = at once.
    var longDelay: Double?
    let changed: (CGSize, Bool) -> Void
    func makeUIView(context: Context) -> TouchPadView { TouchPadView() }
    func updateUIView(_ view: TouchPadView, context: Context) {
        view.configure(control: control, action: action, latch: latch, longDelay: longDelay,
                       screen: HuntTouchFeel.on ? screen : .zero, changed: changed)
    }
    static func dismantleUIView(_ view: TouchPadView, coordinator: ()) { view.releaseAll() }
}

final class TouchPadView: UIView {
    private struct Finger { var owner: UUID; var start: CGPoint; var beganAt = CACurrentMediaTime(); var wheel = SteeringWheel() }
    private var fingers: [ObjectIdentifier: Finger] = [:]
    private(set) var control = UUID()
    private(set) var action = ""
    /// This finger set slides between buttons (PadSlide); fixed at touch-down.
    private var slides: Set<ObjectIdentifier> = []
    private var changed: ((CGSize, Bool) -> Void)?
    private var previousSize = CGSize.zero
    private var screen = CGSize.zero   // (hunt-touch-feel)
    /// pad-latch: Latch is on for this button, and whether it is held down now (its own hold owner).
    private var latch = false
    private var latched = false
    private let latchOwner = UUID()
    /// (touch-long-press) The delay, the touch being timed and the hold owner of its press.
    private var longDelay: Double?
    private var long = TouchLongPress()
    private var longOwner = UUID()

    init() {
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        NotificationCenter.default.addObserver(self, selector: #selector(interrupted),
            name: UIApplication.willResignActiveNotification, object: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit { NotificationCenter.default.removeObserver(self) }
    func configure(control: UUID, action: String, latch: Bool = false, longDelay: Double? = nil,
                   screen: CGSize = .zero, changed: @escaping (CGSize, Bool) -> Void) {
        let latch = latch && TouchPadAction.latchable(action)
        let longDelay = TouchPadAction.latchable(action) ? longDelay : nil
        if self.control != control || self.action != action || self.latch != latch || self.longDelay != longDelay { releaseAll() }
        // (hunt-touch-feel) A new screen size ends every hold (configureGamepad), so the latch must not stay on without one.
        if latched, self.screen != screen { releaseAll() }
        self.screen = screen
        self.control = control; self.action = action; self.latch = latch; self.longDelay = longDelay; self.changed = changed
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        if previousSize != bounds.size { releaseAll(); previousSize = bounds.size }
    }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { releaseAll(); PadSlide.shared.unregister(self) } else { PadSlide.shared.register(self) }
    }
    /// Pressed look while any sliding finger holds this button.
    func refreshDown() { changed?(.zero, PadSlide.shared.holders(of: self) > 0) }
    @objc private func interrupted() { releaseAll(); changed?(.zero, false) }
    func releaseAll() {
        for (key, finger) in fingers {
            if slides.contains(key) { PadSlide.shared.release(finger.owner) }
            GamepadInput.shared.touch(owner: finger.owner, control: control, value: nil)
        }
        fingers.removeAll()
        if long.cancel() {
            GamepadInput.shared.touch(owner: longOwner, control: control, value: nil)
        }
        slides.removeAll()
        if latched {
            latched = false
            GamepadInput.shared.touch(owner: latchOwner, control: control, value: nil)
            changed?(.zero, false)
            LogStore.shared.log("[pad-latch] off (released) pad=\(action)")
        }
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let delay = longDelay { beganLong(touches, delay: delay); return }
        if latch {
            // pad-latch: the first finger down flips it; lifts and further fingers do nothing.
            guard fingers.isEmpty, UIApplication.shared.applicationState == .active else { return }
            for touch in touches { fingers[ObjectIdentifier(touch)] = Finger(owner: UUID(), start: .zero) }
            latched.toggle()
            GamepadInput.shared.touch(owner: latchOwner, control: control,
                                      value: latched ? TouchPadAction.sample(action) : nil)
            changed?(.zero, latched)
            LogStore.shared.log("[pad-latch] \(latched ? "on" : "off") pad=\(action)")
            return
        }
        for touch in touches {
            // One hand on the wheel: a second finger would fight the first one's angle.
            if action == SteeringWheel.action && !fingers.isEmpty { continue }
            var finger = Finger(owner: UUID(), start: touch.location(in: self))
            if action == SteeringWheel.action {
                let c = CGPoint(x: bounds.midX, y: bounds.midY)
                finger.wheel.track(dx: Double(finger.start.x - c.x), dy: Double(finger.start.y - c.y),
                                   radius: Double(bounds.width / 2))
            }
            fingers[ObjectIdentifier(touch)] = finger
            if PadSlideHit.isSlideButton(action), PadSlide.enabled {
                slides.insert(ObjectIdentifier(touch))
                PadSlide.shared.move(finger.owner, to: self, haptic: false)
            }
        }
        update(touches)
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { if !latch, longDelay == nil { update(touches) } }
    /// (touch-long-press) The first finger is timed; further fingers do nothing. A latched button is let
    /// go by the next touch at once.
    private func beganLong(_ touches: Set<UITouch>, delay: Double) {
        let first = fingers.isEmpty
        for touch in touches { fingers[ObjectIdentifier(touch)] = Finger(owner: UUID(), start: .zero) }
        guard first, UIApplication.shared.applicationState == .active else { return }
        if latched {
            latched = false
            GamepadInput.shared.touch(owner: latchOwner, control: control, value: nil)
            changed?(.zero, false)
            LogStore.shared.log("[pad-latch] off pad=\(action)")
            return
        }
        changed?(.zero, true)
        let token = long.down()
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.long.due(token) else { return }
            if self.latch {
                self.latched = true
                _ = self.long.cancel()          // the latch owns the press now; the lift does nothing
                GamepadInput.shared.touch(owner: self.latchOwner, control: self.control, value: TouchPadAction.sample(self.action))
            } else {
                self.longOwner = UUID()
                GamepadInput.shared.touch(owner: self.longOwner, control: self.control, value: TouchPadAction.sample(self.action))
            }
            if TouchControlsModel.shared.hapticsEnabled { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            LogStore.shared.log("[ctl-long] hold pad=\(self.action)\(self.latch ? " latch" : "")")
        }
    }
    /// (touch-long-press) `lifted` false: the system took the touch away, so no tap is sent.
    private func finishLong(_ touches: Set<UITouch>, lifted: Bool) {
        for touch in touches { fingers[ObjectIdentifier(touch)] = nil }
        guard fingers.isEmpty else { return }
        switch lifted ? long.up() : (long.cancel() ? .release : .none) {
        case .none: break
        case .release:
            GamepadInput.shared.touch(owner: longOwner, control: control, value: nil)
        case .tap:
            let tap = UUID()                    // its own owner: the late release never ends a newer press
            GamepadInput.shared.touch(owner: tap, control: control, value: TouchPadAction.sample(action))
            GamepadInput.shared.touch(owner: tap, control: control, value: nil,
                                      after: max(TouchLongPress.tapHold, GamepadInput.touchMinimumHold))
            LogStore.shared.log("[ctl-long] tap pad=\(action)")
        }
        if !latched { changed?(.zero, false) }
    }
    private func update(_ touches: Set<UITouch>) {
        guard UIApplication.shared.applicationState == .active else { interrupted(); return }
        for touch in touches {
            guard var finger = fingers[ObjectIdentifier(touch)] else { continue }
            if slides.contains(ObjectIdentifier(touch)) {
                let slide = PadSlide.shared
                slide.move(finger.owner, to: slide.view(at: touch.location(in: nil), owner: finger.owner))
                continue
            }
            if action == SteeringWheel.action {
                let point = touch.location(in: self), c = CGPoint(x: bounds.midX, y: bounds.midY)
                let before = finger.wheel.turn
                let turn = finger.wheel.track(dx: Double(point.x - c.x), dy: Double(point.y - c.y),
                                              radius: Double(max(1, bounds.width / 2)))
                fingers[ObjectIdentifier(touch)] = finger
                // A light tick when the wheel reaches full lock, so the stop can be felt.
                if abs(turn) >= 1, abs(before) < 1, TouchControlsModel.shared.hapticsEnabled {
                    UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                }
                GamepadInput.shared.touch(owner: finger.owner, control: control,
                    value: TouchPadAction.sample(action, x: turn))
                changed?(CGSize(width: turn, height: 0), true)
                continue
            }
            let point = touch.location(in: self)
            // touch-dpad8: the 8-way D-pad reads from its own centre, so the first touch on a
            // corner is already that diagonal; sticks read from where the finger landed.
            let eight = action == TouchPadAction.dpad8
            let origin = eight ? CGPoint(x: bounds.midX, y: bounds.midY) : finger.start
            let radius = max(1, bounds.width * (eight ? 0.5 : 0.35))
            let (x, y) = TouchPadAction.vector(x: Double((point.x - origin.x) / radius),
                                              y: Double((origin.y - point.y) / radius))
            GamepadInput.shared.touch(owner: finger.owner, control: control,
                value: TouchPadAction.sample(action, x: x, y: y))
            changed?(CGSize(width: x, height: -y), true)
        }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches, lifted: true) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches, lifted: false) }
    /// `lifted`: the finger came up by itself, so a short tap keeps its minimum hold; a cancelled one lets go now.
    private func finish(_ touches: Set<UITouch>, lifted: Bool) {
        if longDelay != nil { finishLong(touches, lifted: lifted); return }
        if latch {
            for touch in touches { fingers[ObjectIdentifier(touch)] = nil }
            return            // a latched button stays down until the next tap
        }
        for touch in touches {
            guard let finger = fingers.removeValue(forKey: ObjectIdentifier(touch)) else { continue }
            if slides.remove(ObjectIdentifier(touch)) != nil {
                PadSlide.shared.release(finger.owner)
                continue
            }
            let hold = lifted ? TouchPadAction.remainingHold(action, held: CACurrentMediaTime() - finger.beganAt,
                                                             minimum: GamepadInput.touchMinimumHold) : 0
            GamepadInput.shared.touch(owner: finger.owner, control: control, value: nil, after: hold)
        }
        if fingers.isEmpty && PadSlide.shared.holders(of: self) == 0 { changed?(.zero, false) }
    }
}
