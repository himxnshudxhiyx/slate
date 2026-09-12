import Foundation

enum Fmt {


    static func estimate(_ minutes: Int) -> String {
        guard minutes > 0 else { return "" }
        return minutes < 60 ? "\(minutes)m" : String(format: "%.1fh", Double(minutes) / 60)
    }

    static func due(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Today" }
        if cal.isDateInTomorrow(date) { return "Tomorrow" }
        if cal.isDateInYesterday(date) { return "Yesterday" }
        let f = DateFormatter()
        f.dateFormat = cal.isDate(date, equalTo: Date(), toGranularity: .year) ? "d MMM" : "d MMM yy"
        return f.string(from: date)
    }

    static func longDay(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "EEEE, d MMMM"
        return f.string(from: date)
    }

    static func shortDay(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "EEE d MMM"
        return f.string(from: date)
    }
}
