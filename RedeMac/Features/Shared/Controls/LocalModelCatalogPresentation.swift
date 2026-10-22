import Foundation

/// Pure presentation of the bundled GGUF catalog for the models hub: grouping, the facts line, the
/// hardware fit line, evidence statements and disabled-reason copy. It never reads the legacy
/// catalog sort rank, never selects or adopts a model and makes no quality claim — every statement
/// is either a catalog fact, an estimate that says so, or the recorded evidence of one exact
/// artifact.
enum LocalModelCatalogPresentation {
  typealias Model = LlamaCppModelCatalog.Model

  // MARK: - Grouping

  /// Not-installed bundled models, split for display. Installed models are never part of a group:
  /// they sit above these in their own, always-visible list.
  struct Groups: Equatable {
    /// Current generations that fit this Mac, in `LlamaCppModelCatalog.displayOrdered` order.
    var current: [Model] = []
    /// Older generations that fit this Mac.
    var older: [Model] = []
    /// Models whose estimated runtime RAM exceeds what this Mac can use safely.
    var tooLarge: [Model] = []
  }

  static func groups(
    installedIDs: Set<String>, system: SystemCapabilities,
    catalog: [Model] = LlamaCppModelCatalog.models
  ) -> Groups {
    let currentIDs = Set(LlamaCppModelCatalog.currentModels.map(\.id))
    var groups = Groups()
    for model in LlamaCppModelCatalog.displayOrdered(catalog.filter { !installedIDs.contains($0.id) }) {
      if system.fit(forRuntimeRAMGB: model.estimatedRuntimeRAMGB) == .tooLarge {
        groups.tooLarge.append(model)
      } else if currentIDs.contains(model.id) {
        groups.current.append(model)
      } else {
        groups.older.append(model)
      }
    }
    return groups
  }

  // MARK: - Facts

  /// `Gemma · generation 4 · 12B · Q4_0 · 7,2 GB · Apache-2.0`. Fields that are unknown are left out,
  /// not replaced by a guess; parameters and quantization are skipped when the title already says
  /// them.
  static func facts(for model: Model) -> String {
    var parts: [String] = []
    if let meta = LlamaCppModelPresentationMetadata.metadata(forModelID: model.id) {
      parts.append(meta.family)
      parts.append("generation \(meta.generation)")
    }
    for value in [model.parameterSize, model.quantization]
    where value != "—" && !value.isEmpty && !model.displayName.contains(value) {
      parts.append(value)
    }
    if model.sizeBytes > 0 { parts.append(sizeText(forBytes: model.sizeBytes)) }
    if model.licenseName != "—" { parts.append(model.licenseName) }
    return parts.joined(separator: " · ")
  }

  /// `quelle ggml-org/gemma-4-12B-it-GGUF · katalogstand 22.10.2026`. The source is the Hugging Face
  /// repository of the download URL; the date is the catalog metadata date of a bundled entry
  /// (`katalogstand unbekannt` for legacy rows, left out for models outside the bundled catalog) —
  /// never a release or „added“ date. nil when neither part is known.
  static func sourceLine(for model: Model) -> String? {
    var parts: [String] = []
    if let repository = model.repository { parts.append("quelle \(repository)") }
    if let meta = LlamaCppModelPresentationMetadata.metadata(forModelID: model.id) {
      parts.append(meta.catalogDate.map { "katalogstand \(germanDate($0))" } ?? "katalogstand unbekannt")
    }
    return parts.isEmpty ? nil : parts.joined(separator: " · ")
  }

  /// `2026-10-22` → `22.10.2026`. Anything that is not an ISO day is returned unchanged.
  static func germanDate(_ iso: String) -> String {
    let parts = iso.split(separator: "-")
    guard parts.count == 3, parts[0].count == 4 else { return iso }
    return "\(parts[2]).\(parts[1]).\(parts[0])"
  }

  static func sizeText(forBytes bytes: Int64) -> String {
    if bytes <= 0 { return "größe unbekannt" }
    if bytes < 1_000_000_000 { return "\(max(1, Int((Double(bytes) / 1_000_000).rounded()))) MB" }
    return SystemCapabilities.formatGB(Double(bytes) / 1_000_000_000)
  }

  // MARK: - Fit and budget

