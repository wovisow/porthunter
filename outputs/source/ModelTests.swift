#if HUNTER_TESTS
import SwiftUI

// Compile with -D HUNTER_TESTS and no native bridge. Never link kill into this test.
private var snapshot: String?
func ports() -> UnsafeMutablePointer<CChar>? { snapshot.flatMap { strdup($0) } }
func release_ports(_ ptr: UnsafeMutablePointer<CChar>) { free(ptr) }
func hunter_start(_ pid: Int32) -> UInt64 { 0 }
func stop_listener(_ pid: Int32, _ port: UInt16, _ start: UInt64, _ name: String, _ host: String) -> Int32 {
  fatalError("Unexpected signal request")
}

@main struct ModelTests {
  static func main() {
    _ = NSApplication.shared
    let m = Model()
    func refresh(_ data: String?) {
      snapshot = data
      m.refresh()
      let deadline = Date().addingTimeInterval(3)
      while m.busy && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.01)) }
      precondition(!m.busy)
    }
    let original = "80\t42\tApp\t[::1]\t123\n"
    let other = "80\t43\tOther\t[::1]\t124\n"
    let partial = "8\t80\tProxy\t*\t234\n"
    refresh(partial + original)
    m.query = "80"
    precondition(m.visible.map(\.port) == ["80", "8"])
    m.move(1)
    let row = m.selection!
    precondition(row.port == "80" && row.local)
    m.move(1)
    precondition(m.selection?.port == "8" && m.target == m.selection)
    m.move(-1)
    precondition(m.target == row && m.query == "80")
    m.clearSelection()
    precondition(m.selection == nil && m.target == nil && m.query == "80")
    m.open(row)
    let card = Card(m: m, r: row, theme: Theme.all[0], language: 0)
    precondition(card.warning == nil && card.endpoints == [row])
    refresh(original + "81\t42\tApp\t127.0.0.1\t123\n")
    precondition(card.endpoints.map(\.port) == ["80", "81"])
    let alert = card.confirmation()
    precondition(alert.window.defaultButtonCell === alert.buttons[0].cell)
    precondition(alert.buttons[1].keyEquivalent.isEmpty)
    precondition(alert.buttons[1].hasDestructiveAction)
    for key: UInt16 in [36, 53, 76] {
      let prompt = card.confirmation()
      var delivered = false
      let sendKey = Timer(timeInterval: 0.12, repeats: false) { _ in
        delivered = true
        let value = key == 53 ? "\u{1b}" : "\r"
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
          timestamp: 0, windowNumber: prompt.window.windowNumber, context: nil,
          characters: value, charactersIgnoringModifiers: value, isARepeat: false, keyCode: key)!
        NSApp.postEvent(event, atStart: true)
      }
      let timeout = Timer(timeInterval: 2, repeats: false) { _ in NSApp.stopModal(withCode: .alertSecondButtonReturn) }
      RunLoop.main.add(sendKey, forMode: .modalPanel)
      RunLoop.main.add(timeout, forMode: .modalPanel)
      let accepted = card.confirm(prompt)
      timeout.invalidate()
      precondition(delivered && !accepted)
    }
    refresh(original)
    precondition(m.selection == row && m.target == row)
    refresh(original + other)
    precondition(card.warning != nil && m.invalidSelection)
    refresh(original)
    precondition(m.invalidSelection && m.target == row)
    m.target = nil
    m.open(row)
    refresh("80\t42\tApp\t[::1]\t999\n")
    precondition(m.invalidSelection && m.target == row && m.selection == nil)
    precondition(Stats.verified(row, identity: { _ in 0 }, read: { fatalError() }).isEmpty)
    var times: [UInt64] = [123, 124]
    precondition(Stats.verified(row, identity: { _ in times.removeFirst() }, read: { ["private"] }).isEmpty)
    precondition(Stats.verified(row, identity: { _ in 123 }, read: { ["ok"] }) == ["ok"])
    m.sent = row
    m.sentPendingRefresh = true
    refresh(nil)
    precondition(m.failed && m.outcome.contains("неизвестен") && card.warning != nil)
    refresh(other)
    precondition(m.outcome.contains("другой") && !m.failed)
    refresh(original)
    precondition(m.outcome.contains("всё ещё"))
    refresh("")
    precondition(m.outcome.contains("свободен"))
    m.stopping = true
    m.refresh()
    precondition(!m.busy)
    precondition(translations.values.allSatisfy { $0.count == names.count })
    print("Model, selection, identity, confirmation and outcome checks passed")
  }
}
#endif
