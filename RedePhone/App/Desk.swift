import SwiftUI
import UniformTypeIdentifiers

struct Desk: View {
    @Bindable var studio: Studio
    @Environment(\.colorScheme) private var scheme
    @Environment(\.verticalSizeClass) private var vertical
    @State private var showing: Panel?
    @State private var importing = false
    @State private var clear = false
    @State private var landscape = false
    private var pad: WritingPad { studio.pad }
    private var voice: Dictation { studio.dictation }
    private var compact: Bool { landscape || vertical == .compact }
    @State private var sideStatus: Edge.Set = []
    private var problem: String? { studio.problem ?? voice.problem ?? studio.library.problem }

    enum Panel: String, Identifiable {
        case settings, history, keyboard
        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: compact ? 2 : 8) {
            header
            paper
            if !pad.boardVisible || voice.armed || studio.working || voice.phase == .importing {
                VoiceBar(studio: studio)
            }
            if pad.boardVisible { board.ignoresSafeArea(.container, edges: sideStatus) }
        }
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
        .onGeometryChange(for: Edge.Set.self) { proxy in
            let safe = proxy.safeAreaInsets
            if safe.trailing > 0 && safe.leading == 0 { return .trailing }
            if safe.leading > 0 && safe.trailing == 0 { return .leading }
            return []
        } action: { sideStatus = $0 }
        .onGeometryChange(for: Bool.self) { $0.size.height < 500 } action: { landscape = $0 }
        .sheet(item: $showing) { panel in
            SettingsSheet(studio: studio, panel: panel)
        }
        .sheet(item: $studio.proposal) { result in
            RewritePreview(studio: studio, result: result)
        }
        .alert("rede", isPresented: problemBinding) {
            Button("ok", role: .cancel) {}
        } message: { Text(problem ?? "") }
        .confirmationDialog("text leeren?", isPresented: $clear, titleVisibility: .visible) {
            Button("text leeren", role: .destructive) { pad.replaceAll("") }
        }
        .confirmationDialog("an OpenAI senden?", isPresented: $studio.showOnlineConsent, titleVisibility: .visible) {
            Button("jetzt umschreiben") { studio.rewrite() }
        } message: {
            Text("rede sendet text, anweisung, name und ggf. stilhinweise an OpenAI. API-kosten sind möglich.")
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio], onCompletion: handleImport)
    }

    private var header: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 10) {
                HStack(spacing: 0) {
                    Text("rede")
                    Text(".").foregroundStyle(scheme == .dark ? Ink.lime : Ink.violet)
                }
                .font(.system(size: compact ? 26 : 36, weight: .bold, design: .rounded))
                .tracking(-1.25)
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                if pad.boardVisible {
                    ModePicker(studio: studio)
                        .tint(.primary)
                        .padding(.horizontal, 15)
                        .glassEffect(.regular.interactive())
                }
                HStack(spacing: 0) {
                    icon("clock.arrow.circlepath", "verlauf") { showing = .history }
                    icon("gearshape", "einstellungen") { showing = .settings }.disabled(studio.working)
                }
                .padding(.horizontal, 3).glassEffect()
            }
        }
        .padding(.leading, 22).padding(.trailing, 16)
        .padding(.top, compact ? 0 : 7)
    }

    private var paper: some View {
        VStack(spacing: 0) {
            ZStack {
                PadEditor(pad: pad)
                    .padding(.horizontal, 6)
                if voice.recording && !voice.armed && !compact {
                    RecordingMeter(voice: voice).allowsHitTesting(false)
                } else if pad.text.isEmpty {
                    Text(voice.phase == .preparing ? "mikrofon startet …" : "dein text …")
                        .font(.title3).foregroundStyle(.secondary)
                        .padding(.leading, 23).padding(.top, 14)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .allowsHitTesting(false)
                }
            }
            if !compact || !pad.boardVisible {
                Group {
                    if pad.text.isEmpty && !pad.canRedo { shortcuts } else { editTools }
                }.ignoresSafeArea(.container, edges: sideStatus)
            }
        }
    }

    private var shortcuts: some View {
        GlassEffectContainer {
            HStack(spacing: 12) {
                Button(action: studio.arm) {
                    Label("für andere apps · \(studio.library.preferences.readinessMinutes) min",
                          systemImage: "waveform")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14).frame(minHeight: 44)
                }
                .accessibilityHint("aktiviert das mikrofon für die tastatur in anderen apps")
                .disabled(voice.phase != .idle || voice.armed)
                .glassEffect(.regular.interactive())
                Spacer()
                more.glassEffect(.regular.interactive(), in: Circle())
            }
            .padding(.horizontal, 18)
            .buttonStyle(.plain)
        }
    }

    private var editTools: some View {
        HStack(spacing: 0) {
            icon("arrow.uturn.backward", "rückgängig") { pad.undo() }.disabled(!pad.canUndo)
            icon("arrow.uturn.forward", "wiederholen") { pad.undo(redo: true) }.disabled(!pad.canRedo)
            Spacer(minLength: 0)
            if let message = studio.notice {
                Text(message).font(.footnote.weight(.medium)).lineLimit(1).foregroundStyle(Ink.violet)
            } else if studio.mode != .dictation {
                icon("wand.and.stars", "umschreiben") { studio.requestRewrite() }.disabled(studio.working)
            }
            Spacer(minLength: 0)
            icon("doc.on.doc", "kopieren") { studio.copy(pad.source) }
            ShareLink(item: pad.source) {
                Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44)
            }.accessibilityLabel("teilen")
            more
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .glassEffect()
        .padding(.horizontal, 14)
    }

    private var more: some View {
        Menu {
            if !pad.text.isEmpty || compact {
                Button("für andere apps bereit", systemImage: "waveform", action: studio.arm)
                    .disabled(voice.phase != .idle || voice.armed)
            }
            Button("im verlauf sichern", systemImage: "bookmark") {
                studio.library.save(pad.text, mode: studio.mode)
                studio.show("gesichert")
            }.disabled(pad.text.isEmpty)
            Button("audio importieren", systemImage: "waveform") { importing = true }
                .disabled(voice.phase != .idle || voice.armed || !studio.deferredText.isEmpty)
            Button("ersetzungen anwenden", systemImage: "arrow.left.arrow.right") {
                pad.replaceAll(studio.library.preferences.applyDictionary(pad.text))
            }.disabled(pad.text.isEmpty || studio.library.preferences.dictionary.isNoOp)
            Button("tastatur einrichten", systemImage: "keyboard") { showing = .keyboard }
            Button("text leeren", systemImage: "trash", role: .destructive) { clear = true }
                .disabled(pad.text.isEmpty)
        } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }
            .accessibilityLabel("weitere aktionen")
    }

    private var board: some View {
        let options = pad.typing.options
        let live = voice.recording && !voice.armed
        let visible = live || pad.typing.choosingInput || !studio.deferredText.isEmpty
        let rail: CGFloat = visible ? 38 : options.railHeight
        return TypingBoard(typing: pad.typing, recording: live,
                           message: live ? voice.partial : voice.phase == .finishing ? "wird eingefügt …" : "",
                           offer: studio.deferredText, accept: studio.insertDeferred,
                           dismiss: {
                               if studio.deferredText.isEmpty { voice.stop() } else { studio.deferredText = "" }
                           },
                           showOptions: { showing = .keyboard }, hide: pad.hide)
            .disabled(voice.phase == .importing || voice.phase == .finishing)
            .frame(height: options.size.height(short: compact) + rail)
            .onChange(of: options.layout) {
                studio.library.preferences.keyboard.layout = options.layout
            }
    }

    private func icon(_ image: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: image).font(.body.weight(.medium)).frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(label)
    }

    private var problemBinding: Binding<Bool> {
        Binding(get: { problem != nil }, set: {
            if !$0 { studio.problem = nil; voice.problem = nil; studio.library.problem = nil }
        })
    }

    private func handleImport(_ result: Result<URL, Error>) {
        do {
            studio.prepareInsertion()
            voice.transcribe(try result.get(), settings: studio.library.preferences)
        } catch { studio.problem = error.localizedDescription }
    }
}
