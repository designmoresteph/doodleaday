// DoodleWidget.swift
//
// HOW TO ADD THIS TO YOUR PROJECT:
// 1. In Xcode: File → New → Target → Widget Extension → name it "DoodleWidget"
// 2. Add App Group capability to BOTH the main app target and DoodleWidget target:
//    Signing & Capabilities → + App Groups → "group.com.yourname.doodleaday"
// 3. Update DoodleStore in ContentView.swift to save to App Group container instead of UserDefaults
// 4. Move this file into the DoodleWidget target folder

import WidgetKit
import SwiftUI

private let appGroupID = "group.com.yourname.doodleaday" // ← update this

// MARK: - Shared Store (App Group)

struct WidgetDoodleStore {
    static var container: UserDefaults? { UserDefaults(suiteName: appGroupID) }

    static func thumbnailKey(_ dateString: String) -> String { "thumb_\(dateString)" }

    static func thumbnail(for dateString: String) -> UIImage? {
        guard let data = container?.data(forKey: thumbnailKey(dateString)) else { return nil }
        return UIImage(data: data)
    }

    static func allDoodleDates(in year: Int) -> [String] {
        guard let defaults = container else { return [] }
        let prefix = "thumb_\(year)-"
        return defaults.dictionaryRepresentation().keys
            .filter { $0.hasPrefix(prefix) }
            .sorted()
    }
}

// MARK: - Entry

struct DoodleEntry: TimelineEntry {
    let date: Date
    let thumbnails: [String: UIImage] // "yyyy-MM-dd" → image
    let streak: Int

    var year: Int { Calendar.current.component(.year, from: date) }

    var doodleCount: Int { thumbnails.count }

    static var placeholder: DoodleEntry {
        DoodleEntry(date: Date(), thumbnails: [:], streak: 0)
    }
}

// MARK: - Provider

struct DoodleProvider: TimelineProvider {
    func placeholder(in context: Context) -> DoodleEntry {
        .placeholder
    }

    func getSnapshot(in context: Context, completion: @escaping (DoodleEntry) -> Void) {
        completion(makeEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DoodleEntry>) -> Void) {
        let entry = makeEntry()
        // Refresh at midnight each day
        let midnight = Calendar.current.startOfDay(for: Date().addingTimeInterval(86400))
        completion(Timeline(entries: [entry], policy: .after(midnight)))
    }

    private func makeEntry() -> DoodleEntry {
        let year = Calendar.current.component(.year, from: Date())
        let dates = WidgetDoodleStore.allDoodleDates(in: year)
        var thumbs: [String: UIImage] = [:]
        for d in dates {
            if let img = WidgetDoodleStore.thumbnail(for: d) {
                thumbs[d] = img
            }
        }
        let streak = computeStreak()
        return DoodleEntry(date: Date(), thumbnails: thumbs, streak: streak)
    }

    private func computeStreak() -> Int {
        var streak = 0
        let cal = Calendar.current
        var day = Date()
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        while WidgetDoodleStore.thumbnail(for: f.string(from: day)) != nil {
            streak += 1
            day = cal.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return streak
    }
}

// MARK: - Year Grid Widget View

struct DoodleYearWidgetView: View {
    let entry: DoodleEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .systemSmall:  smallView
        case .systemMedium: mediumView
        default:            largeView
        }
    }

    // Small: streak + today's doodle
    var smallView: some View {
        ZStack {
            Color(red: 0.88, green: 0.88, blue: 0.92)
            VStack(spacing: 8) {
                if let todayThumb = entry.thumbnails[todayKey] {
                    Image(uiImage: todayThumb)
                        .resizable()
                        .aspectRatio(1, contentMode: .fill)
                        .frame(width: 80, height: 80)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                } else {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color(red: 0.97, green: 0.94, blue: 0.88))
                        .frame(width: 80, height: 80)
                        .overlay(Text("✏️").font(.system(size: 28)))
                }
                Text("\(entry.streak) day streak")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(Color(red: 0.45, green: 0.45, blue: 0.65))
            }
        }
    }

    // Medium: month grid (last 30 days)
    var mediumView: some View {
        ZStack {
            Color(red: 0.88, green: 0.88, blue: 0.92)
            VStack(alignment: .leading, spacing: 6) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 10), spacing: 4) {
                    ForEach(last30Days, id: \.self) { key in
                        dayCell(for: key, size: 22)
                    }
                }
                HStack {
                    Text(String(entry.year))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                    Spacer()
                    Text("\(entry.doodleCount) doodles")
                        .font(.system(size: 10, design: .monospaced))
                }
                .foregroundColor(Color(red: 0.45, green: 0.45, blue: 0.65))
            }
            .padding(12)
        }
    }

    // Large: full year grid
    var largeView: some View {
        ZStack {
            Color(red: 0.88, green: 0.88, blue: 0.92)
            VStack(alignment: .leading, spacing: 6) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 26), spacing: 3) {
                    ForEach(yearDays, id: \.self) { key in
                        dayCell(for: key, size: 16)
                    }
                }
                Spacer(minLength: 4)
                HStack {
                    Text(String(entry.year))
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                    Spacer()
                    Text("\(entry.doodleCount) days of doodling")
                        .font(.system(size: 11, design: .monospaced))
                }
                .foregroundColor(Color(red: 0.45, green: 0.45, blue: 0.65))
            }
            .padding(12)
        }
    }

    @ViewBuilder
    private func dayCell(for key: String, size: CGFloat) -> some View {
        if let img = entry.thumbnails[key] {
            Image(uiImage: img)
                .resizable()
                .aspectRatio(1, contentMode: .fill)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: 2))
        } else {
            Circle()
                .fill(Color(red: 0.60, green: 0.60, blue: 0.70).opacity(0.40))
                .frame(width: max(4, size * 0.3), height: max(4, size * 0.3))
                .frame(width: size, height: size)
        }
    }

    private var todayKey: String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    private var last30Days: [String] {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        return (0..<30).compactMap { Calendar.current.date(byAdding: .day, value: -29 + $0, to: Date()) }.map { f.string(from: $0) }
    }

    private var yearDays: [String] {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        let start = Calendar.current.date(from: DateComponents(year: entry.year, month: 1, day: 1))!
        return (0..<365).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: start) }.map { f.string(from: $0) }
    }
}

// MARK: - Widget Declaration

struct DoodleWidget: Widget {
    let kind = "DoodleWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DoodleProvider()) { entry in
            DoodleYearWidgetView(entry: entry)
        }
        .configurationDisplayName("Doodle A Day")
        .description("See your doodles for the year.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Widget Bundle (put in separate @main file in Widget target)

// @main
// struct DoodleWidgetBundle: WidgetBundle {
//     var body: some Widget {
//         DoodleWidget()
//     }
// }
