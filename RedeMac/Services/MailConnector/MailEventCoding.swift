import Foundation

/// Converts between the connector's plain values and Apple event descriptors. Arguments travel as
/// descriptor parameters of a handler call, never as script source, so Mail text and ids can not
/// change what the script does.
enum MailEventCoding {
  private static let maxDepth = 6
  private static let maxItems = 50_000

  private static func code(_ text: String) -> UInt32 {
    text.utf8.reduce(0) { ($0 << 8) | UInt32($1) }
  }

  /// A subroutine event addressed to the script itself: handler name lowercased, one direct
  /// parameter holding a single list that carries all text arguments.
  static func subroutineEvent(_ handler: MailHandler, args: [String]) -> NSAppleEventDescriptor {
    let event = NSAppleEventDescriptor(
      eventClass: code("ascr"),
      eventID: code("psbr"),
      targetDescriptor: NSAppleEventDescriptor.currentProcess(),
      returnID: -1,  // kAutoGenerateReturnID
      transactionID: 0  // kAnyTransactionID
    )
    event.setParam(
      NSAppleEventDescriptor(string: handler.scriptName.lowercased()), forKeyword: code("snam"))
    let argumentList = NSAppleEventDescriptor.list()
    for (offset, argument) in args.enumerated() {
      argumentList.insert(NSAppleEventDescriptor(string: argument), at: offset + 1)
    }
    let parameters = NSAppleEventDescriptor.list()
    parameters.insert(argumentList, at: 1)
    event.setParam(parameters, forKeyword: code("----"))
    return event
  }

  static func decode(_ descriptor: NSAppleEventDescriptor?) -> MailEventReply {
    guard let descriptor else { return .missing }
    var budget = maxItems
    return decode(descriptor, depth: 0, budget: &budget)
  }

  private static func decode(
    _ descriptor: NSAppleEventDescriptor, depth: Int, budget: inout Int
  ) -> MailEventReply {
    budget -= 1
    guard depth <= maxDepth, budget > 0 else { return .missing }
    switch descriptor.descriptorType {
    case code("list"):
      var items: [MailEventReply] = []
      let count = descriptor.numberOfItems
      if count > 0 {
        for index in 1...count {
          guard let item = descriptor.atIndex(index) else {
            items.append(.missing)
            continue
          }
          items.append(decode(item, depth: depth + 1, budget: &budget))
        }
      }
      return .list(items)
    case code("utxt"), code("TEXT"), code("utf8"):
      return .text(descriptor.stringValue ?? "")
    case code("long"), code("shor"), code("magn"), code("comp"):
      return .integer(Int(descriptor.int32Value))
    case code("bool"), code("true"), code("fals"):
      return .bool(descriptor.booleanValue)
    case code("ldt "):
      return descriptor.dateValue.map { .date($0) } ?? .missing
    default:  // 'null', 'type' (missing value) and anything this feature never asks for
      return .missing
    }
  }
}
