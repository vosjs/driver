import CoreGraphics
import Foundation

/// Coordinates stay local to one performer. Only a completed click
/// changes the next motion. No names, selectors or typed text are kept.
struct ReachHistory {
  struct Visit {
    let from, to: CGPoint
    let box: CGRect
    let choice: Bool
  }
  private var visits: [Visit] = []

  mutating func remember(from: CGPoint, to: CGPoint, box: CGRect, choice: Bool) {
    guard hypot(to.x - from.x, to.y - from.y) >= 1 else { return }
    visits.append(Visit(from: from, to: to, box: box, choice: choice))
    if visits.count > 6 { visits.removeFirst() }
  }

  func context(from: CGPoint, to: CGPoint, box: CGRect, choice: Bool)
    -> (familiar: Bool, adjacent: Bool, turn: Double, along: Double)
  {
    func nearby(_ item: Visit) -> Bool {
      guard item.choice == choice,
        max(item.box.height, box.height) <= 1.35 * min(item.box.height, box.height),
        max(item.box.width, box.width) <= 1.65 * min(item.box.width, box.width)
      else { return false }
      return hypot((item.to.x - to.x) / box.width, (item.to.y - to.y) / box.height) < 2.8
    }
    guard let last = visits.last else { return (false, false, 0, 0) }
    let continuous = hypot(from.x - last.to.x, from.y - last.to.y) < 8
    let start = continuous ? last.from : last.to
    let x = from.x - start.x, y = from.y - start.y
    let dx = to.x - from.x, dy = to.y - from.y
    let scale = hypot(x, y) * hypot(dx, dy)
    let turn = scale > 0 ? (x * dy - y * dx) / scale : 0
    let along = scale > 0 ? (x * dx + y * dy) / scale : 0
    return (visits.contains(where: nearby), continuous && nearby(last), turn, along)
  }
}

/// A filmed approach in screen points. Explicit durations and drag endpoints
/// remain authoritative. Use the projected target span for final accuracy.
struct Reach {
  let duration: Double
  let lead: UInt32
  private let bias: Double
  private let landingPower: Double
  private let bend: CGPoint
  private let skew, trim, stage: Double
  let before: UInt32

