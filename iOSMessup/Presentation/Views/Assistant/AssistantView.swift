//
//  AssistantView.swift
//  iOSMessup
//

import SwiftUI
import MUDesignSystem

// MARK: - ChatMessage

private struct ChatMessage: Identifiable, Equatable {
    enum Role: Equatable {
        case user
        case assistant
        /// Something the assistant changed (created, updated or deleted), shown as a card instead of a bubble.
        case action(AssistantActionCenter.ActionEvent)
        /// A centred remark between messages ("New conversation…").
        case notice
    }

    let id = UUID()
    let role: Role
    var text: String
    /// The reply stopped with an error after some text arrived.
    var isCutOff = false
    /// The card's change was reverted.
    var isUndone = false
}

// MARK: - Stored conversation

/// What survives an app restart: text and the facts of each card, never the undo closure.
private struct StoredMessage: Codable {
    enum Kind: String, Codable {
        case user, assistant, action
    }

    var kind: Kind
    var text: String
    var systemImage: String?
    var title: String?
    var detail: String?
    var subject: String?
    var amount: Double?
    var isDeletion: Bool?

    init?(_ message: ChatMessage) {
        switch message.role {
        case .user:
            self.init(kind: .user, text: message.text)
        case .assistant:
            guard !message.text.isEmpty else { return nil }
            self.init(kind: .assistant, text: message.text)
        case .action(let event):
            self.init(kind: .action, text: "", systemImage: event.systemImage, title: event.title,
                      detail: event.detail, subject: event.subject, amount: event.amount, isDeletion: event.isDeletion)
        case .notice:
            return nil
        }
    }

    private init(kind: Kind, text: String, systemImage: String? = nil, title: String? = nil, detail: String? = nil,
                 subject: String? = nil, amount: Double? = nil, isDeletion: Bool? = nil) {
        self.kind = kind
        self.text = text
        self.systemImage = systemImage
        self.title = title
        self.detail = detail
        self.subject = subject
        self.amount = amount
        self.isDeletion = isDeletion
    }

    var message: ChatMessage {
        switch kind {
        case .user:
            ChatMessage(role: .user, text: text)
        case .assistant:
            ChatMessage(role: .assistant, text: text)
        case .action:
            ChatMessage(role: .action(.init(systemImage: systemImage ?? "sparkles",
                                            title: title ?? "",
                                            detail: detail ?? "",
                                            subject: subject,
                                            amount: amount,
                                            isDeletion: isDeletion ?? false)),
                        text: "")
        }
    }
}

// MARK: - DraftRestore

/// Asks the input bar to put `text` in its field (a failed question, a write-style suggestion, "Edit and resend").
/// The id makes asking for the same text twice a change.
private struct DraftRestore: Equatable {
    let id = UUID()
    let text: String
}

// MARK: - AssistantView

/// Chat with the on-device model about the user's own money. The model reads the data through tools and can create,
/// edit and delete it; every change shows up as a card (creates and edits can be undone from it) and every deletion
/// waits for the user's confirmation.
struct AssistantView: View {
    private static let storedMessageLimit = 20

    @Environment(\.intelligenceService) private var intelligenceService
    @SceneStorage("assistant.conversation") private var storedConversation: Data?
    @State private var messages: [ChatMessage]
    @State private var replyID: UUID?
    @State private var replyTask: Task<Void, Never>?
    @State private var isResponding = false
    @State private var draft: DraftRestore?
    @State private var error: (any Error)?
    @State private var errorTitle: LocalizedStringKey = "Something went wrong"
    @State private var errorRetry: (() -> Void)?
    @State private var isConfirmingStartOver = false
    @State private var hasRestored: Bool

    init() {
        self.init(messages: [], restores: true)
    }

    fileprivate init(messages: [ChatMessage], restores: Bool = false) {
        _messages = State(initialValue: messages)
        _hasRestored = State(initialValue: !restores)
    }

