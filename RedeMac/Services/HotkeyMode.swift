enum HotkeyMode: String, Codable, Sendable, CaseIterable, Identifiable {
  case hold  // Hold to record, release to stop.
  case toggle  // Press same shortcut again to finish; other mode shortcuts are rejected while busy.

  var id: String { rawValue }

  var displayName: String {
    switch self {
    case .hold: return "halten"
    case .toggle: return "umschalten"
    }
  }

  var description: String {
    switch self {
    case .hold: return "tasten halten zum aufnehmen, loslassen zum stoppen."
    case .toggle:
      return "einmal drücken zum starten, gleicher shortcut beendet. andere modi warten."
    }
  }
}
