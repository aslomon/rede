import AppKit
import SwiftUI

// MARK: - Brand mark

/// Small rede brand mark (the menu-bar bars), tinted to the foreground colour. Loaded from the
/// bundled `menubar_icon` resource via NSImage (it is not in an asset catalog, so `Image("…")` can't
/// find it). Used in the popover AND window headers for a consistent brand anchor.
struct BrandMark: View {
  var size: CGFloat = 15

  var body: some View {
    Image(nsImage: NSImage(named: "menubar_icon") ?? NSImage())
      .resizable()
      .renderingMode(.template)
      .aspectRatio(contentMode: .fit)
      .frame(width: size, height: size)
      .foregroundStyle(.primary)
      .accessibilityHidden(true)
  }
}

/// The rede wordmark: lowercase "rede" in SF Rounded bold + an oversized brand accent dot —
/// "rede." IS the name. The dot is a drawn circle (bigger and bolder than a typographic period),
/// lime on dark surfaces and violet on light (lime washes out on white) — see RedeBrand.dotColor.
struct Wordmark: View {
  var size: CGFloat = 16
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: size * 0.07) {
      Text("rede")
        .font(.system(size: size, weight: .bold, design: .rounded))
        .foregroundStyle(.primary)
      Circle()
        .fill(RedeBrand.dotColor(colorScheme))
        .frame(width: size * 0.30, height: size * 0.30)
        // Sit the dot on the text baseline (a period rests there too).
        .alignmentGuide(.firstTextBaseline) { dimension in dimension[.bottom] }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("rede")
  }
}

// MARK: - Root router

struct MenuBarView: View {
  @Bindable var appState: AppState

  @State private var visiblePage: PopoverPage = .main

  private static let pageAnimation = Animation.easeInOut(duration: 0.16)

  var body: some View {
    ZStack(alignment: .top) {
      pageContent(for: visiblePage)
        .id(visiblePage)
        .frame(maxWidth: .infinity, alignment: .top)
        .redeTransition(.opacity)
    }
    .clipped()
    // The SwiftUI root width IS the popover width (it overrides NSPopover.contentSize). Width stays
    // at the compact 410; the dense settings page just gets more HEIGHT so more fits before scrolling.
    .frame(width: 410)
    .frame(minHeight: visiblePage == .settings ? 600 : 0, alignment: .top)
    // Popover surface: the native `.popover` material so the body matches the NSPopover-drawn
    // arrow ("Spitze") exactly — `.glassEffect` only covered the body, leaving the arrow a
    // different shade. See PopoverBackdrop.
    .popoverSurface()
    // rede voice: SF Rounded across the popover for a young, friendly tone. Monospaced runs
    // (hotkeys, paths) opt out explicitly with .monospaced, so they are unaffected.
    .fontDesign(.rounded)
    .tint(RedeBrand.violet)
    .onAppear { visiblePage = appState.page }
    .onChange(of: appState.page) { _, newPage in
      guard newPage != visiblePage else { return }
      withRedeAnimation(Self.pageAnimation) {
        visiblePage = newPage
      }
    }
  }

  @ViewBuilder
  private func pageContent(for page: PopoverPage) -> some View {
    switch page {
    case .main:
      MainPageView(appState: appState)
    case .settings:
      SettingsPageView(appState: appState)
    case .workflow:
      WorkflowPageView(appState: appState)
    }
  }

}

// MARK: - Main Page

private struct MainPageView: View {
  @Bindable var appState: AppState
  @Environment(\.colorScheme) private var colorScheme

  // MARK: Namespace for workflow row glass morphing (spec change #6)
  @Namespace private var rowNamespace

