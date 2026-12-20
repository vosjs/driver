// swiftc Sources/vos-driver/Reach.swift Fixtures/ReachTests.swift -o /tmp/check-reach && /tmp/check-reach
import CoreGraphics
import Foundation

@main
enum ReachTests {
  static func main() {
    let point = CGPoint(x: 500, y: 0)
    let wide = CGRect(x: 0, y: 0, width: 128, height: 16)
    let along = Reach(from: .zero, to: point, target: wide)
    let across = Reach(from: .zero, to: CGPoint(x: 0, y: 500), target: wide)
    let stationary = Reach(from: point, to: point)
    precondition(stationary.duration == 0 && stationary.lead == 0)
    precondition(across.duration > along.duration && across.lead > along.lead)
    precondition(along.progress(0.5) > 0.5 && along.progress(0.5, dragging: true) == 0.5)
    for target in [along, across, stationary, Reach(from: .zero, to: point, grip: true)] {
      precondition(target.progress(0) == 0 && target.progress(1) == 1)
      for i in 1...1000 {
        precondition(target.progress(Double(i - 1) / 1000) < target.progress(Double(i) / 1000))
      }
    }
    let button = CGRect(x: 460, y: 90, width: 80, height: 40)
    let landing = Reach.landing(from: .zero, inside: button)!
    precondition(button.insetBy(dx: 22, dy: 11).contains(landing))
    precondition(Reach.landing(from: .zero, inside: wide) == nil)
    precondition(Reach.landing(from: landing, inside: button) == landing)
    let planned = Reach(from: .zero, to: landing, target: button, aiming: true)
    let plain = Reach(from: .zero, to: landing, target: button)
    precondition(planned.lead > plain.lead && planned.duration > plain.duration)
    precondition(planned.progress(0.3) > plain.progress(0.3))
    precondition(planned.point(0, from: .zero, to: landing) == .zero)
    precondition(planned.point(1, from: .zero, to: landing) == landing)
    for i in 1...1000 {
      precondition(planned.progress(Double(i - 1) / 1000) <= planned.progress(Double(i) / 1000))
    }
    var history = ReachHistory()
    let neighbor = CGPoint(x: 414, y: 110)
    let first = Reach(from: neighbor, to: landing, target: button, aiming: true, history: history, choice: true)
    history.remember(from: .zero, to: neighbor, box: button.offsetBy(dx: -86, dy: 0), choice: true)
    let next = Reach(from: neighbor, to: landing, target: button, aiming: true, history: history, choice: true)
    precondition(first.before > 0 && next.before == 0)
    precondition(first.duration > next.duration && first.lead > next.lead)
    precondition(first.progress(0.25) > next.progress(0.25))
    for r in [first, next] {
      for i in 1...1000 {
        precondition(r.progress(Double(i - 1) / 1000) <= r.progress(Double(i) / 1000))
      }
    }
    print("Reach checks passed")
  }
}
