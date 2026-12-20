import SwiftUI
import UniformTypeIdentifiers

struct Desk: View {
    @Bindable var studio: Studio
    @Environment(\.colorScheme) private var scheme
    @Environment(\.verticalSizeClass) private var vertical
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showing: Panel?
    @State private var importing = false
    @State private var selectedFile: URL?
    @State private var confirmUpload = false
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
            header.disabled(voice.display != nil)
            paper
            if !pad.boardVisible || voice.armed || voice.preparingStandby
                || studio.working || voice.phase == .importing {
                VoiceBar(studio: studio)
            }
            if pad.boardVisible {
                board.ignoresSafeArea(.container, edges: sideStatus)
                    .transition(reduceMotion ? .identity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.19), value: pad.boardVisible)
        .animation(reduceMotion ? nil : .smooth(duration: 0.19), value: pad.typing.choosingInput)
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
        .onGeometryChange(for: Edge.Set.self) { proxy in
            let safe = proxy.safeAreaInsets
            if safe.trailing > 0 && safe.leading == 0 { return .trailing }
            if safe.leading > 0 && safe.trailing == 0 { return .leading }
            return []
        } action: { sideStatus = $0 }
        .onGeometryChange(for: Bool.self) { $0.size.height < 500 } action: { landscape = $0 }
        .modifier(EditorLookback(studio: studio, covered: showing != nil || importing || confirmUpload ||
            clear || studio.proposal != nil || studio.showOnlineConsent || problem != nil))
        .sheet(item: $showing) { panel in
            SettingsSheet(studio: studio, panel: panel)
        }
        .sheet(item: $studio.proposal, onDismiss: studio.recoverProposal) { result in
            RewritePreview(studio: studio, result: result)
        }
        .alert("rede", isPresented: problemBinding) {
            Button("ok", role: .cancel) {}
        } message: { Text(problem ?? "") }
        .confirmationDialog("text leeren?", isPresented: $clear, titleVisibility: .visible) {
            Button("text leeren", role: .destructive) { pad.replaceAll("") }
        }
        .confirmationDialog("an OpenAI senden?", isPresented: $studio.showOnlineConsent, titleVisibility: .visible) {
            Button(studio.library.preferences.variants ? "zwei varianten anfordern" : "jetzt umschreiben") {
                studio.rewrite()
            }
            Button("abbrechen", role: .cancel) { studio.offerOriginal() }
        } message: {
            Text("rede sendet text, anweisung, name und ggf. stilhinweise an OpenAI. API-kosten sind möglich.")
        }
        .onChange(of: studio.showOnlineConsent) { studio.consentClosed() }
        .confirmationDialog("audiodatei an OpenAI senden?", isPresented: $confirmUpload, titleVisibility: .visible) {
            Button("datei senden") {
                if let selectedFile { beginImport(selectedFile) }
                selectedFile = nil
            }
            Button("abbrechen", role: .cancel) { selectedFile = nil }
        } message: { Text("die ganze datei wird zur transkription hochgeladen. API-kosten möglich.") }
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
                if !studio.microphoneApproved && !voice.armed && (compact || !pad.text.isEmpty || pad.canRedo) {
                    icon("mic", "mikrofon freigeben", studio.askForMicrophone)
                        .disabled(voice.phase != .idle || studio.working)
                        .glassEffect(.regular.interactive(), in: Circle())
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
                    .allowsHitTesting(voice.display == nil)
                if pad.text.isEmpty && voice.display == nil {
                    Text("dein text …")
                        .font(.title3).foregroundStyle(.secondary)
                        .padding(.leading, 23).padding(.top, 14)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .allowsHitTesting(false)
                }
            }
            if (!compact || !pad.boardVisible) && voice.display == nil {
                Group {
                    if pad.text.isEmpty && !pad.canRedo { shortcuts } else { editTools }
                }.ignoresSafeArea(.container, edges: sideStatus)
            }
        }
    }

    private var shortcuts: some View {
        GlassEffectContainer {
            HStack(spacing: 12) {
                if !studio.microphoneApproved && !voice.armed {
                    Button(action: studio.askForMicrophone) {
                        Label("mikrofon freigeben", systemImage: "mic")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14).frame(minHeight: 44)
                    }
                    .accessibilityHint("einmalige erlaubnis für diktat in der tastatur")
                    .disabled(voice.phase != .idle || studio.approving)
                    .glassEffect(.regular.interactive())
                } else if let notice = studio.notice {
                    Text(notice).font(.footnote.weight(.medium))
                }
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
            Button("tastatur-mikrofon · \(studio.library.preferences.readinessMinutes) min",
                   systemImage: "waveform", action: studio.arm)
                .disabled(voice.phase != .idle || voice.armed || studio.working)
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
        let choosing = pad.typing.choosingInput || !studio.deferredText.isEmpty
        return TypingBoard(typing: pad.typing, speech: voice,
                           offer: studio.deferredText, accept: studio.insertDeferred,
                           dismiss: {
                               if studio.deferredText.isEmpty { voice.stop() } else { studio.deferredText = "" }
                           },
                           showOptions: { showing = .keyboard }, hide: pad.hide)
            .disabled(voice.phase == .importing || voice.preparingStandby || studio.working || studio.approving)
            .frame(height: options.height(short: compact, choosing: choosing))
            .onChange(of: options) {
                if studio.library.preferences.keyboard != options {
                    studio.library.preferences.keyboard = options
                }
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

    private func beginImport(_ file: URL) {
        studio.prepareInsertion()
        voice.transcribe(file, settings: studio.library.preferences, cloudID: studio.library.cloudID)
    }

    private func handleImport(_ result: Result<URL, Error>) {
        do {
            let file = try result.get()
            guard studio.library.cloudID != nil else { return beginImport(file) }
            selectedFile = file
            confirmUpload = true
        } catch { studio.problem = error.localizedDescription }
    }
}
