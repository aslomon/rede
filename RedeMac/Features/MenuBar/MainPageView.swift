import SwiftUI

// MARK: - Main Page

struct MainPageView: View {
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
      ScrollView {
        VStack(spacing: 0) {
          if !appState.isConfigured {
            unconfiguredStatusLine
              .padding(.vertical, 12)
              .frame(maxWidth: .infinity)
              .background(MenuBarTokens.headerBand(colorScheme: colorScheme))
          }

          notices

          workflowList
            .padding(.vertical, 2)

          RecentDictationsSection(appState: appState)
        }
      }
      .defaultScrollAnchor(.top)
    }
  }

  @ViewBuilder
  private var notices: some View {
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

    let issues = appState.mainPageReadinessIssues
    if !issues.isEmpty {
      readinessHintBanner(issues: issues)
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 6)
    }
  }

  // MARK: Header

  /// Brand on the left, the one global provider choice and the settings gear on the right. The
  /// brand mark and the gear sit on the same column as the mode tiles and keycaps below, so header
  /// and modes read as one surface; nothing between header and modes competes with them.
  private var headerBand: some View {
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
    .padding(.bottom, 12)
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
      .accessibilityLabel("bedienungshilfen öffnen")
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
      .accessibilityLabel("installation prüfen")
    }
    .padding(10)
    .liquidGlassInfoBanner(accent: .orange)
  }

  private func readinessHintBanner(issues: [MainPageReadinessIssue]) -> some View {
    HStack(alignment: .top, spacing: 10) {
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