  var body: some View {
    VStack(spacing: 0) {
      headerBand
      WorkflowActivityStatus(
        appState: appState,
        lockNote: ProcessingPath.selectorIsLocked(during: appState.currentPhase)
          ? ProcessingPath.selectorLockedHint : nil,
        inset: MenuBarTokens.pageGutter)

      if RedeInstallLocationService.shouldOfferMoveToApplications {
        installHintBanner
          .padding(.horizontal, 16)
          .padding(.top, 12)
          .padding(.bottom, 6)
      }

      if !appState.accessibilityPermissionGranted {
        accessibilityHintBanner
          .padding(.horizontal, 16)
          .padding(.top, 12)
          .padding(.bottom, 6)
      }

      if !appState.mainPageReadinessIssues.isEmpty {
        readinessHintBanner
          .padding(.horizontal, 16)
          .padding(.top, 12)
          .padding(.bottom, 6)
      }

      workflowList
        .padding(.vertical, 2)

      // Recent dictations live between the workflow rows and the footer. Renders nothing when
      // there is no data, so the popover stays pixel-identical for users without history.
      RecentDictationsSection(appState: appState)

      // Model management lives in the models hub (gear → modelle → öffnen); the start page carries
      // only the compact provider selector in its header.
      AppFooter(appState: appState)
    }
  }

  // MARK: Header

  /// Brand on the left, the one global provider choice and the settings gear on the right. The
  /// brand mark and the gear sit on the same column as the mode tiles and keycaps below, so header
  /// and modes read as one surface; nothing between header and modes competes with them.
  private var headerBand: some View {
    VStack(spacing: 0) {
      HStack(spacing: 7) {
        BrandMark()
        Wordmark(size: 16)

        Spacer(minLength: 8)

        // Same binding and lock as the models hub; a locked workflow explains itself in the
        // activity line below.
        ProcessingPathPicker(appState: appState, style: .compact)

        Button {
          appState.openSettings()
        } label: {
          ZStack(alignment: .topTrailing) {
            // gearshape (not "gear") — one symbol per concept, matches the system tab icon.
            Image(systemName: "gearshape")
              .accessibilityHidden(true)

            if !appState.accessibilityPermissionGranted {
              Circle()
                .fill(Color.orange)
                .frame(width: 6, height: 6)
                .offset(x: -4, y: 4)
            } else if appState.updateService.availableUpdateVersion != nil {
              // Quiet update cue on the gear (blue = download, per design tokens).
              Circle()
                .fill(Color.blue)
                .frame(width: 6, height: 6)
                .offset(x: -4, y: 4)
            }
          }
        }
        .buttonStyle(PopoverIconButtonStyle(.quiet))
        .help(gearHelp)
        .accessibilityLabel(gearHelp)
      }
      .padding(.horizontal, MenuBarTokens.pageGutter)
      .padding(.top, 12)
      .padding(.bottom, appState.isConfigured ? 12 : 8)

      // Setup CTA only in the unconfigured state; the configured "Bereit" pill now sits inline above.
      if !appState.isConfigured {
        unconfiguredStatusLine
          .padding(.bottom, 12)
      }
    }
    .background(MenuBarTokens.headerBand(colorScheme: colorScheme))
  }

  /// Names every cue the gear dot can carry — the dot itself shows only the most urgent one
  /// (rights, orange, before an update, blue).
  private var gearHelp: String {
    var parts = ["einstellungen"]
    if !appState.accessibilityPermissionGranted { parts.append("bedienungshilfen fehlen") }
    if appState.updateService.availableUpdateVersion != nil { parts.append("update verfügbar") }
    return parts.joined(separator: " — ")
  }

  // MARK: Status lines

  // Spec change #5: Remove the three-line body Text paragraph; keep icon circle, headline, button
  private var unconfiguredStatusLine: some View {
    VStack(spacing: 10) {
      ZStack {
        Circle()
          .fill(MenuBarTokens.tintFill(.orange, colorScheme: colorScheme))
          .frame(width: 40, height: 40)
        Image(systemName: "key.fill")
          .font(.system(size: 16, weight: .medium))
          .foregroundStyle(.orange)
          .accessibilityHidden(true)
      }

      Text("einrichtung nötig")
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(.primary)

      Button {
        NotificationCenter.default.post(name: .openOnboardingWindow, object: nil)
      } label: {
        Label("einrichten", systemImage: "sparkles")
      }
      .buttonStyle(PopoverActionButtonStyle(.primary))
    }
  }

  // MARK: Banners