    var body: some View {
        let availability = intelligenceService.availability

        NavigationStack {
            Group {
                if availability == .available {
                    AssistantChat(messages: messages,
                                  isResponding: isResponding,
                                  draft: $draft,
                                  onSend: send,
                                  onStop: stop,
                                  onEdit: { draft = DraftRestore(text: $0) },
                                  onUndo: undo,
                                  onError: { report($0, title: "Dictation unavailable") })
                } else {
                    AssistantUnavailableView(availability: availability)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Assistant")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if availability == .available {
                    ToolbarItem(placement: .primaryAction) {
                        Button("New conversation", systemImage: "square.and.pencil", action: requestStartOver)
                            .disabled(messages.isEmpty)
                    }
                }
            }
            .confirmationDialog("Start a new conversation?", isPresented: $isConfirmingStartOver, titleVisibility: .visible) {
                Button("New conversation", role: .destructive, action: startOver)
            } message: {
                Text("The list of changes in this chat is cleared. The changes themselves stay.")
            }
            .errorAlert(errorTitle, error: $error, retry: errorRetry)
            .onChange(of: intelligenceService.actionCenter.lastEvent) { _, event in
                if let event { show(event) }
            }
            .onChange(of: messages.count) { save() }
            .onChange(of: isResponding) { save() }
            .task { restore() }
        }
    }
}

// MARK: - Actions

private extension AssistantView {
    func requestStartOver() {
        if messages.contains(where: { if case .action = $0.role { true } else { false } }) {
            isConfirmingStartOver = true
        } else {
            startOver()
        }
    }

    func startOver() {
        stop()
        messages = []
        intelligenceService.resetConversation()
    }

    func stop() {
        replyTask?.cancel()
        intelligenceService.actionCenter.resolve(false)
    }

    func send(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isResponding else { return }
        let question = ChatMessage(role: .user, text: trimmed)
        messages.append(question)
        reply(to: trimmed, after: question.id, canRestart: true)
    }

    /// Streams the answer into a new bubble after the message `questionID`.
    func reply(to prompt: String, after questionID: UUID, canRestart: Bool) {
        let reply = ChatMessage(role: .assistant, text: "")
        messages.append(reply)
        replyID = reply.id
        isResponding = true
        replyTask = Task {
            var failure: (any Error)?
            do {
                for try await snapshot in intelligenceService.ask(prompt) {
                    update(reply.id, text: snapshot)
                }
            } catch {
                failure = error
            }
            finish(reply.id, prompt: prompt, questionID: questionID, failure: failure,
                   cancelled: Task.isCancelled, canRestart: canRestart)
        }
    }

    func finish(_ replyID: UUID, prompt: String, questionID: UUID, failure: (any Error)?, cancelled: Bool,
                canRestart: Bool) {
        self.replyID = nil
        replyTask = nil
        isResponding = false
        let text = messages.first { $0.id == replyID }?.text ?? ""

        if cancelled || failure is CancellationError {
            if text.isEmpty { messages.removeAll { $0.id == replyID } }
        } else if let failure {
            fail(failure, replyID: replyID, text: text, prompt: prompt, questionID: questionID, canRestart: canRestart)
        } else if !text.isEmpty {
            let spoken = (try? AttributedString(markdown: text)).map { String($0.characters) } ?? text
            AccessibilityNotification.Announcement(spoken).post()
        }
    }

    func fail(_ failure: any Error, replyID: UUID, text: String, prompt: String, questionID: UUID, canRestart: Bool) {
        if canRestart, failure as? IntelligenceError == .conversationTooLong {
            // The service already dropped the session: say so in the transcript and ask again once.
            messages.removeAll { $0.id == replyID }
            if let index = messages.firstIndex(where: { $0.id == questionID }) {
                messages.insert(ChatMessage(role: .notice,
                                            text: String(localized: "New conversation. Earlier messages aren't remembered.")),
                                at: index + 1)
            }
            reply(to: prompt, after: questionID, canRestart: false)
            return
        }
        if text.isEmpty {
            // Nothing arrived: take the exchange back and keep the question in the field.
            messages.removeAll { $0.id == replyID || $0.id == questionID }
            draft = DraftRestore(text: prompt)
        } else if let index = messages.firstIndex(where: { $0.id == replyID }) {
            messages[index].isCutOff = true
        }
        report(failure, title: "Couldn't get an answer") {
            draft = DraftRestore(text: "")
            send(prompt)
        }
    }

