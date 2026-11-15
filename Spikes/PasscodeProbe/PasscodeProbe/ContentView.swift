// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code. Revision 3.2.

import Combine
import SwiftUI
import UIKit

struct ContentView: View {
    var model: ProbeModel
    @State private var sheet: PhraseSheet?
    @State private var phraseInput = ""
    @State private var confirmReset = false
    @State private var confirmK6 = false
    @Environment(\.scenePhase) private var scenePhase

    enum PhraseSheet: String, Identifiable {
        case recover, recoverK6, negative
        var id: String { rawValue }
    }

    private var revealBinding: Binding<Bool> {
        Binding(
            get: { model.revealedPhrase != nil },
            set: { if !$0 { model.revealedPhrase = nil } })
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Status") {
                    if let manifest = model.manifest {
                        LabeledContent("Set up", value: manifest.setupAt)
                        LabeledContent("On device", value: manifest.setupDevice)
                        LabeledContent("Key generations",
                                       value: manifest.generations.map(\.label).joined(separator: ", "))
                    } else {
                        Text("Not set up on this install")
                    }
                    if !model.experimentsEnabled {
                        Text("Known-answer self-tests have not passed: all experiments are disabled. See the KAT lines in the log.")
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                    Text("TEST DATA ONLY. Never enter a real recovery phrase, real information or passwords.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Actions") {
                    Group {
                        Button("Setup (test wallet, 24-word test phrase, SE key)") { model.setup() }
                        Button("Quick probe (no Face ID)") { model.quickProbe(trigger: "manual") }
                        Button("Full probe (asks Face ID / passcode)") {
                            Task { await model.fullProbe() }
                        }
                        Button("Recover with test phrase…") { sheet = .recover }
                        Button("K6 (DESTRUCTIVE): delete device keys, then recover…", role: .destructive) { confirmK6 = true }
                        Button("S-10 negative recovery tests…") { sheet = .negative }
                        Button(model.lockedProbeArmed ? "Locked probe armed: lock the device" : "Arm locked probe (S-1/S-9)") {
                            model.armLockedProbe()
                        }
                        .disabled(model.lockedProbeArmed)
                    }
                    .disabled(!model.experimentsEnabled)
                    ShareLink("Export log", item: model.exportText)
                    Button("Clear log") { model.clearLog() }
                    Button("Reset everything", role: .destructive) { confirmReset = true }
                }

                Section("Log (newest first)") {
                    ForEach(Array(model.lines.reversed().enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(.caption2, design: .monospaced))
                            .textSelection(.enabled)
                    }
                }
            }
            .navigationTitle("PasscodeProbe")
            .task { model.start() }
            .sheet(isPresented: revealBinding) {
                RevealPhraseView(words: model.revealedPhrase ?? []) {
                    model.revealedPhrase = nil
                }
                .privacyCovered()
            }
            .sheet(item: $sheet, onDismiss: { phraseInput = "" }) { which in
                PhraseEntryView(
                    title: title(for: which),
                    explanation: explanation(for: which),
                    actionTitle: which == .negative ? "Run" : "Recover",
                    input: $phraseInput,
                    onAction: {
                        let phrase = phraseInput
                        phraseInput = ""
                        sheet = nil
                        switch which {
                        case .recover: model.recover(phrase: phrase)
                        case .recoverK6: model.recoverAfterDeletingDeviceMaterial(phrase: phrase)
                        case .negative: model.runNegativeTests(correctPhrase: phrase)
                        }
                    },
                    onCancel: {
                        phraseInput = ""
                        sheet = nil
                    })
                .privacyCovered()
            }
            .confirmationDialog("Delete all test keys, Keychain items and files?",
                                isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Reset", role: .destructive) { model.reset() }
            }
            .confirmationDialog("K6 is destructive",
                                isPresented: $confirmK6, titleVisibility: .visible) {
                Button("Delete device keys and continue", role: .destructive) { sheet = .recoverK6 }
            } message: {
                Text("K6 permanently deletes the original Secure Enclave key and every PasscodeProbe Keychain item, then checks each is no longer returned. The original key can never be used again; only a NEW key can be enrolled afterwards. Purpose: prove the wallet can be recovered from the phrase alone, with no device-bound material present. The wallet files are not touched.")
            }
            .onChange(of: scenePhase) { _, phase in
                // Clear any typed phrase as soon as the app leaves the foreground.
                if phase != .active { phraseInput = "" }
            }
        }
    }

    private func title(for sheet: PhraseSheet) -> String {
        switch sheet {
        case .recover: return "Recover"
        case .recoverK6: return "K6 recovery"
        case .negative: return "S-10 negative tests"
        }
    }

    private func explanation(for sheet: PhraseSheet) -> String {
        switch sheet {
        case .recover:
            return "Opens the wallet with this phrase alone, without any device key (R1). Only if that succeeds and a passcode is set does it create a NEW Secure Enclave key (R2). A new key is never the original one."
        case .recoverK6:
            return "DESTRUCTIVE. Running this first DELETES the original Secure Enclave key and every PasscodeProbe Keychain item (verified per generation), then opens the wallet with this phrase alone. Proves recovery needs no device-bound material. The original key cannot be restored; afterwards use Recover to enrol a NEW key."
        case .negative:
            return "Enter the CORRECT test phrase. It is the positive control and is used to prove that wrong phrases and tampered copies fail. Tampering happens only on temporary copies."
        }
    }
}