  // Spec change #3: .liquidGlassInfoBanner(accent: .orange) replaces manual tintFill + strokeBorder
  private var accessibilityHintBanner: some View {
    HStack(alignment: .top, spacing: 10) {
      Image(systemName: "hand.raised.fill")
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(.orange)
        .frame(width: 18, height: 18)
        .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: 3) {
        Text("einfügen braucht bedienungshilfen.")
          .font(.system(size: 11.5, weight: .semibold))
          .foregroundStyle(.primary)

        Text("nach updates kann macOS die freigabe neu verlangen.")
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }

      Spacer(minLength: 0)

      Button("öffnen") {
        appState.requestAccessibilityPermission()
      }
      .buttonStyle(PopoverActionButtonStyle(.warning))
    }
    .padding(10)
    .liquidGlassInfoBanner(accent: .orange)
  }

  // Spec change #3: same treatment for installHintBanner
  private var installHintBanner: some View {
    HStack(alignment: .top, spacing: 10) {
      Image(systemName: "externaldrive.badge.plus")
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(.orange)
        .frame(width: 18, height: 18)
        .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: 3) {
        Text("für sauberen anmeldestart nach /Applications verschieben.")
          .font(.system(size: 11.5, weight: .semibold))
          .foregroundStyle(.primary)

        Text("sonst entstehen leichter doppelte login-items oder uneinheitliche updates.")
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }

      Spacer(minLength: 0)

      Button("prüfen") {
        appState.openSettings(tab: 4)
      }
      .buttonStyle(PopoverActionButtonStyle(.warning))
    }
    .padding(10)
    .liquidGlassInfoBanner(accent: .orange)
  }

  private var readinessHintBanner: some View {
    let issues = appState.mainPageReadinessIssues
    return HStack(alignment: .top, spacing: 10) {
      Image(systemName: "exclamationmark.triangle.fill")
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(.orange)
        .frame(width: 18, height: 18)
        .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: 4) {
        Text("modell oder zugang fehlt.")
          .font(.system(size: 11.5, weight: .semibold))
          .foregroundStyle(.primary)

        ForEach(issues.prefix(2)) { issue in
          Text(issue.message)
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }

        if issues.count > 2 {
          Text("+ \(issues.count - 2) weitere hinweise")
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)
        }
      }

      Spacer(minLength: 0)

      Button("modelle") {
        appState.openSettings(tab: 1)
      }
      .buttonStyle(PopoverActionButtonStyle(.warning))
    }
    .padding(10)
    .liquidGlassInfoBanner(accent: .orange)
  }

  // MARK: Workflow list (spec change #6)
  //
  // ForEach wrapped in GlassEffectContainerView for adjacent-row morphing on macOS 26.
  // rowNamespace is passed down so .glassEffectID works across all rows.

  private var workflowList: some View {
    GlassEffectContainerView(spacing: 0, axis: .vertical) {
      ForEach(appState.mainMenuModeConfigs) { config in
        let enabled = appState.isWorkflowAvailable(config)
        WorkflowRowView(
          type: config.slot,
          enabled: enabled,
          customName: appState.displayName(for: config),
          subtitle: appState.workflowSubtitle(for: config),
          hotkeyLabel: appState.hotkeyLabel(for: config.id),
          namespace: rowNamespace
        ) {
          appState.startModeFromPopover(config.id)
        }
      }
    }
  }
}

// MARK: - Settings Page

private struct SettingsPageView: View {
  @Bindable var appState: AppState
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Button {
          appState.page = .main
        } label: {
          Label("zurück", systemImage: "chevron.left")
        }
        .buttonStyle(PopoverActionButtonStyle(.quiet))

        Spacer()

        HStack(spacing: 6) {
          BrandMark(size: 13)
          Text("einstellungen")
            .font(.system(size: 12, weight: .semibold))
        }

        Spacer()
        settingsQuickAction
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
      .background(MenuBarTokens.headerBand(colorScheme: colorScheme))

      WorkflowActivityStatus(appState: appState)
      SettingsContentView(appState: appState)

      Spacer(minLength: 0)

