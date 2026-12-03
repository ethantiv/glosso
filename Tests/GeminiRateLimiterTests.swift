import Foundation
import Testing
@testable import Glosso

private final class FakeClock: @unchecked Sendable {
    private let lock = NSLock()
    private var instant: Date

    init(_ start: Date) { instant = start }

    var now: Date { lock.withLock { instant } }

    func advance(_ seconds: TimeInterval) {
        lock.withLock { instant += seconds }
    }

    var sleep: @Sendable (Duration) async throws -> Void {
        { [self] duration in
            advance(Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18)
        }
    }
}

private final class Waits: @unchecked Sendable {
    private let lock = NSLock()
    private var seconds: [TimeInterval] = []

    var all: [TimeInterval] { lock.withLock { seconds } }

    func record(_ value: TimeInterval) { lock.withLock { seconds.append(value) } }
}

@Suite struct GeminiRateLimiterTests {
    private func makeLimiter(
        _ limits: @escaping @Sendable (String) -> GeminiRateLimiter.Limits,
        clock: FakeClock,
        defaults: UserDefaults? = nil
    ) -> GeminiRateLimiter {
        GeminiRateLimiter(
            limits: limits,
            store: DefaultsRef(defaults ?? TestDefaults()),
            now: { clock.now },
            sleep: clock.sleep
        )
    }

    private func makeLimiter(
        _ limits: GeminiRateLimiter.Limits,
        clock: FakeClock,
        defaults: UserDefaults? = nil
    ) -> GeminiRateLimiter {
        makeLimiter({ _ in limits }, clock: clock, defaults: defaults)
    }

    @Test func requestsBeyondRPMWaitForTheWindowToRoll() async throws {
        let clock = FakeClock(Date(timeIntervalSince1970: 0))
        let limiter = makeLimiter(.init(rpm: 2, tpm: 100_000, rpd: 1000), clock: clock)

        _ = try await limiter.acquire(estimatedTokens: 1, model: "m")
        _ = try await limiter.acquire(estimatedTokens: 1, model: "m")
        #expect(clock.now.timeIntervalSince1970 == 0)

        _ = try await limiter.acquire(estimatedTokens: 1, model: "m")
        #expect(clock.now.timeIntervalSince1970 >= 60)
    }

    @Test func requestsBeyondTPMWaitEvenWhenRequestSlotsRemain() async throws {
        let clock = FakeClock(Date(timeIntervalSince1970: 0))
        let limiter = makeLimiter(.init(rpm: 100, tpm: 1000, rpd: 1000), clock: clock)

        _ = try await limiter.acquire(estimatedTokens: 900, model: "m")
        #expect(clock.now.timeIntervalSince1970 == 0)

        _ = try await limiter.acquire(estimatedTokens: 900, model: "m")
        #expect(clock.now.timeIntervalSince1970 >= 60)
    }

    @Test func promptLargerThanTheWholeBudgetStillGoesThrough() async throws {
        let clock = FakeClock(Date(timeIntervalSince1970: 0))
        let limiter = makeLimiter(.init(rpm: 100, tpm: 1000, rpd: 1000), clock: clock)

        _ = try await limiter.acquire(estimatedTokens: 5000, model: "m")
        #expect(clock.now.timeIntervalSince1970 == 0)
    }

    @Test func settleReplacesTheEstimateWithTheReportedCount() async throws {
        let clock = FakeClock(Date(timeIntervalSince1970: 0))
        let limiter = makeLimiter(.init(rpm: 100, tpm: 1000, rpd: 1000), clock: clock)

        let ticket = try await limiter.acquire(estimatedTokens: 900, model: "m")
        await limiter.settle(ticket: ticket, actualTokens: 10)

        _ = try await limiter.acquire(estimatedTokens: 900, model: "m")
        #expect(clock.now.timeIntervalSince1970 == 0)
    }

