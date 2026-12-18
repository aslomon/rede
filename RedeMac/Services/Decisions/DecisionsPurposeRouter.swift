import Foundation

struct DecisionsPurposeRouter: PurposeRouting {
    private let client: DecisionsClient
    private let policy: PurposeRoutingPolicy
    private let isRemoteAllowed: @Sendable () -> Bool

    typealias ClientFactory = @Sendable (@escaping @Sendable () -> Bool) -> DecisionsClient

    init(client: DecisionsClient? = nil, policy: PurposeRoutingPolicy = PurposeRoutingPolicy(),
         isRemoteAllowed: @escaping @Sendable () -> Bool = { true }) {
        self.init(client: client, policy: policy, isRemoteAllowed: isRemoteAllowed,
                  makeDefaultClient: { DecisionsClient(isRemoteAllowed: $0) })
    }

    init(client: DecisionsClient? = nil, policy: PurposeRoutingPolicy = PurposeRoutingPolicy(),
         isRemoteAllowed: @escaping @Sendable () -> Bool,
         makeDefaultClient: ClientFactory) {
        self.client = client ?? makeDefaultClient(isRemoteAllowed)
        self.policy = policy
        self.isRemoteAllowed = isRemoteAllowed
    }

    func route(_ context: DecisionContext) async -> PurposeDecision {
        if Task.isCancelled { return .neutral(.cancelled) }
        guard isRemoteAllowed() else { return .neutral(.remoteNotAllowed) }
        let transcript = PurposeRoutingInput.cleaned(context.dictatedText)
        if EnglishRequest.matches(transcript) {
            return PurposeDecision(purpose: .english, confidence: nil, neutralReason: nil)
        }
        // Keep the existing disclosure boundary. Do not decide from a transcript with missing text.
        if transcript.unicodeScalars.count > PurposeRoutingInput.remoteDictationLimit {
            let purpose = ConservativePurposeClassifier.classify(transcript, destination: nil)
            guard purpose != .other else { return .neutral(.tooLong) }
            return PurposeDecision(purpose: purpose, confidence: nil, neutralReason: nil)
        }
        guard transcript.split(whereSeparator: \.isWhitespace).count >= policy.minWords
        else { return .neutral(.tooShort) }
        return await classify(PurposeRoutingInput.render(context))
    }

    private func classify(_ text: String) async -> PurposeDecision {
        do {
            let result = try await withThrowingTaskGroup(of: DecisionChoiceResult.self) { group in
                group.addTask {
                    guard isRemoteAllowed() else { throw RemoteRequestBlocked() }
                    return try await client.choose(input: text, question: Self.question)
                }
                group.addTask { try await Task.sleep(for: policy.timeout); throw RoutingTimeout() }
                defer { group.cancelAll() }
                guard let result = try await group.next() else { throw CancellationError() }
                return result
            }
            if Task.isCancelled { return .neutral(.cancelled) }
            guard isRemoteAllowed() else { return .neutral(.remoteNotAllowed) }
            return decision(result)
        } catch {
            return failure(error)
        }
    }

    private func failure(_ error: Error) -> PurposeDecision {
        if Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled {
            return .neutral(.cancelled)
        }
        if error is RemoteRequestBlocked { return .neutral(.remoteNotAllowed) }
        if error is RoutingTimeout || (error as? DecisionsClientError) == .timedOut { return .neutral(.timeout) }
        if (error as? DecisionsClientError) == .notConfigured { return .neutral(.noAPIKey) }
        return .neutral((error as? DecisionsClientError) == .invalidResponse ? .invalidChoice : .transport)
    }

    private func decision(_ result: DecisionChoiceResult) -> PurposeDecision {
        guard case .choice(let answer) = result else { return .neutral(.refusal) }
        guard case .string(let value) = answer.choice, let purpose = DictationPurpose(rawValue: value),
              purpose != .english
        else { return .neutral(.invalidChoice) }
        let selected = answer.probabilities.first { $0.value == answer.choice }?.probability
        guard let selected, answer.probabilities.allSatisfy({ $0.probability <= selected })
        else { return .neutral(.invalidChoice) }
        guard answer.confidence >= policy.minConfidence else {
            return .neutral(.lowConfidence, confidence: answer.confidence)
        }
        let probabilities = answer.probabilities.map(\.probability).sorted(by: >)
        guard probabilities.count >= 2, probabilities[0] - probabilities[1] >= policy.minMargin
        else { return .neutral(.lowMargin, confidence: answer.confidence) }
        return PurposeDecision(purpose: purpose, confidence: answer.confidence, neutralReason: nil)
    }

    static var question: DecisionChoiceQuestion {
        DecisionChoiceQuestion(name: "purpose",
                               instructions: PurposeClassification.instructions,
                               choices: DictationPurpose.allCases.filter { $0 != .english }.map {
                                   .init(value: .string($0.rawValue),
                                         description: PurposeClassification.description(for: $0))
                               })
    }

    private struct RoutingTimeout: Error {}
}