      AppFooter(appState: appState)
    }
  }

  @ViewBuilder
  private var settingsQuickAction: some View {
    if !appState.accessibilityPermissionGranted {
      Button {
        appState.requestAccessibilityPermission()
      } label: {
        Label("rechte", systemImage: "hand.raised")
      }
      .buttonStyle(PopoverActionButtonStyle(.warning))
    } else {
      Color.clear.frame(width: 58, height: 18)
    }
  }
}

// MARK: - Workflow Page

private struct WorkflowPageView: View {
  @Bindable var appState: AppState
  // Spec change #10: colorScheme needed for headerBand
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    VStack(spacing: 0) {
      if let workflow = appState.activeWorkflow {
        workflowHeader(workflow: workflow)

        switch workflow.type {
        case .transcription, .localTranscription:
          if let w = workflow as? TranscriptionWorkflow {
            TranscriptionActiveView(workflow: w, copyOnly: appState.lastRunWasCopyOnly)
          }
        case .textImprover:
          if let w = workflow as? TextImprovementWorkflow {
            TextImproverActiveView(
              workflow: w, copyOnly: appState.lastRunWasCopyOnly,
              fallbackNote: appState.lastRewriteFallbackNote,
              routingNote: appState.lastRoutingNote)
          }
        case .dampfAblassen:
          if let w = workflow as? DampfAblassenWorkflow {
            DampfAblassenActiveView(
              workflow: w, copyOnly: appState.lastRunWasCopyOnly,
              fallbackNote: appState.lastRewriteFallbackNote,
              routingNote: appState.lastRoutingNote)
          }
        case .emojiText:
          if let w = workflow as? EmojiTextWorkflow {
            EmojiTextActiveView(
              workflow: w, copyOnly: appState.lastRunWasCopyOnly,
              fallbackNote: appState.lastRewriteFallbackNote,
              routingNote: appState.lastRoutingNote)
          }
        }

        if case .done = workflow.phase, workflow.didTruncateAtMaxDuration {
          truncationBanner
        }

        Spacer(minLength: 0)

        AppFooter(appState: appState)
      }
    }
  }

  // Spec change #10: .semibold size 13, headerBand background, Divider, accent on icon
  private func workflowHeader(workflow: any Workflow) -> some View {
    HStack {
      Button {
        appState.resetCurrentWorkflow()
      } label: {
        Label("zurück", systemImage: "chevron.left")
      }
      .buttonStyle(PopoverActionButtonStyle(.quiet))

      Spacer()

      HStack(spacing: 5) {
        Image(systemName: workflow.type.icon)
          .font(.system(size: 11))
          .accessibilityHidden(true)
          // Accent colour explicitly set — not overridden by .primary
          .foregroundStyle(workflow.type.accentColorValue)
        Text(appState.displayName(for: workflow.type))
          // Spec change #10: .semibold weight, size 13
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(.primary)
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .background(MenuBarTokens.headerBand(colorScheme: colorScheme))
  }

  // Spec change #11: .liquidGlassInfoBanner(accent: .orange) replaces manual padding+background+overlay
  private var truncationBanner: some View {
    let minutes = Int(AudioRecorder.maxRecordingDuration / 60)
    return HStack(alignment: .top, spacing: 6) {
      Image(systemName: "clock.badge.exclamationmark")
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(.orange)
        .accessibilityHidden(true)
      Text(
        "aufnahme war zu lang und wurde nach \(minutes) Min automatisch gestoppt. "
          + "nur der anfang wurde übernommen."
      )
      .font(.system(size: 10.5))
      .foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
    }
    .padding(10)
    .liquidGlassInfoBanner(accent: .orange)
    .padding(.horizontal, 16)
    .padding(.bottom, 8)
  }
}

// MARK: - Shared footer (used on all pages)

/// Quiet footer: status left, optional update hint and a text-only quit affordance right.
/// The update button is the popover's secondary entry into the updater (primary lives in
/// Einstellungen → System → Updates); it appears only while a gentle update reminder waits.
private struct AppFooter: View {
  @Bindable var appState: AppState

  /// Stateless on purpose: it only reads the observable service, so a fresh one per render is fine.
  private var updates: UpdateSettingsModel {
    UpdateSettingsModel(
      service: appState.updateService, isBusy: { appState.updateService.isBusy() })
  }

  /// „läuft“ only while nothing is missing — no model, no key, no accessibility right. Otherwise
  /// one calm „eingeschränkt“, so a ready signal never sits next to a not-ready banner.
  private var footerStatusPill: RedeStatusPill {
    let isComplete =
      appState.mainPageReadinessIssues.isEmpty && appState.accessibilityPermissionGranted
    return isComplete
      ? RedeStatusPill(state: .ready, label: "läuft")
      : RedeStatusPill(state: .warning, label: "eingeschränkt")
  }

  var body: some View {
    HStack(spacing: 8) {
      if appState.isConfigured {
        footerStatusPill
      }

      Spacer()

      // `.available` opens the update UI; `.staged` installs (a check is a no-op there).
      if let hint = updates.footerHint {
        Button(hint.label) {
          updates.performFooterHint()
        }
        .buttonStyle(PopoverActionButtonStyle(.primary))
        .disabled(!hint.isEnabled)
        .help(hint.help)
      }

      Button("beenden") {
        NSApplication.shared.terminate(nil)
      }
      .buttonStyle(FooterTextButtonStyle())
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 8)
  }
}

/// Text-only tertiary affordance for deliberately quiet actions (footer "beenden",
/// "alle anzeigen" in the recents section) — the sanctioned exception to the fill/stroke rule.
struct FooterTextButtonStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 10.5, weight: .medium))
      .foregroundStyle(.tertiary)
      .padding(.horizontal, 2)
      .padding(.vertical, 4)
      .contentShape(Rectangle())
      .opacity(isEnabled ? (configuration.isPressed ? 0.55 : 1) : 0.4)
      .redeAnimation(.easeOut(duration: 0.1), value: configuration.isPressed)
  }
}

