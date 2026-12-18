import SwiftUI

// MARK: - Settings Page

struct SettingsPageView: View {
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
          Text("einstellungen")
            .font(.system(size: 13, weight: .semibold))
            .accessibilityAddTraits(.isHeader)
        }

        Spacer()
        settingsQuickAction
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
      .background(MenuBarTokens.headerBand(colorScheme: colorScheme))

      WorkflowActivityStatus(appState: appState)
      SettingsContentView(appState: appState)
    }
  }

  @ViewBuilder
  private var settingsQuickAction: some View {
    if !appState.accessibilityPermissionGranted {
      Button {
        appState.requestAccessibilityPermission()
      } label: {
        Label("zugriff", systemImage: "hand.raised")
      }
      .buttonStyle(PopoverActionButtonStyle(.quiet))
      .help("bedienungshilfen öffnen")
    } else {
      Color.clear.frame(width: 58, height: 18)
    }
  }
}

// MARK: - Workflow Page

struct WorkflowPageView: View {
  @Bindable var appState: AppState
  // Spec change #10: colorScheme needed for headerBand
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    VStack(spacing: 0) {
      if let workflow = appState.activeWorkflow {
        workflowHeader(workflow: workflow)

        ScrollView {
          VStack(spacing: 0) {
            switch workflow.type {
            case .transcription, .localTranscription:
              if let active = workflow as? TranscriptionWorkflow {
                TranscriptionActiveView(workflow: active, copyOnly: appState.lastRunWasCopyOnly)
              }
            case .textImprover:
              if let active = workflow as? TextImprovementWorkflow {
                TextImproverActiveView(
                  workflow: active, copyOnly: appState.lastRunWasCopyOnly,
                  fallbackNote: appState.lastRewriteFallbackNote,
                  routingNote: appState.lastRoutingNote)
              }
            case .dampfAblassen, .englishTranslation:
              if let active = workflow as? DampfAblassenWorkflow {
                DampfAblassenActiveView(
                  workflow: active, copyOnly: appState.lastRunWasCopyOnly,
                  fallbackNote: appState.lastRewriteFallbackNote,
                  routingNote: appState.lastRoutingNote)
              }
            case .emojiText:
              if let active = workflow as? EmojiTextWorkflow {
                EmojiTextActiveView(
                  workflow: active, copyOnly: appState.lastRunWasCopyOnly,
                  fallbackNote: appState.lastRewriteFallbackNote,
                  routingNote: appState.lastRoutingNote)
              }
            }

            if case .done = workflow.phase, workflow.didTruncateAtMaxDuration {
              truncationBanner
            }
          }
        }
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
          .font(.system(size: 11, weight: .semibold))
          .accessibilityHidden(true)
          // Monochrome mode glyph: violet is the app's one accent, modes read by name.
          .foregroundStyle(.secondary)
        Text(appState.displayName(for: workflow.type))
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(.primary)
          .accessibilityAddTraits(.isHeader)
      }

      if WorkflowActivity(phase: workflow.phase, isRecording: workflow.isRecording) == .processing {
        WorkflowAbortButton(appState: appState)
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