    func report(_ error: any Error, title: LocalizedStringKey, retry: (() -> Void)? = nil) {
        errorTitle = title
        errorRetry = retry
        self.error = error
    }

    func update(_ id: UUID, text: String) {
        if let index = messages.firstIndex(where: { $0.id == id }) {
            messages[index].text = text
        }
    }

    /// The card goes before the reply that is being written, so it reads as "did this, then said that".
    func show(_ event: AssistantActionCenter.ActionEvent) {
        let card = ChatMessage(role: .action(event), text: "")
        if let replyID, let index = messages.firstIndex(where: { $0.id == replyID }) {
            messages.insert(card, at: index)
        } else {
            messages.append(card)
        }
    }

    func undo(_ id: UUID) {
        guard let index = messages.firstIndex(where: { $0.id == id }),
              case .action(let event) = messages[index].role,
              let undo = event.undo,
              !messages[index].isUndone else { return }
        messages[index].isUndone = true
        Task {
            do {
                try await undo()
            } catch {
                if let index = messages.firstIndex(where: { $0.id == id }) { messages[index].isUndone = false }
                report(error, title: "Couldn't undo")
            }
        }
    }
}

// MARK: - Persistence

private extension AssistantView {
    func save() {
        let stored = messages.compactMap(StoredMessage.init).suffix(Self.storedMessageLimit)
        storedConversation = stored.isEmpty ? nil : try? JSONEncoder().encode(Array(stored))
    }

    /// The model's session is new after a restart, so the restored transcript ends with a notice saying so.
    func restore() {
        guard !hasRestored else { return }
        hasRestored = true
        guard messages.isEmpty,
              let storedConversation,
              let stored = try? JSONDecoder().decode([StoredMessage].self, from: storedConversation),
              !stored.isEmpty else { return }
        messages = stored.map(\.message)
            + [ChatMessage(role: .notice,
                           text: String(localized: "Earlier messages restored. Messup doesn't remember them."))]
    }
}

// MARK: - AssistantUnavailableView

private struct AssistantUnavailableView: View {
    @Environment(\.openURL) private var openURL
    let availability: IntelligenceAvailability

    var body: some View {
        ContentUnavailableView {
            Label(availability.unavailableTitle, systemImage: availability.unavailableSystemImage)
        } description: {
            VStack(spacing: MUSpacer.size02) {
                Text(availability.explanation)
                Text("Everything else in Messup works without it.")
            }
        } actions: {
            switch availability {
            case .appleIntelligenceNotEnabled:
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .buttonStyle(.borderedProminent)
            case .modelNotReady:
                ProgressView()
            case .available, .deviceNotEligible, .unsupportedLanguage:
                EmptyView()
            }
        }
    }
}

// MARK: - AssistantChat

private struct AssistantChat: View {
    let messages: [ChatMessage]
    let isResponding: Bool
    @Binding var draft: DraftRestore?
    let onSend: (String) -> Void
    let onStop: () -> Void
    let onEdit: (String) -> Void
    let onUndo: (UUID) -> Void
    let onError: (any Error) -> Void

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: MUSpacer.size04) {
                if messages.isEmpty {
                    AssistantEmptyState(onSelect: pick)
                } else {
                    ForEach(messages) { message in
                        ChatRow(message: message, onEdit: onEdit, onUndo: onUndo)
                    }
                    IntelligenceDisclaimer()
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
            .padding(MUSpacer.size04)
        }
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
        .defaultScrollAnchor(messages.isEmpty ? .center : .bottom, for: .alignment)
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            ChatInset(suggestions: AssistantSuggestion.followUps(after: messages),
                      isResponding: isResponding,
                      draft: $draft,
                      onPick: pick,
                      onSend: onSend,
                      onStop: onStop,
                      onError: onError)
        }
    }

    /// Questions are sent at once; anything that writes data goes to the field first so the user can edit it.
    private func pick(_ suggestion: AssistantSuggestion) {
        if suggestion.fillsField {
            draft = DraftRestore(text: suggestion.text)
        } else {
            onSend(suggestion.text)
        }
    }
}