// MARK: - Privacy cover for phrase screens (F10)

/// Hides the content whenever the scene is not active (so the app-switcher
/// snapshot shows the cover) or the screen is being captured or mirrored.
struct PrivacyCover: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @State private var captured = false
    private let timer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    func body(content: Content) -> some View {
        let covered = scenePhase != .active || captured
        content
            .opacity(covered ? 0 : 1)
            .overlay {
                if covered {
                    VStack(spacing: 8) {
                        Image(systemName: "eye.slash")
                        Text(captured ? "Hidden while the screen is captured" : "Hidden")
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.systemBackground))
                }
            }
            .onReceive(timer) { _ in captured = Self.isScreenCaptured() }
    }

    static func isScreenCaptured() -> Bool {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes
        where scene.traitCollection.sceneCaptureState == .active {
            return true
        }
        return false
    }
}

extension View {
    func privacyCovered() -> some View { modifier(PrivacyCover()) }
}

/// Shows the 24-word TEST phrase once so the tester can write it on paper.
/// Not selectable or copyable; not stored anywhere.
struct RevealPhraseView: View {
    let words: [String]
    let onDone: () -> Void

    private let columns = [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Write these 24 TEST words on paper. They are shown once, are not stored, and are needed for S-5, K6, S-7, S-8 and S-10.")
                LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                    ForEach(Array(words.enumerated()), id: \.offset) { index, word in
                        Text("\(index + 1). \(word)")
                            .font(.system(.body, design: .monospaced))
                    }
                }
                Text("Test data only. Never use this phrase for anything else.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("I have written it down", action: onDone)
                    .buttonStyle(.borderedProminent)
            }
            .padding()
            .navigationTitle("Test phrase")
        }
        .interactiveDismissDisabled()
    }
}

struct PhraseEntryView: View {
    let title: String
    let explanation: String
    let actionTitle: String
    @Binding var input: String
    let onAction: () -> Void
    let onCancel: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("24 words, separated by spaces (paste is disabled)") {
                    PhraseTextView(text: $input)
                        .frame(minHeight: 120)
                }
                Section {
                    Text(explanation).font(.footnote)
                }
            }
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
                ToolbarItem(placement: .confirmationAction) { Button(actionTitle, action: onAction) }
            }
        }
    }
}

// MARK: - Phrase input without paste, autocorrect, suggestions or smart punctuation

/// UITextView that refuses paste (and other pasteboard actions) so the phrase
/// never passes through the pasteboard. Limitation: Swift String / UIKit text
/// storage cannot be guaranteed to be wiped from memory; the spike minimizes
/// lifetime (cleared on submit, cancel and backgrounding) but does not claim zeroization.
final class NoPasteTextView: UITextView {
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        let blocked: [Selector] = [
            #selector(UIResponderStandardEditActions.paste(_:)),
            #selector(UIResponderStandardEditActions.pasteAndMatchStyle(_:)),
            #selector(UIResponderStandardEditActions.copy(_:)),
            #selector(UIResponderStandardEditActions.cut(_:))
        ]
        if blocked.contains(action) { return false }
        return super.canPerformAction(action, withSender: sender)
    }

    // Even if a paste command reaches the view, it does nothing.
    override func paste(_ sender: Any?) {}
}

struct PhraseTextView: UIViewRepresentable {
    @Binding var text: String

    func makeUIView(context: Context) -> NoPasteTextView {
        let view = NoPasteTextView()
        view.font = .monospacedSystemFont(ofSize: 17, weight: .regular)
        view.autocorrectionType = .no
        view.autocapitalizationType = .none
        view.spellCheckingType = .no
        view.smartQuotesType = .no
        view.smartDashesType = .no
        view.smartInsertDeleteType = .no
        view.inlinePredictionType = .no
        view.keyboardType = .asciiCapable
        view.textContentType = nil
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ uiView: NoPasteTextView, context: Context) {
        if uiView.text != text { uiView.text = text }
    }

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    final class Coordinator: NSObject, UITextViewDelegate {
        var text: Binding<String>
        init(text: Binding<String>) { self.text = text }
        func textViewDidChange(_ textView: UITextView) { text.wrappedValue = textView.text }
    }
}
