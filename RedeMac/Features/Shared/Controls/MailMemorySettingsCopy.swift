import Foundation

/// What a settings action was trying to do when the store refused. Picks the actionable wording.
enum MailMemoryAction: Equatable {
  case load, trash, trashAll, restoreThread, restoreAll
}

/// German copy for the Apple Mail and mail-history settings. Pure strings keyed on the stable DTO
/// cases, so the wording lives in one place and tests can pin the honesty rules:
/// - coverage labels only ever describe the referenced messages that were read, never "the whole"
///   or "the latest" thread;
/// - removal is "papierkorb", never "löschen", and never promises freed space;
/// - failures never carry a path or a system error description.
enum MailMemoryCopy {
  // MARK: - Static blocks

  static let retentionCaption =
    "speichert den rohen text der mails, die du in Apple Mail öffnest — nur lokal auf diesem Mac, "
    + "ohne ablaufdatum, bis du ihn selbst entfernst."

  static let connectorDisclosure: [String] = [
    "beim einschalten kann macOS fragen, ob rede Apple Mail steuern darf. ohne diese freigabe "
      + "passiert nichts, und rede startet Mail nie selbst.",
    "gelesen wird nur der thread, der gerade in Apple Mail geöffnet ist — nur lesen. kein "
      + "posteingang-scan, keine anhänge, nichts wird gesendet.",
    "beim diktieren zählt zuerst, was gerade im feld, in der auswahl und im geöffneten thread "
      + "steht. gespeicherte mails sind nur hintergrund.",
    "ohne Apple Mail arbeitet rede wie bisher mit feld und auswahl.",
  ]

  static let historyDisclosure: [String] = [
    "gespeichert wird der thread, den du in Apple Mail geöffnet hast: betreff, absender, datum und "
      + "nachrichtentext. entwürfe, die du gerade schreibst, werden nicht gespeichert.",
    "alles liegt lokal. beim umschreiben kann gespeicherter mail-text als datierter hintergrund "
      + "dienen, unterhalb von feld und thread. im lokalmodus geht nichts an OpenAI; beim "
      + "online-umschreiben kann der erlaubte kontext an OpenAI gehen — wie lange OpenAI anfragen "
      + "aufbewahrt, steuert rede nicht.",
    "die lokale zweckerkennung nutzt diktat und ggf. die art der ziel-app. online kann rede auch "
      + "freigegebenen text aus auswahl und feld für die erkennung nutzen. der mail-verlauf bleibt "
      + "beim umschreiben ein eigener kontext.",
    "bei 2 GB oder 20.000 threads pausiert das speichern. rede löscht oder verdichtet "
      + "nichts von selbst, und nichts läuft ab.",
    "ausschalten stoppt das speichern und das nutzen: rede legt nichts mehr ab und liest beim "
      + "umschreiben nichts aus dem gespeicherten verlauf. schon gespeicherte mails bleiben als "
      + "dateien liegen, bis du sie unter „gespeicherte mails verwalten“ in den papierkorb "
      + "legst — das geht auch bei aus. der schalter ist unabhängig von memory und verlauf.",
  ]

  static let contextDisclosure =
    "nicht jede app gibt ihren text frei. was rede nicht lesen kann, fehlt im kontext — auch wenn "
    + "hier „gelesen“ steht. angezeigt werden nur zahlen, nie text oder fenstertitel."

  // MARK: - Apple Mail permission

  static func automationPillLabel(_ state: MailAutomationState) -> String {
    switch state {
    case .notEnabled: return "aus"
    case .unknown: return "nicht geprüft"
    case .granted: return "verbunden"
    case .denied: return "zugriff fehlt"
    case .mailNotRunning: return "Mail läuft nicht"
    case .unresponsive: return "Mail antwortet nicht"
    }
  }

  static func automationDetail(_ state: MailAutomationState) -> String {
    switch state {
    case .notEnabled:
      return "solange das aus ist, spricht rede nicht mit Apple Mail."
    case .unknown:
      return "noch nicht geprüft. „zugriff prüfen“ liest den stand, ohne dich zu fragen."
    case .granted:
      return "rede darf den geöffneten thread in Apple Mail lesen."
    case .denied:
      return "erlaube rede unter systemeinstellungen › datenschutz & sicherheit › automation › "
        + "Apple Mail."
    case .mailNotRunning:
      return "starte Apple Mail und prüfe erneut. rede startet Mail nie selbst."
    case .unresponsive:
      return "ein früherer zugriff hängt noch in Mail. rede wartet, bis Mail wieder reagiert."
    }
  }

