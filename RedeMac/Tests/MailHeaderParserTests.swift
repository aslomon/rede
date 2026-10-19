import XCTest

@testable import Rede

/// Header parsing, reference-graph linking and identity normalization: pure, no Mail involved.
final class MailHeaderParserTests: XCTestCase {

  func testFoldedReferencesAcrossTabsSpacesAndCRLFAreUnfolded() {
    let raw = [
      "Received: from a.invalid",
      "\tby b.invalid; Mon, 1 Jan 2026 10:00:00 +0000",
      "Message-ID: <Child@Example.COM>",
      "References: <root@example.com>",
      "\t<mid@example.com> <parent@example.com>",
      " <Parent@example.com>",
      "In-Reply-To: <parent@example.com> (Anna's mail)",
      "Subject: Re: Budget",
      "",
    ].joined(separator: "\r\n")

    let parsed = MailHeaderParser.parse(raw)
    XCTAssertEqual(parsed.messageID, "child@example.com")
    XCTAssertEqual(
      parsed.references, ["root@example.com", "mid@example.com", "parent@example.com"],
      "folded lines join, case folds, duplicates drop, order stays")
    XCTAssertEqual(parsed.inReplyTo, ["parent@example.com"])
    XCTAssertEqual(
      parsed.linkTargets, ["root@example.com", "mid@example.com", "parent@example.com"])
  }

  func testHeaderNamesAreCaseInsensitiveAndTheFirstOccurrenceWins() {
    let raw =
      "message-id: <a@x>\nREFERENCES: <r1@x>\nReferences: <injected@x>\nIn-reply-to: <r1@x>\n"
    let parsed = MailHeaderParser.parse(raw)
    XCTAssertEqual(parsed.messageID, "a@x")
    XCTAssertEqual(parsed.references, ["r1@x"])
  }

  func testNothingAfterTheHeaderBlockIsParsed() {
    let raw = "Message-ID: <a@x>\n\nReferences: <from-the-body@x>\n"
    XCTAssertTrue(MailHeaderParser.parse(raw).references.isEmpty)
  }

  func testSelfReferencesAndEmptyTokensAreDropped() {
    let parsed = MailHeaderParser.parse("Message-ID: <a@x>\nReferences: <a@x> <> < > <b@x>\n")
    XCTAssertEqual(parsed.references, ["b@x"])
  }

  func testBracketlessIDsAreAcceptedOnlyWithAnAtSign() {
    let parsed = MailHeaderParser.parse("Message-ID: <a@x>\nReferences: r1@x, junk r2@x\n")
    XCTAssertEqual(parsed.references, ["r1@x", "r2@x"])
  }

  func testOversizedReferenceListsAreCapped() {
    let many = (0..<800).map { "<r\($0)@x>" }.joined(separator: " ")
    XCTAssertEqual(MailHeaderParser.parse("References: \(many)\n").references.count, 500)
  }

  func testEmptyAndGarbageInputYieldNothing() {
    XCTAssertEqual(MailHeaderParser.parse(""), MailParsedHeaders())
    XCTAssertEqual(MailHeaderParser.parse("no colon here\n\u{0}\u{1}"), MailParsedHeaders())
  }

  // MARK: - Linker

  private func node(_ key: String, _ id: String?, _ refs: [String] = []) -> MailLinkNode {
    MailLinkNode(key: key, messageID: id, references: refs)
  }

  func testLinkerFollowsReferencesTransitivelyAndLeavesUnrelatedCandidatesOut() {
    let seed = node("s", "d", ["c"])
    let result = MailThreadLinker.link(
      seeds: [seed],
      candidates: [
        node("a", "a"), node("b", "b", ["a"]), node("c", "c", ["b", "a"]),
        node("reply", "e", ["d"]), node("decoy1", "x1"), node("decoy2", "x2", ["x1"]),
        node("noid", nil, []),
      ])
    XCTAssertEqual(Set(result.linkedKeys), ["a", "b", "c", "reply"])
    XCTAssertFalse(result.linkedKeys.contains("decoy1"))
    XCTAssertTrue(result.componentIDs.isSuperset(of: ["a", "b", "c", "d", "e"]))
    XCTAssertFalse(result.componentIDs.contains("x1"))
  }

  func testSiblingsSharingOnlyTheRootAreInTheSameThread() {
    let result = MailThreadLinker.link(
      seeds: [node("s", "s", ["root"])], candidates: [node("sib", "sib", ["root"])])
    XCTAssertEqual(result.linkedKeys, ["sib"])
  }

  func testLinkerIsDeterministic() {
    let seeds = [node("s", "s", ["a", "b"])]
    let candidates = (0..<30).map { node("k\($0)", "m\($0)", $0 % 2 == 0 ? ["a"] : ["b"]) }
    XCTAssertEqual(
      MailThreadLinker.link(seeds: seeds, candidates: candidates),
      MailThreadLinker.link(seeds: seeds, candidates: candidates))
  }

  // MARK: - Identity

  func testIdentityNormalization() {
    XCTAssertEqual(MailIdentity.normalizedMessageID("  <AbC@Host.De> "), "abc@host.de")
    XCTAssertNil(MailIdentity.normalizedMessageID(" <> "))
    XCTAssertEqual(MailIdentity.normalizedSubject("AW: Re:  FWD: Budget   2026"), "budget 2026")
    XCTAssertEqual(MailIdentity.normalizedSubject("Reunion"), "reunion", "only real prefixes strip")
    XCTAssertEqual(MailIdentity.normalizedAddress("Anna <Anna@Example.com>"), "anna@example.com")
    XCTAssertNil(MailIdentity.normalizedAddress("Anna"))
  }

  func testSyntheticIdentityIsStableAndContentDependent() {
    let date = Date(timeIntervalSince1970: 1_800_000_000)
    let first = MailIdentity.syntheticMessageID(sender: "a@x", dateSent: date, text: "hello")
    XCTAssertEqual(
      first, MailIdentity.syntheticMessageID(sender: "a@x", dateSent: date, text: "hello"))
    XCTAssertNotEqual(
      first, MailIdentity.syntheticMessageID(sender: "a@x", dateSent: date, text: "hello!"))
    XCTAssertTrue(MailIdentity.isSynthetic(first))
    XCTAssertFalse(MailIdentity.isSynthetic("abc@x"))
  }

  func testContentHashCoversSubjectSenderAndTextOnly() {
    let hash = MailMessageRecord.contentHash(subject: "s", sender: "f", text: "t")
    XCTAssertEqual(hash.count, 64)
    XCTAssertEqual(hash, MailMessageRecord.contentHash(subject: "s", sender: "f", text: "t"))
    XCTAssertNotEqual(hash, MailMessageRecord.contentHash(subject: "s", sender: "f", text: "t2"))
    XCTAssertNotEqual(hash, MailMessageRecord.contentHash(subject: "st", sender: "f", text: ""))
  }

  func testRecordRoundTripsThroughCodable() throws {
    let record = MailMessageRecord(
      messageID: "a@x", references: ["r@x"], inReplyTo: "r@x", subject: "s", sender: "f",
      recipients: [], dateSent: Date(timeIntervalSince1970: 5), dateReceived: nil,
      mailboxName: nil, text: "t", textTruncated: false, contentHash: "h",
      capturedAt: Date(timeIntervalSince1970: 9), provenance: .viewerVisible)
    let data = try JSONEncoder().encode(record)
    XCTAssertEqual(try JSONDecoder().decode(MailMessageRecord.self, from: data), record)
  }
}