  init(
    from: CGPoint, to: CGPoint, target: CGRect? = nil, grip: Bool = false, aiming: Bool = false,
    history: ReachHistory = ReachHistory(), choice: Bool = false, viewport: CGRect? = nil
  ) {
    let dx = abs(Double(to.x - from.x)), dy = abs(Double(to.y - from.y))
    let d = hypot(dx, dy)
    let span: Double
    if let rect = target, d > 0 {
      span = min(dx > 0 ? Double(rect.size.width) * d / dx : .infinity, dy > 0 ? Double(rect.size.height) * d / dy : .infinity)
    } else {
      span = grip ? 24 : 40
    }
    let width = max(10, min(144, span))
    let aim = min(1, 24 / width)
    let difficulty = log2(1 + d / width)
    let depth = min(1, difficulty / 6)
    // The desktop driver also crosses full windows and displays.
    let base = min(900, max(125, (104 + 0.26 * d + 58 * difficulty).rounded()))
    let settle = 31 + 34 * aim + 26 * depth + (grip ? 15.0 : 0)
    if aiming && !grip && d >= 0.5, let box = target, !box.isEmpty {
      let extent = min(1, d / 600)
      let ux = (to.x - from.x) / d, uy = (to.y - from.y) / d
      let c = history.context(from: from, to: to, box: box, choice: choice)
      let inspect = choice && !c.familiar
      let direct = c.adjacent || (c.familiar && c.along > 0.65)
      let reversal = max(0, -c.along)
      let fine = min(1.0, 24.0 / min(box.width, box.height))
      let amount = c.adjacent ? 0.016 : 0.06 + 0.044 * abs(c.turn) + (inspect ? 0.015 : 0.0)
      let side = abs(c.turn) > 0.18 ? (c.turn > 0 ? -1.0 : 1.0) : (ux >= 0 ? 1.0 : -1.0)
      var curve = side * min(60, d * amount) * (1 - 0.33 * reversal)
      skew = 0.48 * c.turn - 0.23 * c.along
      if let viewport {
        for k in [1.0, 2.0] {
          let offset = (4.0 / 3.0) * curve * (1 + (k == 1 ? skew : -skew))
          let x = from.x + (to.x - from.x) * k / 3 - uy * offset
          let y = from.y + (to.y - from.y) * k / 3 + ux * offset
          if !viewport.contains(CGPoint(x: x, y: y)) { curve = 0 }
        }
      }
      bend = CGPoint(x: -uy * curve, y: ux * curve)
      let gain = inspect ? 2.45 : (direct ? -1.45 : 0.0)
      landingPower = max(3, 5.8 - 0.85 * extent + 0.72 * (abs(ux) - abs(uy)) + 1.28 * c.turn + gain)
      trim = inspect ? 0.135 : (direct ? 0 : 0.032 + fine * 0.098 * (1 + c.turn))
      stage = inspect ? 0.44 : 0.19 + 0.12 * (1 + c.turn)
      let effort = (direct ? 0.93 : (inspect ? 1.1 : 1.0)) + 0.08 * reversal + 0.045 * c.turn
      let observe = inspect ? 85 + 68 * fine + 35 * extent : (c.familiar ? 0 : 44 * reversal)
      let adjustment = inspect ? 70.0 : (direct ? -28.0 : 18 * c.turn + 6 * reversal)
      let finish = settle.rounded() * 1.42 + 32 + 35 * extent + adjustment
      before = UInt32(observe.rounded()) * 1000
      duration = min(950, ((30 + base * 1.11) * effort).rounded())
      lead = UInt32(max(45, finish.rounded())) * 1000
    } else {
      skew = 0
      trim = 0
      stage = 0
      before = 0
      bend = .zero
      landingPower = 0
      duration = d < 0.5 ? 0 : base
      lead = d < 0.5 ? 0 : UInt32(settle.rounded()) * 1000
    }
    bias = 0.55 + aim + 0.9 * depth
  }

  /// Only a verified single button click can change the target point.
  static func landing(from: CGPoint, inside rect: CGRect) -> CGPoint? {
    guard min(rect.width, rect.height) >= 24, rect.width <= 320, rect.height <= 128 else { return nil }
    let dx = rect.midX - from.x, dy = rect.midY - from.y
    let d = hypot(dx, dy)
    if abs(dx) <= rect.width / 6 && abs(dy) <= rect.height / 6 { return from }
    guard d >= 36 else { return nil }
    let side = min(1, d / 450)
    let x = (dx - dy * 0.38) / d * min(14, rect.width * (0.09 + 0.05 * side))
    let y = (dy + dx * 0.38) / d * min(10, rect.height * (0.08 + 0.05 * side))
    return CGPoint(x: (rect.midX - x).rounded(), y: (rect.midY - y).rounded())
  }

  func point(_ u: Double, from: CGPoint, to: CGPoint) -> CGPoint {
    let k = 4 * u * (1 - u) * (1 + skew * (1 - 2 * u))
    return CGPoint(x: from.x + (to.x - from.x) * u + k * bend.x,
                   y: from.y + (to.y - from.y) * u + k * bend.y)
  }

  func progress(_ t: Double, dragging: Bool = false) -> Double {
    if landingPower > 0 && !dragging {
      if t <= 0 || t >= 1 { return t }
      let gross = 1 - pow(1 - t, landingPower) * (1 + landingPower * t)
      let a = max(0, (t - stage) / (1 - stage))
      return gross + (a * a * (3 - 2 * a) - gross) * trim
    }
    let u = 1 - t
    return t * t * (3 - 2 * t + (dragging ? 0 : bias * u * u))
  }
}