  static let automationPending = "prüfe zugriff … macOS fragt eventuell nach."

  // MARK: - Coverage

  struct CoverageLine: Equatable {
    let title: String
    let detail: String?
  }

  /// App context read through Accessibility. "gelesen" speaks about accessible text only: no source
  /// label promises the whole window, document or thread, and a missing Accessibility grant is
  /// named instead of being left to look like an empty field. Display only; nothing here asks for
  /// a permission.
  static func coverage(_ coverage: ContextCoverage) -> CoverageLine {
    let title: String
    switch coverage.status {
    case .empty: title = "kein text gelesen"
    case .truncated: title = "gekürzt gelesen"
    case .partial: title = "teilweise gelesen"
    case .complete: title = "zugänglicher text gelesen"
    }
    var parts: [String] = []
    if coverage.accessibilityDenied { parts.append("bedienungshilfen für rede nicht erlaubt") }
    switch coverage.source {
    case .focusedFieldOnly: parts.append("nur aktuelles feld")
    case .windowAX: parts.append("fenster")
    case .scopedDocument: parts.append("dokumentbereich um das feld")
    case .selectionOnly: parts.append("nur auswahl")
    case .appleMail: parts.append("aus Apple Mail")
    case .unknown: break
    }
    if coverage.ambiguousRegions { parts.append("mehrere bereiche möglich — nur der um das feld") }
    if coverage.charsKept > 0 { parts.append("\(grouped(coverage.charsKept)) zeichen") }
    if coverage.omittedChars > 0 { parts.append("\(grouped(coverage.omittedChars)) weggelassen") }
    if coverage.secureSkipped > 0 {
      parts.append(
        coverage.secureSkipped == 1
          ? "1 geschütztes feld ausgelassen"
          : "\(coverage.secureSkipped) geschützte felder ausgelassen")
    }
    return CoverageLine(title: title, detail: parts.isEmpty ? nil : parts.joined(separator: " · "))
  }

  /// Mail thread coverage. `closedSet` only means every referenced Message-ID was fetched or
  /// already stored; it says nothing about whether the thread is complete or the latest.
  static func coverage(_ coverage: MailThreadCoverage) -> CoverageLine {
    let read = coverage.fetched + coverage.storedFilled
    var parts: [String] = []
    switch coverage.binding {
    case .composeMatched: parts.append("entwurf vermutet zugeordnet — nur live, nicht gespeichert")
    case .viewerSelected, .unbound: break
    }
    if coverage.storedFilled > 0 {
      parts.append("\(coverage.storedFilled) aus dem gespeicherten verlauf")
    }

    let title: String
    switch coverage.completeness {
    case .closedSet:
      title = "referenzierte nachrichten erfasst (\(read))"
      parts.insert("sagt nichts darüber, ob der verlauf vollständig ist oder neuere folgen", at: 0)
    case .missingReferences:
      let missing = coverage.missingIDs.count
      title =
        missing == 1
        ? "1 referenzierte nachricht fehlt" : "\(missing) referenzierte nachrichten fehlen"
      parts.insert("\(read) erfasst", at: 0)
    case .openedOnly:
      title =
        coverage.fetched > 1
        ? "nur geöffnete nachrichten (\(coverage.fetched)) — verlauf nicht prüfbar"
        : "nur die geöffnete nachricht"
    case .capped:
      title = "verlauf gekürzt (\(coverage.fetched) nachrichten)"
      if coverage.linkedUnread > 0 { parts.append("\(coverage.linkedUnread) verknüpfte ungelesen") }
      let reasons = capReasons(coverage.capReasons)
      if !reasons.isEmpty { parts.append(reasons) }
    case .unavailable:
      let plain = coverage.automation == .granted || coverage.automation == .notEnabled
      title = plain ? "nur auswahl und feld" : automationPillLabel(coverage.automation)
    }
    return CoverageLine(title: title, detail: parts.isEmpty ? nil : parts.joined(separator: " · "))
  }