  /// `passt gut für deine 48 GB · ~10,5 GB RAM (geschätzt)`. A model without a RAM estimate (custom
  /// URL) says so instead of showing a made-up number.
  static func fitLine(for model: Model, system: SystemCapabilities) -> String {
    guard model.estimatedRuntimeRAMGB > 0 else { return "ram-bedarf unbekannt" }
    let verdict: String
    switch system.fit(forRuntimeRAMGB: model.estimatedRuntimeRAMGB) {
    case .comfortable: verdict = "passt gut"
    case .tight: verdict = "passt knapp"
    case .tooLarge: verdict = "zu groß"
    }
    let ram = SystemCapabilities.formatGB(model.estimatedRuntimeRAMGB)
    return "\(verdict) für deine \(system.formattedRAM) · ~\(ram) RAM (geschätzt)"
  }

  static func fit(for model: Model, system: SystemCapabilities) -> SystemCapabilities.Fit? {
    guard model.estimatedRuntimeRAMGB > 0 else { return nil }
    return system.fit(forRuntimeRAMGB: model.estimatedRuntimeRAMGB)
  }

  /// Why `laden` is disabled; nil when the download fits the free disk.
  static func loadDisabledReason(for model: Model, system: SystemCapabilities) -> String? {
    guard !system.diskFits(downloadGB: model.downloadGB) else { return nil }
    let needed = SystemCapabilities.formatGB(model.downloadGB + 2.0)
    return "braucht \(needed) frei (frei: \(system.formattedFreeDisk))"
  }

  /// `eingabelänge in tokens: bis 6.016 (geschätzt)`. Only where one exact artifact already has a
  /// recorded value; every other model shows nothing.
  static func tokenBudgetLine(for model: Model, system: SystemCapabilities) -> String? {
    guard let record = model.rewriteBenchmark else { return nil }
    let budget = record.budget(for: model.id, capabilities: system)
    let basis: String
    switch budget.evidence {
    case .measured: basis = "gemessen"
    case .estimated: basis = "geschätzt"
    }
    return "eingabelänge in tokens: bis \(groupedNumber(budget.maxPromptTokens)) (\(basis))"
  }

  static func groupedNumber(_ value: Int) -> String {
    let digits = String(abs(value))
    var result = ""
    for (index, character) in digits.reversed().enumerated() {
      if index > 0, index % 3 == 0 { result.append(".") }
      result.append(character)
    }
    return (value < 0 ? "-" : "") + String(result.reversed())
  }

  // MARK: - Evidence

  /// What the neutral evidence pill of a row says. Three separate statements exist (file check,
  /// rewrite cases, recommendation); this is the first. Never green, never a quality verdict.
  struct VerificationPill: Equatable {
    let label: String
    let help: String
  }

  static func verificationPill(for model: Model) -> VerificationPill? {
    switch model.verification {
    case .loadTested(let build, let date):
      return VerificationPill(
        label: "lädt und läuft · llama.cpp \(build) · \(germanDate(date)) · kein qualitätsurteil",
        help: "genau diese datei lud und lief mit llama.cpp \(build) am \(germanDate(date)). "
          + "historischer nachweis — keine mindestversion und kein qualitätsurteil.")
    case .unverified:
      guard LlamaCppModelCatalog.currentModels.contains(where: { $0.id == model.id }) else {
        return nil  // legacy and custom rows: nothing new is claimed
      }
      return VerificationPill(
        label: "nicht lokal geprüft",
        help: "für diese datei hat rede keinen protokollierten lade- und lauf-nachweis.")
    }
  }

  /// The second statement: the synthetic rewrite cases of this exact artifact, shown whether or not
  /// they were accepted. nil when no record exists.
  static func rewriteCasesLine(for model: Model) -> String? {
    guard let record = model.rewriteBenchmark else { return nil }
    var line =
      "\(record.passedCases) von \(record.totalCases) synthetischen fällen bestanden"
      + " · llama.cpp \(record.runtimeBuild) · \(germanDate(record.date))"
      + " · nur dieser kleine test, auf einem Mac mit M3 Max und 48 GB"
    if !record.canRecommend { line += " · nicht als empfehlung übernommen" }
    return line
  }

  // MARK: - Recommendation

  struct Recommendation: Equatable {
    let model: Model
    /// The recorded evidence the recommendation rests on. Never empty.
    let basis: String
  }

  /// The third statement. Absent unless the catalog holds accepted evidence for an exact current
  /// artifact that fits this Mac and its free disk — and then it always carries its basis.
  static func recommendation(
    system: SystemCapabilities, installedIDs: Set<String>
  ) -> Recommendation? {
    guard let model = system.recommendedModel(), !installedIDs.contains(model.id),
      let record = model.rewriteBenchmark, record.canRecommend
    else { return nil }
    let basis =
      "\(record.passedCases) von \(record.totalCases) synthetischen fällen bestanden"
      + " · llama.cpp \(record.runtimeBuild) · \(germanDate(record.date))"
    return Recommendation(model: model, basis: basis)
  }
}
