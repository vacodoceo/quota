import Foundation
import UsageKit

/// Everything Cuota says.
enum Copy {
    @MainActor static func headline(for store: UsageStore, now: Date) -> (title: String, detail: String) {
        if let suggestion = store.suggestion {
            let provider = suggestion.provider
            let deadline = "Su \(percent(suggestion.remainingPercent)) se pierde \(moment(suggestion.resetsAt))."
            return ("Primero \(provider.name)", [deadline, canWait(besides: suggestion, in: store)].compactMap { $0 }.joined(separator: " "))
        }
        if store.updatedAt == nil { return ("Preguntando…", "Dame unos segundos.") }

        let returns = Provider.allCases.compactMap { provider in
            store.usages[provider]?.tightestLimit?.resetsAt.map { (provider: provider, date: $0) }
        }
        guard let next = returns.filter({ $0.date > now }).min(by: { $0.date < $1.date }) else {
            return ("No sé qué decirte", "No pude leer tu cuota.")
        }
        return ("Hora de un café", "No queda cuota. \(next.provider.name) vuelve en \(countdown(to: next.date, from: now)).")
    }

    /// Explains why the other provider isn't first even when it has more quota left.
    @MainActor private static func canWait(besides suggestion: Suggestion, in store: UsageStore) -> String? {
        for other in Provider.allCases where other != suggestion.provider {
            guard let usage = store.usages[other], let tightest = usage.tightestLimit, tightest.remainingPercent > 5,
                  let resetsAt = usage.limits.filter(\.isGeneral).compactMap(\.resetsAt).max(),
                  resetsAt > suggestion.resetsAt
            else { continue }
            return "\(other.name) puede esperar: su \(percent(tightest.remainingPercent)) dura hasta \(moment(resetsAt))."
        }
        return nil
    }

    static func mood(_ mood: Mood) -> String {
        switch mood {
        case .thriving: "Con todo"
        case .fine: "Bien, gracias"
        case .worried: "Dosifícame"
        case .asleep: "Zzz…"
        case .unknown: "¿Hola?"
        }
    }

    static func renewal(of limit: UsageLimit, now: Date) -> String {
        guard let resetsAt = limit.resetsAt else { return "Sin fecha de renovación" }
        guard resetsAt > now else { return "Ya se renovó" }
        return "Vuelve \(moment(resetsAt)) · en \(countdown(to: resetsAt, from: now))"
    }

    static func freeResets(_ resets: FreeResets, now: Date) -> String {
        let count = switch resets.available {
        case 0: "Sin resets gratis"
        case 1: "1 reset gratis"
        default: "\(resets.available) resets gratis"
        }
        guard resets.available > 0, let expiration = resets.nextExpiresAt else { return count }
        let subject = resets.available == 1 ? "vence" : "el próximo vence"
        return "\(count) · \(subject) en \(countdown(to: expiration, from: now))"
    }

    static func notification(
        for alert: QuotaAlert, usages: [Provider: Usage], now: Date
    ) -> (title: String, body: String) {
        switch alert {
        case .low(let provider, let limit):
            let title = limit.remainingPercent <= 5
                ? "\(provider.name) se está quedando dormido"
                : "A \(provider.name) le queda \(percent(limit.remainingPercent))"
            let renewal = limit.resetsAt.map { "Su \(limit.label.lowercased()) vuelve \(moment($0))." }
            let backup = Provider.allCases
                .filter { $0 != provider }
                .compactMap { other in usages[other]?.tightestLimit.map { (other, $0.remainingPercent) } }
                .first { $0.1 > 20 }
                .map { "Pásate a \($0.0.name), que tiene \(percent($0.1))." }
            return (title, [renewal, backup].compactMap { $0 }.joined(separator: " "))
        case .renewed(let provider, let limit):
            return (
                "\(provider.name) volvió con todo",
                "Se renovó su \(limit.label.lowercased()): tienes \(percent(limit.remainingPercent))."
            )
        }
    }

    static func percent(_ value: Double) -> String { "\(Int(value.rounded()))%" }

    static func time(_ date: Date) -> String { format(date, "HH:mm") }

    private static func countdown(to date: Date, from now: Date) -> String {
        let minutes = max(0, Int((date.timeIntervalSince(now) / 60).rounded()))
        let (days, hours) = (minutes / 1440, minutes % 1440 / 60)
        if days > 0 { return "\(days) d \(hours) h" }
        if hours > 0 { return "\(hours) h \(minutes % 60) min" }
        return "\(minutes) min"
    }

    private static func moment(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return "hoy \(time(date))" }
        if Calendar.current.isDateInTomorrow(date) { return "mañana \(time(date))" }
        return format(date, "EEE d HH:mm")
    }

    private static func format(_ date: Date, _ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_CL")
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}