  private static func capReasons(_ reasons: [MailThreadCoverage.CapReason]) -> String {
    var labels: [String] = []
    for reason in reasons {
      let label: String
      switch reason {
      case .messageCount: label = "nachrichten-limit"
      case .perMessageChars: label = "limit pro nachricht"
      case .totalChars: label = "text-limit"
      case .deadline: label = "zeitlimit"
      case .visibleCeiling: label = "sichtbarer bereich"
      case .partialRead: label = "nur teilweise gelesen"
      }
      if !labels.contains(label) { labels.append(label) }
    }
    return labels.joined(separator: ", ")
  }

  // MARK: - Store failures

  /// Actionable German text for a typed store failure. `nil` for a cancellation: the user (or a
  /// collapse) walked away, so nothing is shown. Never includes a path or a system description.
  static func failure(_ failure: MailMemoryFailure, action: MailMemoryAction) -> String? {
    switch failure {
    case .cancelled:
      return nil
    case .disabled:
      return "der mail-speicher ist gerade gesperrt. öffne die verwaltung erneut."
    case .invalidPath:
      return "der speicherort ist nicht sicher oder nicht erreichbar. rede fasst ihn deshalb nicht an."
    case .invalidRecord:
      switch action {
      case .restoreThread, .restoreAll:
        return "wiederherstellen geht nicht mehr: der eintrag liegt nicht mehr unverändert im "
          + "papierkorb."
      case .trash:
        return "dieser thread ist nicht mehr gespeichert. die liste wurde neu geladen."
      case .trashAll, .load:
        return "ein gespeicherter eintrag ist ungültig. nichts wurde verändert."
      }
    case .ioFailure:
      switch action {
      case .load:
        return "der mail-speicher ließ sich nicht lesen. versuche es gleich noch einmal."
      case .trash, .trashAll, .restoreThread, .restoreAll:
        return "dateizugriff fehlgeschlagen. prüfe, ob der papierkorb erreichbar ist, und "
          + "versuche es erneut."
      }
    case .corrupt:
      return "gespeicherte daten sind beschädigt. die liste kann unvollständig sein."
    case .restoreConflict:
      if action == .restoreAll {
        return "es sind schon wieder mails gespeichert. lege sie zuerst mit „alle in den "
          + "papierkorb“ weg, dann lässt sich der ältere bestand zurückholen."
      }
      return "zu diesem thread gibt es inzwischen neuere daten. wiederherstellen würde sie "
        + "überschreiben, deshalb bricht rede ab."
    case .confirmationRequired:
      return "bestätigung fehlt. es wurde nichts verändert."
    }
  }

  // MARK: - Numbers

  static func threadCount(_ count: Int) -> String {
    count == 1 ? "1 thread" : "\(grouped(count)) threads"
  }

  static func messageCount(_ count: Int) -> String {
    count == 1 ? "1 nachricht" : "\(grouped(count)) nachrichten"
  }

  /// Decimal units like Finder, German decimal comma. Pure so tests do not depend on locale.
  static func byteCount(_ bytes: Int64) -> String {
    let value = Double(max(0, bytes))
    if value < 1_000 { return "\(Int(value)) B" }
    if value < 1_000_000 { return "\(oneDecimal(value / 1_000)) KB" }
    if value < 1_000_000_000 { return "\(oneDecimal(value / 1_000_000)) MB" }
    return "\(oneDecimal(value / 1_000_000_000)) GB"
  }

  private static func oneDecimal(_ value: Double) -> String {
    let tenths = Int((value * 10).rounded())
    return "\(tenths / 10),\(tenths % 10)"
  }

  /// 20000 → "20.000".
  static func grouped(_ number: Int) -> String {
    let digits = Array(String(abs(number)))
    var result = ""
    for (offset, digit) in digits.enumerated() {
      if offset > 0, (digits.count - offset) % 3 == 0 { result.append(".") }
      result.append(digit)
    }
    return number < 0 ? "-" + result : result
  }

  /// First two participants, then "+N". Empty when the thread carries none.
  static func participantsLine(_ participants: [String]) -> String {
    var seen = Set<String>()
    let unique = participants.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    guard !unique.isEmpty else { return "" }
    let shown = unique.prefix(2).joined(separator: ", ")
    return unique.count > 2 ? "\(shown) +\(unique.count - 2)" : shown
  }
}
