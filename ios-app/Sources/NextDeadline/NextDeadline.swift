#if SWIFT_PACKAGE
import SharedStorage
#endif
import WidgetKit
import SwiftUI

struct NextEntry: TimelineEntry {
    let date: Date
    let title: String
    let course: String
    let due: Date?
}

struct NextProvider: TimelineProvider {
    func placeholder(in context: Context) -> NextEntry {
        NextEntry(date:Date(), title:"Lab report", course:"Physics", due:Date().addingTimeInterval(7200))
    }
    func getSnapshot(in context:Context,completion:@escaping (NextEntry)->Void) {
        completion(context.isPreview ? placeholder(in:context) : entries()[0])
    }
    func getTimeline(in context:Context,completion:@escaping (Timeline<NextEntry>)->Void) {
        completion(Timeline(entries:entries(),policy:.after(Date().addingTimeInterval(3600))))
    }
    private func entries() -> [NextEntry] {
        let now = Date()
        var cursor = now
        var result:[NextEntry] = []
        if let url = SharedStorage.folder?.appendingPathComponent("next.json"),
           let bytes = try? Data(contentsOf:url), let rows = try? JSONDecoder().decode([String].self,from:bytes) {
            for i in stride(from:0,to:rows.count,by:3) where i+2 < rows.count {
                guard let due = ISO8601DateFormatter().date(from:rows[i+2]), due > cursor else { continue }
                result.append(NextEntry(date:cursor,title:rows[i],course:rows[i+1],due:due))
                cursor = due
            }
        }
        result.append(NextEntry(date:cursor,title:"Open Assignment Sync",course:"Next deadline",due:nil))
        return result
    }
}

@main
struct NextDeadline: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind:"AssignmentNext",provider:NextProvider()) { entry in
            VStack(alignment:.leading,spacing:8) {
                Label(entry.course,systemImage:"bookmark.fill").font(.caption.bold()).lineLimit(1).foregroundStyle(Color(red:1,green:0.52,blue:0.2))
                Text(entry.title).font(.headline).lineLimit(3)
                if let due = entry.due { Text(due.formatted(date:.abbreviated,time:.shortened)).font(.caption) }
            }.foregroundStyle(.white).privacySensitive()
            .containerBackground(for:.widget) { Color(red:0.063,green:0.145,blue:0.29) }
        }.configurationDisplayName("Next deadline").description("See your next unsubmitted assignment.")
        .supportedFamilies([.systemSmall,.systemMedium])
    }
}