    @Test func exhaustedDailyQuotaThrowsInsteadOfWaiting() async throws {
        let clock = FakeClock(Date(timeIntervalSince1970: 0))
        let limiter = makeLimiter(.init(rpm: 100, tpm: 100_000, rpd: 2), clock: clock)

        _ = try await limiter.acquire(estimatedTokens: 1, model: "m")
        _ = try await limiter.acquire(estimatedTokens: 1, model: "m")

        await #expect(throws: TranslationError.quotaExhausted) {
            _ = try await limiter.acquire(estimatedTokens: 1, model: "m")
        }
    }

    @Test func dailyCounterSurvivesARestartAndResetsOnANewDay() async throws {
        let defaults = TestDefaults()
        let clock = FakeClock(Date(timeIntervalSince1970: 0))
        let limits = GeminiRateLimiter.Limits(rpm: 100, tpm: 100_000, rpd: 2)

        _ = try await makeLimiter(limits, clock: clock, defaults: defaults).acquire(estimatedTokens: 1, model: "m")

        let afterRestart = makeLimiter(limits, clock: clock, defaults: defaults)
        _ = try await afterRestart.acquire(estimatedTokens: 1, model: "m")
        await #expect(throws: TranslationError.quotaExhausted) {
            _ = try await afterRestart.acquire(estimatedTokens: 1, model: "m")
        }

        clock.advance(60 * 60 * 24)
        _ = try await afterRestart.acquire(estimatedTokens: 1, model: "m")
        #expect(await afterRestart.quotaUsage(model: "m").used == 1)
    }

    @Test func perModelDailyCountersDoNotShareABucket() async throws {
        let clock = FakeClock(Date(timeIntervalSince1970: 0))
        let limiter = makeLimiter({ $0 == "tight" ? .init(rpm: 100, tpm: 100_000, rpd: 1) : .init(rpm: 100, tpm: 100_000, rpd: 50) },
                                  clock: clock)

        _ = try await limiter.acquire(estimatedTokens: 1, model: "tight")
        await #expect(throws: TranslationError.quotaExhausted) {
            _ = try await limiter.acquire(estimatedTokens: 1, model: "tight")
        }

        _ = try await limiter.acquire(estimatedTokens: 1, model: "roomy")
        #expect(await limiter.quotaUsage(model: "roomy").used == 1)
    }

    @Test func switchingModelsMidMinuteDoesNotStallOnTheOtherModelsWindow() async throws {
        let clock = FakeClock(Date(timeIntervalSince1970: 0))
        let limiter = makeLimiter(.init(rpm: 1, tpm: 100_000, rpd: 1000), clock: clock)

        _ = try await limiter.acquire(estimatedTokens: 1, model: "a")

        _ = try await limiter.acquire(estimatedTokens: 1, model: "b")
        #expect(clock.now.timeIntervalSince1970 == 0)
    }

    @Test func aCancelledWaitGivesTheDailyCountBack() async throws {
        let clock = FakeClock(Date(timeIntervalSince1970: 0))
        let limiter = GeminiRateLimiter(
            limits: { _ in .init(rpm: 1, tpm: 100_000, rpd: 500) },
            store: DefaultsRef(TestDefaults()),
            now: { clock.now },
            sleep: { _ in throw CancellationError() }
        )

        _ = try await limiter.acquire(estimatedTokens: 1, model: "m")

        await #expect(throws: CancellationError.self) {
            _ = try await limiter.acquire(estimatedTokens: 1, model: "m")
        }

        #expect(await limiter.quotaUsage(model: "m").used == 1)
    }

    @Test func quotaUsageReportsTheSelectedModelsLimit() async throws {
        let clock = FakeClock(Date(timeIntervalSince1970: 0))
        let limiter = makeLimiter({ $0 == "tight" ? .init(rpm: 100, tpm: 100_000, rpd: 500) : .init(rpm: 100, tpm: 100_000, rpd: 14_400) },
                                  clock: clock)

        _ = try await limiter.acquire(estimatedTokens: 1, model: "tight")

        #expect(await limiter.quotaUsage(model: "tight") == (used: 1, limit: 500))
        #expect(await limiter.quotaUsage(model: "roomy") == (used: 0, limit: 14_400))
    }

    @Test func aWaitReportsItsLengthSoTheUICanExplainIt() async throws {
        let clock = FakeClock(Date(timeIntervalSince1970: 0))
        let waits = Waits()
        let limiter = GeminiRateLimiter(
            limits: { _ in .init(rpm: 1, tpm: 100_000, rpd: 1000) },
            store: DefaultsRef(TestDefaults()),
            now: { clock.now },
            sleep: clock.sleep,
            onWait: { waits.record($0) }
        )

        _ = try await limiter.acquire(estimatedTokens: 1, model: "m")
        #expect(waits.all.isEmpty)

        _ = try await limiter.acquire(estimatedTokens: 1, model: "m")
        #expect(waits.all.first.map { $0 > 59 && $0 <= 60 } == true)
    }

    @Test func tokenEstimateOvershootsRatherThanUndershoots() {
        #expect(GeminiRateLimiter.estimateTokens("") == 1)
        #expect(GeminiRateLimiter.estimateTokens(String(repeating: "a", count: 400)) == 100)
    }
}
