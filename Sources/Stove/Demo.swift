import Foundation

/// Made-up projects and chats for screenshots and recordings. Run with `STOVE_DEMO=1` to use them
/// instead of your real chats.
enum Demo {
    static func chats(now: Date = Date()) -> [Chat] {
        var out: [Chat] = []
        var n = 0
        func add(_ title: String, _ project: String, _ minutesAgo: Double,
                 working: Bool = false, background: Bool = false, waiting: Bool = false) {
            n += 1
            out.append(Chat(id: "local_demo\(n)", title: title, project: project, projectKey: "/demo/" + project,
                            lastActive: now.addingTimeInterval(-minutesAgo * 60),
                            working: working, background: background, waiting: waiting))
        }
        add("Refactor the checkout flow", "Nova Store", 0, working: true)
        add("Run the full test suite overnight", "Atlas API", 1, working: true, background: true)
        add("Draft the onboarding emails", "Brand Refresh", 4, waiting: true)
        add("Fix invoice totals rounding", "Ledger", 9)
        add("Add dark mode to settings", "Orbit iOS", 22)
        add("Write release notes for v2.4", "Nova Store", 41, waiting: true)
        add("Clean up the analytics events", "Pulse Data", 75)
        add("Rate limit the public endpoints", "Atlas API", 130)
        add("Export invoices as PDF", "Ledger", 190)
        add("Hero section copy, three options", "Brand Refresh", 260)
        add("Product page image grid", "Nova Store", 330)
        add("Push notifications for reminders", "Orbit iOS", 420)
        add("Monthly invoice reminders", "Ledger", 600)
        add("Logo lockups for social", "Brand Refresh", 900)
        add("Cache warmup job", "Atlas API", 1300)
        add("Search ranking experiment", "Nova Store", 1500)
        add("Widget for the home screen", "Orbit iOS", 1700)
        add("Weekly KPI dashboard", "Pulse Data", 2100)
        add("Migrate to the new auth", "Atlas API", 2600)
        add("Recurring invoice templates", "Ledger", 3000)
        add("Summarize the user interviews", "Quick chats", 3400)
        add("Packaging colours moodboard", "Brand Refresh", 4200)
        return out.sorted { $0.lastActive > $1.lastActive }
    }
}