// MARK: - ChatInset

/// Bottom area: the pending deletion question or the input bar. The bar stays in the tree (it owns the draft) and is
/// collapsed while a question is pending.
private struct ChatInset: View {
    @Environment(\.intelligenceService) private var intelligenceService
    let suggestions: [AssistantSuggestion]
    let isResponding: Bool
    @Binding var draft: DraftRestore?
    let onPick: (AssistantSuggestion) -> Void
    let onSend: (String) -> Void
    let onStop: () -> Void
    let onError: (any Error) -> Void

    var body: some View {
        let center = intelligenceService.actionCenter
        let pending = center.pending

        GlassEffectContainer(spacing: MUSpacer.size03) {
            VStack(spacing: 0) {
                if let pending {
                    ConfirmationCard(request: pending, onResolve: center.resolve)
                }
                AssistantInputBar(suggestions: suggestions,
                                  isResponding: isResponding,
                                  draft: $draft,
                                  onPick: onPick,
                                  onSend: onSend,
                                  onStop: onStop,
                                  onError: onError)
                    .frame(maxHeight: pending == nil ? nil : 0)
                    .clipped()
                    .opacity(pending == nil ? 1 : 0)
                    .accessibilityHidden(pending != nil)
            }
        }
        .frame(maxWidth: 680)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, MUSpacer.size04)
        .padding(.bottom, MUSpacer.size03)
    }
}

// MARK: - ChatRow

private struct ChatRow: View {
    let message: ChatMessage
    let onEdit: (String) -> Void
    let onUndo: (UUID) -> Void

