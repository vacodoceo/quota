import Foundation
import UsageKit

/// Everything Quota says.
enum Copy {
    static func summary(usage: Usage?, error: String?, isSuggested: Bool, now: Date) -> String {
        guard let limit = usage?.keyLimit else { return error == nil ? "Preguntando…" : "No pude leerlo" }
        let deadline = limit.resetsAt.flatMap { date -> String? in
            guard date > now else { return nil }
            return Calendar.current.isDateInToday(date) ? "las \(time(date))" : day(date)
        }
        if limit.remainingPercent <= 5 { return deadline.map { "Sin cuota hasta \($0)" } ?? "Sin cuota" }
        if isSuggested { return "Aprovecha el \(percent(limit.remainingPercent)) que te queda" }
        return ["Te queda \(percent(limit.remainingPercent))", deadline.map { "hasta \($0)" }]
            .compactMap { $0 }.joined(separator: " ")
    }

    static func renewal(on date: Date?, now: Date) -> String {
        guard let date else { return "Sin fecha de renovación" }
        return date > now ? "Se renueva \(moment(date))" : "Ya se renovó"
    }

    static func shortRenewal(on date: Date) -> String { "Se renueva \(day(date))" }

    static func notification(
        for alert: QuotaAlert, usages: [Provider: Usage], now: Date
    ) -> (title: String, body: String) {
        switch alert {
        case .low(let provider, let limit):
            let title = limit.remainingPercent <= 5
                ? "\(provider.name) se está quedando dormido"
                : "A \(provider.name) le queda \(percent(limit.remainingPercent))"
            let renewal = limit.resetsAt.map { "Su \(limit.label.lowercased()) se renueva \(moment($0))." }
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

    static func name(of style: BuddyStyle) -> String {
        switch style {
        case .minimal: "Mínimo"
        case .doodle: "Garabato"
        case .sticker: "Sticker"
        case .mochi: "Mochi"
        case .bitbot: "Bitbots"
        }
    }

    static func percent(_ value: Double) -> String { "\(Int(value.rounded()))%" }

    static func time(_ date: Date) -> String { format(date, "HH:mm") }

    static func day(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return "hoy" }
        if Calendar.current.isDateInTomorrow(date) { return "mañana" }
        return format(date, isThisWeek(date) ? "'el' EEEE" : "'el' d 'de' MMMM")
    }

    private static func moment(_ date: Date) -> String {
        isThisWeek(date) ? "\(day(date)), \(time(date))" : day(date)
    }

    private static func isThisWeek(_ date: Date) -> Bool { date.timeIntervalSinceNow < 6 * 86400 }

    private static func format(_ date: Date, _ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_CL")
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}
