import Foundation
import UsageKit

/// Everything Quota says.
enum Copy {
    static func summary(usage: Usage?, problem: ReadProblem?, suggestion: Suggestion?, now: Date) -> String {
        guard let limit = usage?.keyLimit else {
            return switch problem {
            case nil: "Preguntando…"
            case .missingTool: "Sin conectar"
            case .signedOut: "Sin sesión"
            case .busy: "Sin datos por ahora"
            case .unexpected, .failed: "No pude leerlo"
            }
        }
        guard limit.isGeneral else { return "\(limit.label): \(percent(limit.remainingPercent))" }
        let deadline = limit.resetsAt.flatMap { date -> String? in
            guard date > now else { return nil }
            return Calendar.current.isDateInToday(date) ? "las \(time(date))" : day(date, isShort: true)
        }
        if limit.remainingPercent <= 5 { return deadline.map { "Sin cuota hasta \($0)" } ?? "Sin cuota" }
        if let suggestion { return "Aprovecha el \(percent(suggestion.remainingPercent)) que te queda" }
        return ["Te queda \(percent(limit.remainingPercent))", deadline.map { "hasta \($0)" }]
            .compactMap { $0 }.joined(separator: " ")
    }

    static func busy(_ provider: Provider, readAt: Date?) -> String {
        guard let readAt else { return "\(provider.name) no entrega el dato por ahora. Quota vuelve a intentarlo solo." }
        let moment = Calendar.current.isDateInToday(readAt) ? "las \(time(readAt))" : "\(day(readAt)), \(time(readAt))"
        return "Sin datos nuevos por ahora. Estos son de \(moment)."
    }

    /// Whichever is outdated: Quota, when there is a new version, or else the CLI.
    static func update(_ provider: Provider, isQuotaOutdated: Bool) -> (title: String, detail: String) {
        isQuotaOutdated
            ? ("Actualiza Quota", "No entiende a \(provider.toolName)")
            : ("Actualiza \(provider.toolName)", "Quota no entendió su respuesta")
    }

    static let waiting = "Termina en la Terminal…"

    static func renewal(on date: Date?, now: Date) -> String {
        guard let date else { return "Sin fecha de renovación" }
        return date > now ? "Se renueva \(moment(date))" : "Ya se renovó"
    }

    static func shortRenewal(on date: Date) -> String { "Se renueva \(day(date, isShort: true))" }

    static func notification(
        for alert: QuotaAlert, usages: [Provider: Usage], now: Date
    ) -> (title: String, body: String) {
        let (provider, limit) = (alert.provider, alert.limit)
        guard alert.kind != .renewed else {
            return (
                "\(provider.name) volvió con todo",
                "Se renovó su \(limit.label.lowercased()): tienes \(percent(limit.remainingPercent))."
            )
        }
        let title = alert.kind == .exhausted
            ? "\(provider.name) se quedó sin cuota"
            : "A \(provider.name) le queda \(percent(limit.remainingPercent))"
        let renewal = limit.resetsAt.map { "Su \(limit.label.lowercased()) se renueva \(moment($0))." }
        let backup = Provider.allCases
            .filter { $0 != provider }
            .compactMap { other in usages[other]?.tightestLimit.map { (other, $0.remainingPercent) } }
            .first { $0.1 > 20 }
            .map { "Pásate a \($0.0.name), que tiene \(percent($0.1))." }
        return (title, [renewal, backup].compactMap { $0 }.joined(separator: " "))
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

    static func day(_ date: Date, isShort: Bool = false) -> String {
        if Calendar.current.isDateInToday(date) { return "hoy" }
        if Calendar.current.isDateInTomorrow(date) { return "mañana" }
        return format(date, isThisWeek(date) ? "'el' EEEE" : isShort ? "'el' d MMM" : "'el' d 'de' MMMM")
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