// MARK: - Subtle Button Style

struct SubtleButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .opacity(configuration.isPressed ? 0.5 : 1.0)
      .redeAnimation(.easeOut(duration: 0.1), value: configuration.isPressed)
  }
}

// MARK: - Shared recording body (deduplicates 4 identical copies)

/// Reusable recording affordance: waveform + stop button + hint.
/// Extracted from the 4 identical `recordingView` closures in the original file.
private struct RecordingBodyView: View {
  let audioLevel: Float
  let onStop: () -> Void

  var body: some View {
    VStack(spacing: 16) {
      Spacer().frame(height: 20)

      WaveformView(audioLevel: audioLevel, isRecording: true)
        .frame(height: 44)
        .padding(.horizontal, 24)

      // Spec change #13: GlassActionButtonStyle on macOS 26; existing Circle+RoundedRect
      // construction lives inside GlassActionButtonStyle's macOS 14–25 fallback path.
      Button(action: onStop) {
        ZStack {
          Circle()
            .strokeBorder(.primary.opacity(0.2), lineWidth: 1.5)
            .frame(width: 44, height: 44)
          RoundedRectangle(cornerRadius: 3)
            .fill(.primary.opacity(0.7))
            .frame(width: 14, height: 14)
        }
      }
      .buttonStyle(GlassActionButtonStyle())
      .keyboardShortcut(.return, modifiers: [])
      // Spec change #13: accessibilityLabel verified present
      .accessibilityLabel("Aufnahme beenden")

      VStack(spacing: 4) {
        Text("läuft … ich hör zu. klick zum stoppen.")
          .font(.system(size: 11))
          .foregroundStyle(.secondary)

        Text("enter = beenden · esc = abbrechen")
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
      }

      Spacer().frame(height: 8)
    }
  }
}

// MARK: - Transcription Active View

struct TranscriptionActiveView: View {
  @Bindable var workflow: TranscriptionWorkflow
  var copyOnly: Bool = false

  var body: some View {
    VStack(spacing: 0) {
      switch workflow.phase {
      case .idle, .running:
        if workflow.isRecording {
          RecordingBodyView(audioLevel: workflow.audioLevel) { workflow.stop() }
        } else {
          processingView(message: "wird transkribiert …")
        }

      case .done(let text):
        autoPasteView(text: text, copyOnly: copyOnly)

      case .variantChoice:
        variantChoicePopoverHint()

      case .error(let msg):
        errorView(message: msg) {
          workflow.reset()
          workflow.start()
        }
      }
    }
    .padding(.horizontal, 16)
    .padding(.bottom, 16)
  }
}