    var body: some View {
        switch message.role {
        case .action(let event):
            ActionCardView(event: event, isUndone: message.isUndone) { onUndo(message.id) }
        case .notice:
            Text(message.text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        case .user, .assistant:
            VStack(alignment: .leading, spacing: MUSpacer.size01) {
                ChatBubbleView(message: message, onEdit: onEdit)
                if message.isCutOff {
                    Label("Answer cut off", systemImage: "exclamationmark.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - ChatBubbleView

private struct ChatBubbleView: View {
    @Environment(\.colorSchemeContrast) private var contrast
    let message: ChatMessage
    let onEdit: (String) -> Void

    var body: some View {
        let isUser = message.role == .user
        let userOpacity = contrast == .increased ? 0.30 : 0.18

        Group {
            if message.text.isEmpty {
                ProgressView("Thinking…")
                    .labelsHidden()
            } else {
                Text(markdown)
                    .textSelection(.enabled)
            }
        }
        .padding(.vertical, MUSpacer.size03)
        .padding(.horizontal, MUSpacer.size04)
        .background(isUser ? Color.accentColor.opacity(userOpacity) : Color(.secondarySystemGroupedBackground),
                    in: .rect(cornerRadius: MURadius.large))
        .contextMenu {
            if !message.text.isEmpty {
                Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = String(markdown.characters) }
                if isUser {
                    Button("Edit and resend", systemImage: "pencil") { onEdit(message.text) }
                }
            }
        }
        .padding(isUser ? .leading : .trailing, MUSpacer.size09)
        .frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isUser ? Text("You") : Text("Messup"))
        .accessibilityValue(message.text.isEmpty ? Text("Thinking") : Text(markdown))
    }

    private var markdown: AttributedString {
        (try? AttributedString(markdown: message.text,
                               options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(message.text)
    }
}

// MARK: - ActionCardView

/// What the assistant just did to the user's data, with an Undo for creates and edits.
private struct ActionCardView: View {
    @Environment(\.currencyCode) private var currencyCode
    @ScaledMetric private var iconSize: CGFloat = 32
    let event: AssistantActionCenter.ActionEvent
    let isUndone: Bool
    let onUndo: () -> Void

    var body: some View {
        let tint: Color = event.isDeletion ? .secondary : .accentColor

        VStack(alignment: .leading, spacing: MUSpacer.size03) {
            if let amount = event.amount {
                MUTransactionRow(systemImage: event.systemImage,
                                 tint: tint,
                                 title: Text(event.subject ?? event.title),
                                 subtitle: event.detail.isEmpty ? nil : Text(event.detail),
                                 amount: Text(amount.formattedMoney(code: currencyCode)),
                                 detail: Text(event.title))
            } else {
                MUAdaptiveStack(spacing: MUSpacer.size03) {
                    MUIconTile(systemImage: event.systemImage, tint: tint, size: iconSize)
                    VStack(alignment: .leading, spacing: MUSpacer.size01) {
                        Text(event.subject ?? event.title)
                            .font(.subheadline.bold())
                        Text(secondaryLine)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            if event.undo != nil {
                if isUndone {
                    Label("Undone", systemImage: "arrow.uturn.backward")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Button("Undo", systemImage: "arrow.uturn.backward", action: onUndo)
                        .buttonStyle(.borderless)
                        .font(.subheadline)
                }
            }
        }
        .padding(.vertical, MUSpacer.size03)
        .padding(.horizontal, MUSpacer.size04)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: MURadius.large))
        .sensoryFeedback(.success, trigger: event.id)
    }

    private var secondaryLine: String {
        if event.subject == nil { return event.detail }
        return event.detail.isEmpty ? event.title : "\(event.title) · \(event.detail)"
    }
}

// MARK: - AssistantSuggestion

private struct AssistantSuggestion: Identifiable {
    let text: String
    let systemImage: String
    /// Write-style requests go to the input field to be edited instead of being sent.
    var fillsField = false
    var id: String { text }

    static var starters: [AssistantSuggestion] {
        let coffee = 3.5.formatted(.number.precision(.fractionLength(2)))
        return [AssistantSuggestion(text: String(localized: "How much did I spend this month?"), systemImage: "chart.bar"),
                AssistantSuggestion(text: String(localized: "Am I within budget?"),
                                    systemImage: "gauge.with.dots.needle.67percent"),
                AssistantSuggestion(text: String(localized: "Who owes me money?"), systemImage: "person.2"),
                AssistantSuggestion(text: String(localized: "Add a coffee for \(coffee) yesterday"),
                                    systemImage: "plus.circle",
                                    fillsField: true)]
    }

    /// After a change: ways to adjust it. Otherwise: other things the assistant can answer.
    static func followUps(after messages: [ChatMessage]) -> [AssistantSuggestion] {
        guard !messages.isEmpty else { return [] }
        let lastTurn = messages.last { $0.role == .user }.flatMap { question in
            messages.firstIndex { $0.id == question.id }.map { messages[($0 + 1)...] }
        } ?? []
        let changed = lastTurn.contains { message in
            if case .action(let event) = message.role { return event.undo != nil }
            return false
        }
        if changed {
            return [AssistantSuggestion(text: String(localized: "Change the category"), systemImage: "tag", fillsField: true),
                    AssistantSuggestion(text: String(localized: "Change the amount"), systemImage: "pencil", fillsField: true),
                    AssistantSuggestion(text: String(localized: "Am I within budget?"),
                                        systemImage: "gauge.with.dots.needle.67percent")]
        }
        return [AssistantSuggestion(text: String(localized: "Am I within budget?"),
                                    systemImage: "gauge.with.dots.needle.67percent"),
                AssistantSuggestion(text: String(localized: "What did I earn this month?"), systemImage: "arrow.down.circle"),
                AssistantSuggestion(text: String(localized: "Who owes me money?"), systemImage: "person.2")]
    }
}

// MARK: - AssistantEmptyState

private struct AssistantEmptyState: View {
    let onSelect: (AssistantSuggestion) -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Ask about your money", systemImage: "sparkles")
        } description: {
            VStack(spacing: MUSpacer.size02) {
                Text("Ask a question or tell me what to do. Answers are generated on device with your data.")
                IntelligenceDisclaimer()
            }
        } actions: {
            VStack(spacing: MUSpacer.size03) {
                ForEach(AssistantSuggestion.starters) { suggestion in
                    SuggestionButton(suggestion: suggestion, onSelect: onSelect)
                }
            }
        }
    }
}

// MARK: - SuggestionButton

private struct SuggestionButton: View {
    @ScaledMetric(relativeTo: .subheadline) private var iconWidth: CGFloat = 24
    let suggestion: AssistantSuggestion
    let onSelect: (AssistantSuggestion) -> Void

    var body: some View {
        Button { onSelect(suggestion) } label: {
            HStack(spacing: MUSpacer.size03) {
                Image(systemName: suggestion.systemImage)
                    .foregroundStyle(.tint)
                    .frame(width: iconWidth)
                    .accessibilityHidden(true)
                Text(suggestion.text)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.subheadline.weight(.medium))
            .padding(MUSpacer.size04)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: MURadius.medium))
            .contentShape(.rect(cornerRadius: MURadius.medium))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - SuggestionStrip

/// What the assistant can do next, above the input bar once a conversation has started.
private struct SuggestionStrip: View {
    let suggestions: [AssistantSuggestion]
    let onSelect: (AssistantSuggestion) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: MUSpacer.size02) {
                ForEach(suggestions) { suggestion in
                    Button(suggestion.text, systemImage: suggestion.systemImage) { onSelect(suggestion) }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .controlSize(.small)
                }
            }
        }
        .scrollIndicators(.hidden)
    }
}

// MARK: - ConfirmationCard

private struct ConfirmationCard: View {
    @AccessibilityFocusState private var isFocused: Bool
    let request: AssistantActionCenter.ConfirmationRequest
    let onResolve: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MUSpacer.size04) {
            VStack(alignment: .leading, spacing: MUSpacer.size01) {
                Text(request.title)
                    .font(.headline)
                    .accessibilityFocused($isFocused)
                ViewThatFits(in: .vertical) {
                    ConfirmationDetails(details: request.details)
                    ScrollView {
                        ConfirmationDetails(details: request.details)
                    }
                    .frame(maxHeight: 120)
                }
            }
            MUAdaptiveStack(spacing: MUSpacer.size03) {
                Button(role: .cancel) { onResolve(false) } label: {
                    Text("Cancel").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                Button(role: .destructive) { onResolve(true) } label: {
                    Text(request.confirmLabel).frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .tint(Color.designSystem.critical)
            }
            .controlSize(.large)
        }
        .padding(MUSpacer.size04)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(in: .rect(cornerRadius: MURadius.large))
        .accessibilityElement(children: .contain)
        .sensoryFeedback(.warning, trigger: request)
        .onAppear {
            isFocused = true
            AccessibilityNotification.Announcement(request.title).post()
        }
    }
}

// MARK: - ConfirmationDetails

private struct ConfirmationDetails: View {
    let details: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: MUSpacer.size01) {
            ForEach(details, id: \.self) { detail in
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - AssistantInputBar

/// Owns the draft text, so typing does not re-evaluate the message list. Dictation only fills the field: the user
/// reviews the text and presses Send.
private struct AssistantInputBar: View {
    @Environment(\.dictationService) private var dictationService
    let suggestions: [AssistantSuggestion]
    let isResponding: Bool
    @Binding var draft: DraftRestore?
    let onPick: (AssistantSuggestion) -> Void
    let onSend: (String) -> Void
    let onStop: () -> Void
    let onError: (any Error) -> Void
    @State private var question = ""
    @State private var baseText = ""
    @State private var isDictationAvailable = false
    @State private var isRecording = false
    @FocusState private var isInputFocused: Bool

    var body: some View {
        let isEmpty = question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        VStack(spacing: MUSpacer.size02) {
            if !suggestions.isEmpty, question.isEmpty, !isResponding {
                SuggestionStrip(suggestions: suggestions, onSelect: onPick)
            }
            HStack(alignment: .bottom, spacing: MUSpacer.size03) {
                HStack(alignment: .bottom, spacing: MUSpacer.size02) {
                    TextField("Ask or tell Messup…", text: $question, axis: .vertical)
                        .lineLimit(1...4)
                        .focused($isInputFocused)
                        .submitLabel(.send)
                        .onSubmit(submit)
                        .padding(.vertical, MUSpacer.size03)
                        .padding(.leading, MUSpacer.size04)
                    if isDictationAvailable {
                        Button(isRecording ? "Stop dictation" : "Dictate",
                               systemImage: isRecording ? "stop.circle.fill" : "mic",
                               action: toggleDictation)
                            .labelStyle(.iconOnly)
                            .symbolEffect(.pulse, isActive: isRecording)
                            .buttonStyle(.borderless)
                            .disabled(isResponding)
                            .padding(.trailing, MUSpacer.size03)
                            .padding(.bottom, MUSpacer.size03)
                    }
                }
                .glassEffect(in: .rect(cornerRadius: MURadius.large))
                Group {
                    if isResponding {
                        Button("Stop", systemImage: "stop.fill", action: onStop)
                    } else {
                        Button("Send", systemImage: "arrow.up", action: submit)
                            .keyboardShortcut(.return, modifiers: .command)
                            .disabled(isEmpty)
                    }
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.circle)
                .controlSize(.large)
            }
        }
        .task { isDictationAvailable = await dictationService.isAvailable() }
        .onChange(of: draft) { _, request in
            guard let request else { return }
            question = request.text
            if !request.text.isEmpty { isInputFocused = true }
            draft = nil
        }
        .onDisappear(perform: stopDictation)
    }

    private func submit() {
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isResponding else { return }
        stopDictation()
        question = ""
        onSend(text)
    }

    private func toggleDictation() {
        guard !isRecording else {
            stopDictation()
            return
        }
        baseText = question
        isRecording = true
        Task {
            do {
                for try await text in try await dictationService.start() {
                    question = baseText.isEmpty ? text : baseText + " " + text
                }
            } catch {
                onError(error)
            }
            isRecording = false
        }
    }

    private func stopDictation() {
        guard isRecording else { return }
        Task { await dictationService.stop() }
    }
}

// MARK: - Previews

#Preview("Empty") {
    AssistantView()
}

#Preview("Conversation") {
    AssistantView(messages: [
        ChatMessage(role: .user, text: "Add a coffee for 3.50 yesterday"),
        ChatMessage(role: .action(.init(systemImage: "plus.circle",
                                        title: "Created expense",
                                        detail: "24 Nov 2026 · Food · Cash",
                                        subject: "Coffee",
                                        amount: 3.5,
                                        undo: {})),
                    text: ""),
        ChatMessage(role: .assistant, text: "Done, I added **Coffee** for 3.50 €."),
        ChatMessage(role: .user, text: "How much did I spend this month?"),
        ChatMessage(role: .assistant, text: "")
    ])
}

#if DEBUG
#Preview("Confirming deletion") {
    let service = MockIntelligenceService()
    service.actionCenter.preview(pending: .init(title: "Delete expense?",
                                                details: ["Coffee · 3.50 € · 24 Nov 2026"],
                                                confirmLabel: "Delete"))
    return AssistantView(messages: [
        ChatMessage(role: .user, text: "Delete the coffee"),
        ChatMessage(role: .assistant, text: "")
    ])
    .environment(\.intelligenceService, service)
}
#endif

#Preview("Unavailable") {
    AssistantView()
        .environment(\.intelligenceService, MockIntelligenceService(availability: .appleIntelligenceNotEnabled))
}

#Preview("Failing") {
    AssistantView()
        .environment(\.intelligenceService, MockIntelligenceService(shouldFail: true))
}
