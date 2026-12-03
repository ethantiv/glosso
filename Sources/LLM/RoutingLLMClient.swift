import Foundation
import Synchronization

private final class StreamProgress: Sendable {
    private enum State { case idle, started, timedOut }

    private let state = Mutex(State.idle)

    var hasStarted: Bool { state.withLock { $0 == .started } }

    func claim() -> Bool {
        state.withLock {
            guard $0 != .timedOut else { return false }
            $0 = .started
            return true
        }
    }

    func giveUp() -> Bool {
        state.withLock {
            guard $0 != .started else { return false }
            $0 = .timedOut
            return true
        }
    }
}

final class RoutingLLMClient: LLMClient, GenerationBackend {
    private let local: any GenerationBackend
    private let cloud: any GenerationBackend
    private let ollamaCloud: any GenerationBackend
    private let provider: @Sendable () async -> LLMProvider
    private let localModel: @Sendable () async -> String
    private let onFallback: @Sendable (TranslationError, _ longForm: Bool) -> Void
    private let deadline: TimeInterval
    private let sleep: @Sendable (Duration) async throws -> Void
    private let localReady: @Sendable () async -> Bool

    init(
        local: any GenerationBackend,
        cloud: any GenerationBackend,
        ollamaCloud: any GenerationBackend,
        provider: @escaping @Sendable () async -> LLMProvider,
        localModel: @escaping @Sendable () async -> String,
        onFallback: @escaping @Sendable (TranslationError, Bool) -> Void,
        deadline: TimeInterval = 6,
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        localReady: @escaping @Sendable () async -> Bool = { true }
    ) {
        self.local = local
        self.cloud = cloud
        self.ollamaCloud = ollamaCloud
        self.provider = provider
        self.localModel = localModel
        self.onFallback = onFallback
        self.deadline = deadline
        self.sleep = sleep
        self.localReady = localReady
    }

    func scoped(to context: ReaderRunContext,
                onFallback: @escaping @Sendable (TranslationError, Bool) -> Void) -> RoutingLLMClient {
        RoutingLLMClient(local: local, cloud: cloud, ollamaCloud: ollamaCloud,
                         provider: { context.provider }, localModel: { context.localModel },
                         onFallback: onFallback, deadline: deadline, sleep: sleep, localReady: localReady)
    }

    private func cloudBackend(_ provider: LLMProvider) -> (any GenerationBackend)? {
        switch provider {
        case .local: nil
        case .cloud: cloud
        case .ollamaCloud: ollamaCloud
        }
    }

    static func fallsBack(_ error: TranslationError) -> Bool {
        switch error {
        case .quotaExhausted, .rateLimited, .missingAPIKey, .invalidAPIKey, .cloudUnreachable: true
        default: false
        }
    }

    func generate(prompt: String, model: String, timeout: TimeInterval? = nil, numPredict: Int? = nil) async throws -> String {
        guard let cloud = cloudBackend(await provider()) else {
            return try await local.generate(prompt: prompt, model: model, timeout: timeout, numPredict: numPredict)
        }
        do {
            return try await withDeadline(timeout == nil) {
                try await cloud.generate(prompt: prompt, model: model, timeout: timeout, numPredict: numPredict)
            }
        } catch let error as TranslationError where Self.fallsBack(error) {
            onFallback(error, timeout != nil)
            return try await local.generate(prompt: prompt, model: await localModel(), timeout: timeout, numPredict: numPredict)
        }
    }

    func streamGeneration(prompt: String, model: String) -> AsyncThrowingStream<TranslationEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                let cloud = cloudBackend(await provider())
                if let cloud {
                    let progress = StreamProgress()
                    do {
                        try await withThrowingTaskGroup(of: Bool.self) { group in
                            group.addTask {
                                for try await event in cloud.streamGeneration(prompt: prompt, model: model) {
                                    guard progress.claim() else { return false }
                                    continuation.yield(event)
                                }
                                return true
                            }
                            group.addTask {
                                try await self.sleep(.seconds(self.deadline))
                                guard await self.localReady(), progress.giveUp() else { return false }
                                throw TranslationError.cloudUnreachable
                            }
                            while let streamFinished = try await group.next() {
                                if streamFinished {
                                    group.cancelAll()
                                    break
                                }
                            }
                        }
                        continuation.finish()
                        return
                    } catch let error as TranslationError where Self.fallsBack(error) && !progress.hasStarted {
                        onFallback(error, false)
                    } catch {
                        continuation.finish(throwing: error)
                        return
                    }
                }
                do {
                    let fallbackModel = cloud != nil ? await localModel() : model
                    for try await event in local.streamGeneration(prompt: prompt, model: fallbackModel) {
                        continuation.yield(event)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { @Sendable _ in task.cancel() }
        }
    }

    private func withDeadline<T: Sendable>(_ enabled: Bool, _ work: @escaping @Sendable () async throws -> T) async throws -> T {
        guard enabled else { return try await work() }
        return try await withThrowingTaskGroup(of: T?.self) { group in
            group.addTask { try await work() }
            group.addTask {
                try await self.sleep(.seconds(self.deadline))
                guard await self.localReady() else { return nil }
                throw TranslationError.cloudUnreachable
            }
            defer { group.cancelAll() }
            while let result = try await group.next() {
                if let result { return result }
            }
            throw TranslationError.cloudUnreachable
        }
    }

    func prewarm(model: String) async throws {
        try await (cloudBackend(await provider()) ?? local).prewarm(model: model)
    }
}