// MARK: - Text Improver Active View

struct TextImproverActiveView: View {
  @Bindable var workflow: TextImprovementWorkflow
  var copyOnly: Bool = false
  var fallbackNote: String?
  /// What Automatik did in this run; nil when it did not run.
  var routingNote: PurposeRoutingNote?

  var body: some View {
    VStack(spacing: 0) {
      switch workflow.phase {
      case .idle, .running:
        if workflow.isRecording {
          RecordingBodyView(audioLevel: workflow.audioLevel) { workflow.stop() }
        } else {
          processingSpinner(phase: workflow.phase)
        }

      case .done(let text):
        autoPasteView(
          text: text, copyOnly: copyOnly, fallbackNote: fallbackNote, routingNote: routingNote)

      case .variantChoice:
        variantChoicePopoverHint()

      case .error(let msg):
        errorView(message: msg) {
          workflow.reset()
          workflow.start()
        }
      }
    }
    .padding(.horizontal, 16)
    .padding(.bottom, 16)
  }
}

// MARK: - Rage Mode Active View

struct DampfAblassenActiveView: View {
  @Bindable var workflow: DampfAblassenWorkflow
  var copyOnly: Bool = false
  var fallbackNote: String?
  /// What Automatik did in this run; nil when it did not run.
  var routingNote: PurposeRoutingNote?

  var body: some View {
    VStack(spacing: 0) {
      switch workflow.phase {
      case .idle, .running:
        if workflow.isRecording {
          RecordingBodyView(audioLevel: workflow.audioLevel) { workflow.stop() }
        } else {
          processingSpinner(phase: workflow.phase)
        }

      case .done(let text):
        autoPasteView(
          text: text, copyOnly: copyOnly, fallbackNote: fallbackNote, routingNote: routingNote)

      case .variantChoice:
        variantChoicePopoverHint()

      case .error(let msg):
        errorView(message: msg) {
          workflow.reset()
          workflow.start()
        }
      }
    }
    .padding(.horizontal, 16)
    .padding(.bottom, 16)
  }
}

// MARK: - Emoji Text Active View

struct EmojiTextActiveView: View {
  @Bindable var workflow: EmojiTextWorkflow
  var copyOnly: Bool = false
  var fallbackNote: String?
  /// What Automatik did in this run; nil when it did not run.
  var routingNote: PurposeRoutingNote?

  var body: some View {
    VStack(spacing: 0) {
      switch workflow.phase {
      case .idle, .running:
        if workflow.isRecording {
          RecordingBodyView(audioLevel: workflow.audioLevel) { workflow.stop() }
        } else {
          processingSpinner(phase: workflow.phase)
        }

      case .done(let text):
        autoPasteView(
          text: text, copyOnly: copyOnly, fallbackNote: fallbackNote, routingNote: routingNote)

      case .variantChoice:
        variantChoicePopoverHint()

      case .error(let msg):
        errorView(message: msg) {
          workflow.reset()
          workflow.start()
        }
      }
    }
    .padding(.horizontal, 16)
    .padding(.bottom, 16)
  }
}

// MARK: - Shared result / error views (free functions — no self capture needed)

private func processingView(message: String) -> some View {
  VStack(spacing: 12) {
    Spacer().frame(height: 24)
    ProgressView()
      .scaleEffect(0.7)
      .controlSize(.small)
    Text(message)
      .font(.system(size: 11.5))
      .foregroundStyle(.secondary)
    Spacer().frame(height: 24)
  }
}

/// Indeterminate spinner shown while a rewrite workflow is processing.
@ViewBuilder
private func processingSpinner(phase: WorkflowPhase) -> some View {
  VStack(spacing: 12) {
    Spacer().frame(height: 24)
    ProgressView()
      .scaleEffect(0.7)
      .controlSize(.small)
    if case .running(let msg) = phase {
      Text(msg)
        .font(.system(size: 11.5))
        .foregroundStyle(.secondary)
        .lineLimit(nil)
        .fixedSize(horizontal: false, vertical: true)
    }
    Spacer().frame(height: 24)
  }
}

private func autoPasteView(
  text: String, copyOnly: Bool = false, fallbackNote: String? = nil,
  routingNote: PurposeRoutingNote? = nil
) -> some View {
  _AutoPasteView(
    text: text, copyOnly: copyOnly, fallbackNote: fallbackNote, routingNote: routingNote)
}

private func variantChoicePopoverHint() -> some View {
  VStack(spacing: 12) {
    Spacer().frame(height: 20)
    Image(systemName: "square.split.2x1")
      .font(.system(size: 24, weight: .semibold))
      .foregroundStyle(.secondary)
      .accessibilityHidden(true)
    Text("version in der pille wählen")
      .font(.system(size: 13, weight: .semibold))
    Text("kommt erst nach deiner auswahl rein.")
      .font(.system(size: 11))
      .foregroundStyle(.secondary)
    Spacer().frame(height: 12)
  }
}

private struct _AutoPasteView: View {
  let text: String
  /// When the auto-paste couldn't run (no target / focus race lost), the text is only on the
  /// clipboard — show the manual-paste hint in orange instead of the green "Eingefügt".
  var copyOnly: Bool = false
  /// Quiet one-line note when this run fell back to a different rewrite model (B6). `nil` = hidden.
  var fallbackNote: String?
  /// Quiet one-line note of what Automatik did (E-Mail/Prompt modes only). `nil` = hidden.
  var routingNote: PurposeRoutingNote?
  @Environment(\.colorScheme) private var colorScheme

  private var accent: Color { copyOnly ? .orange : .green }
  private var iconName: String {
    copyOnly ? "doc.on.clipboard.fill" : "checkmark.circle.fill"
  }
  private var title: String { copyOnly ? CopyOnlyCopy.phrase : "sitzt." }

  var body: some View {
    // Spec change #14: .padding(.top, 16) on VStack replaces Spacer().frame(height: 20)
    VStack(spacing: 12) {
      ZStack {
        Circle()
          .fill(MenuBarTokens.tintFill(accent, colorScheme: colorScheme))
          .frame(width: 44, height: 44)
        Image(systemName: iconName)
          .font(.system(size: 24))
          .foregroundStyle(accent)
          .accessibilityHidden(true)
      }

      Text(title)
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(.primary)

      if copyOnly {
        Text("einfach mit ⌘V einfügen.")
          .font(.system(size: 11))
          .foregroundStyle(.secondary)
      }

      if let fallbackNote {
        Text(fallbackNote)
          .font(.system(size: 10.5))
          .foregroundStyle(.orange)
          .multilineTextAlignment(.center)
          .padding(.horizontal, 8)
      }

      if let routingNote {
        PurposeRoutingNoteView(note: routingNote)
      }

      // Spec change #14: .lineLimit(1), .leading alignment
      Text(text)
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .truncationMode(.tail)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)

      Spacer().frame(height: 12)
    }
    .padding(.top, 16)
  }
}

private func errorView(message: String, onRetry: @escaping () -> Void) -> some View {
  _ErrorView(message: message, onRetry: onRetry)
}

private struct _ErrorView: View {
  let message: String
  let onRetry: () -> Void
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    VStack(spacing: 10) {
      Spacer().frame(height: 16)

      ZStack {
        Circle()
          .fill(MenuBarTokens.tintFill(.orange, colorScheme: colorScheme))
          .frame(width: 40, height: 40)
        Image(systemName: "exclamationmark.triangle.fill")
          .font(.system(size: 18))
          .foregroundStyle(.orange)
          .accessibilityHidden(true)
      }

      Text(message)
        .font(.system(size: 11.5))
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .lineLimit(nil)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 8)

      // One styled button — the earlier manual card label stacked its own fill on top of the
      // primary style's accent fill (double background).
      Button(action: onRetry) {
        Text("nochmal")
          .frame(maxWidth: .infinity)
      }
      .buttonStyle(PopoverActionButtonStyle(.primary))
      .keyboardShortcut(.defaultAction)

      Spacer().frame(height: 4)
    }
  }
}
