import SwiftUI
import UserNotifications

// MARK: - Drawing Tool

enum DrawingTool: String, Equatable, CaseIterable {
    case pen, pencil, crayon, eraser
    var lineWidth: CGFloat {
        switch self {
        case .pen: return 3; case .pencil: return 1.8
        case .crayon: return 14; case .eraser: return 32
        }
    }
    var strokeOpacity: Double {
        switch self {
        case .pen: return 1.0; case .pencil: return 0.72
        case .crayon: return 0.52; case .eraser: return 1.0
        }
    }
    var icon: String {
        switch self {
        case .pen: return "pencil.tip"; case .pencil: return "pencil"
        case .crayon: return "paintbrush.fill"
        case .eraser: return "eraser.fill"
        }
    }
    var label: String { rawValue.capitalized }
}

// MARK: - Stroke Model

struct StrokePoint: Codable { let x, y: Double }
struct StrokeColor: Codable {
    let r, g, b: Double
    var color: Color { Color(.sRGB, red: r, green: g, blue: b) }
    init(_ c: Color) {
        var cr: CGFloat = 0, cg: CGFloat = 0, cb: CGFloat = 0, ca: CGFloat = 0
        UIColor(c).getRed(&cr, green: &cg, blue: &cb, alpha: &ca)
        r = Double(cr); g = Double(cg); b = Double(cb)
    }
}
struct CodableStroke: Codable, Identifiable {
    let id: UUID; let points: [StrokePoint]; let color: StrokeColor; let tool: String
    let widthOverride: Double?
    init(points: [CGPoint], color: Color, tool: DrawingTool, widthOverride: CGFloat? = nil) {
        id = UUID()
        self.points = points.map { StrokePoint(x: $0.x, y: $0.y) }
        self.color = StrokeColor(color); self.tool = tool.rawValue
        self.widthOverride = widthOverride.map { Double($0) }
    }
    var cgPoints: [CGPoint] { points.map { CGPoint(x: $0.x, y: $0.y) } }
    var drawingTool: DrawingTool { DrawingTool(rawValue: tool) ?? .pen }
    var drawColor: Color { drawingTool == .eraser ? paperColor : color.color }
    var effectiveWidth: CGFloat { widthOverride.map { CGFloat($0) } ?? drawingTool.lineWidth }
}

// MARK: - Constants

private let paperColor    = Color(red: 0.97, green: 0.94, blue: 0.88)
private let accentPurple  = Color(red: 0.52, green: 0.25, blue: 0.88)
private let coverTopColor = Color(red: 0.74, green: 0.62, blue: 0.95)
private let coverBotColor = Color(red: 0.54, green: 0.44, blue: 0.88)
private let bindingGrad   = LinearGradient(
    colors: [Color(red: 0.80, green: 0.80, blue: 0.85), Color(red: 0.70, green: 0.70, blue: 0.76)],
    startPoint: .top, endPoint: .bottom)

// MARK: - DoodleStore (FileManager-backed)

struct DoodleStore {
    private static let fm = FileManager.default
    private static var docs: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
    private static func fmt(_ d: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; return f.string(from: d)
    }
    private static func doodleURL(_ d: Date) -> URL { docs.appendingPathComponent("doodle_\(fmt(d)).json") }
    private static func thumbURL(_ d: Date) -> URL  { docs.appendingPathComponent("thumb_\(fmt(d)).jpg") }

    static func save(_ strokes: [CodableStroke], for date: Date) {
        if let data = try? JSONEncoder().encode(strokes) { try? data.write(to: doodleURL(date)) }
    }
    static func load(for date: Date) -> [CodableStroke] {
        guard let data = try? Data(contentsOf: doodleURL(date)),
              let s = try? JSONDecoder().decode([CodableStroke].self, from: data) else { return [] }
        return s
    }
    static func saveThumb(_ data: Data, for date: Date) { try? data.write(to: thumbURL(date)) }
    static func loadThumb(for date: Date) -> UIImage? {
        guard let data = try? Data(contentsOf: thumbURL(date)) else { return nil }
        return UIImage(data: data)
    }
    static func hasDoodle(for date: Date) -> Bool { fm.fileExists(atPath: doodleURL(date).path) }
    static func streak() -> Int {
        var n = 0; var day = Date()
        while hasDoodle(for: day) {
            n += 1
            guard let prev = Calendar.current.date(byAdding: .day, value: -1, to: day) else { break }
            day = prev
        }
        return n
    }
    static func firstDoodleDate() -> Date? {
        guard let files = try? fm.contentsOfDirectory(atPath: docs.path) else { return nil }
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        return files
            .filter { $0.hasPrefix("doodle_") && $0.hasSuffix(".json") }
            .compactMap { f.date(from: $0.replacingOccurrences(of: "doodle_", with: "").replacingOccurrences(of: ".json", with: "")) }
            .sorted().first
    }

    // One-time migration from legacy UserDefaults storage
    static func migrateIfNeeded() {
        guard !UserDefaults.standard.bool(forKey: "didMigrateToFileSystem") else { return }
        for (key, value) in UserDefaults.standard.dictionaryRepresentation() {
            guard let data = value as? Data else { continue }
            if key.hasPrefix("doodle_") {
                let name = key + ".json"
                let url = docs.appendingPathComponent(name)
                if !fm.fileExists(atPath: url.path) { try? data.write(to: url) }
                UserDefaults.standard.removeObject(forKey: key)
            } else if key.hasPrefix("thumb_") {
                let name = key + ".jpg"
                let url = docs.appendingPathComponent(name)
                if !fm.fileExists(atPath: url.path) { try? data.write(to: url) }
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        UserDefaults.standard.set(true, forKey: "didMigrateToFileSystem")
    }
}

// MARK: - CoverStore

struct CoverStore {
    private static let fm = FileManager.default
    private static var url: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("cover.png")
    }
    static func save(_ image: UIImage) { try? image.pngData()?.write(to: url) }
    static func load() -> UIImage? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }
    static var journalName: String {
        get { UserDefaults.standard.string(forKey: "journalName") ?? "Doodle A Day" }
        set { UserDefaults.standard.set(newValue, forKey: "journalName") }
    }
}

// MARK: - Notifications

func scheduleNotification(hour: Int, minute: Int) {
    let c = UNUserNotificationCenter.current()
    c.removeAllPendingNotificationRequests()
    let content = UNMutableNotificationContent()
    content.title = "Time to doodle"; content.body = "Your daily prompt is waiting."; content.sound = .default
    var comps = DateComponents(); comps.hour = hour; comps.minute = minute
    c.add(UNNotificationRequest(identifier: "daily", content: content,
                                trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)))
}

// MARK: - Daily Prompts (365)

struct DailyPrompts {
    static let all: [String] = [
        "something that made you smile today",
        "the moon from where you are",
        "your morning cup",
        "a moment of quiet you had",
        "stars tonight",
        "a face you love",
        "ocean in your mind",
        "what rest looked like today",
        "your favorite corner",
        "something beautiful you almost missed",
        "a cat in your life",
        "the view from your window",
        "something small that mattered",
        "grass in the wind",
        "a chair you love",
        "who you thought of today",
        "morning light today",
        "something on your desk right now",
        "where you felt most yourself today",
        "something growing",
        "your hands today",
        "what made today worth it",
        "the sky right now",
        "the book you're reading",
        "a moment of joy, however small",
        "a tree you love",
        "something worn in and familiar",
        "what home felt like today",
        "rain on a window today",
        "your walk today",
        "a kindness you received",
        "the horizon you're imagining",
        "a meal that felt like love",
        "something you're proud of today",
        "a cloud that caught your eye",
        "your shoes today",
        "a conversation worth keeping",
        "what the season feels like today",
        "something borrowed",
        "what made you laugh today",
        "something wild and small",
        "a door you walk through often",
        "something that surprised you",
        "the color of the light today",
        "the light in your room right now",
        "a small victory",
        "a bird you noticed",
        "something you made",
        "what you're grateful for right now",
        "water you want to be near",
        "a sound you love",
        "something you couldn't stop thinking about",
        "a flower you keep thinking about",
        "your street today",
        "a comfort you returned to",
        "the forest in your mind",
        "the inside of a bag",
        "what made you feel less alone",
        "what wind feels like today",
        "something waiting to be used",
        "something that moved you",
        "moonlight on something",
        "a shelf and what's on it",
        "a person who made your day better",
        "a field you'd want to sit in",
        "something old and cherished",
        "what took your breath away today",
        "the ocean at night",
        "your reflection today",
        "something you noticed for the first time",
        "stars from your window",
        "a shadow you noticed",
        "a ritual that grounds you",
        "a cat sleeping",
        "the texture of something nearby",
        "what you needed today",
        "tall grass moving",
        "something that needs fixing",
        "something worth celebrating",
        "morning fog",
        "a pattern you love",
        "a smell that brought you back",
        "tide coming in",
        "something that came in the mail",
        "what you'd want to remember about today",
        "something that bloomed",
        "a photograph in your mind",
        "something good that happened quietly",
        "leaves right now",
        "the smell of something cooking",
        "a place you went to in your mind",
        "the sound of rain",
        "something folded",
        "what felt true today",
        "a quiet path",
        "your neighborhood today",
        "something that gave you hope",
        "sunlight through something",
        "a window from inside",
        "a texture you noticed",
        "a single wave",
        "something tangled",
        "what slowed you down today",
        "the moon's shape tonight",
        "a tool you reach for",
        "something you're learning to love",
        "a garden you love",
        "the end of the day",
        "what you wanted to say but didn't",
        "something rooted and still",
        "something half-finished",
        "a moment you wished would last",
        "what the earth smells like after rain",
        "a clock or the feeling of time",
        "something that felt like enough",
        "a river in your mind",
        "something wrapped up",
        "what you were worried about that turned out fine",
        "fireflies",
        "your bedside right now",
        "a gift you didn't expect",
        "the color of sunset today",
        "a color you can't stop seeing",
        "what felt simple and good today",
        "bare branches",
        "something you've been carrying",
        "today, in one image",
        "moss on something old",
        "a vehicle that took you somewhere",
        "the feeling of this morning",
        "a hill you'd climb",
        "the feeling of clean sheets",
        "something only you would notice",
        "the weight of the night sky",
        "something stacked",
        "what the sea is doing right now",
        "a mark you made",
        "a cat in sunlight",
        "something lit from within",
        "stones under water",
        "the quiet after noise",
        "a meadow you've never been to",
        "your feet today",
        "what winter feels like today",
        "something in the background",
        "the beginning of something",
        "something you return to when you're tired",
        "the last good meal",
        "a sound that calms you",
        "what you were doing at noon today",
        "someone's hands you know well",
        "the smell of something you love",
        "a room you keep going back to",
        "what growing feels like",
        "something shared",
        "the light before dark",
        "a habit that holds you together",
        "what today tasted like",
        "something you've outgrown",
        "the middle of something",
        "a letter you'd write",
        "what patience looks like",
        "something that came back to you",
        "the color of your mood today",
        "a door that opened",
        "what tenderness looks like",
        "the last thing that delighted you",
        "a voice you love",
        "something you finally let go",
        "a corner of nature you found today",
        "the feeling of arriving somewhere",
        "something you protected",
        "what longing looks like",
        "a simple pleasure from today",
        "the most beautiful thing in the room",
        "what you'd draw if you weren't afraid",
        "something that held your attention",
        "a sound from childhood",
        "what gentleness looks like",
        "something unfinished that you love",
        "the way light moves today",
        "a word that kept coming up",
        "what you were made of today",
        "a small ceremony you have",
        "the thing you almost forgot",
        "what abundance looks like",
        "a quiet act of love you witnessed",
        "something that felt right",
        "the edge of something",
        "what being held feels like",
        "a moment of stillness",
        "something that anchors you",
        "the last time you were outside",
        "what you wore today",
        "a thought you kept returning to",
        "something that deserves more attention",
        "the way your body felt today",
        "what clarity looks like",
        "a sound the night makes",
        "something that has stayed with you for years",
        "the last time you felt proud",
        "a window and what's beyond it",
        "what you notice first in a room",
        "something that smells like home",
        "the best part of today so far",
        "a quiet moment between tasks",
        "what belonging feels like",
        "something you did slowly",
        "the weight of something you love",
        "a plant in your life",
        "what tired looks like",
        "something you keep meaning to say",
        "the sky at the time you woke up",
        "a small kindness you gave",
        "what grief looks like, softly",
        "something you inherited",
        "the feeling of a good book",
        "what change looks like today",
        "a place you've never been but think about",
        "something that made the ordinary beautiful",
        "the last sunset you really saw",
        "what you'd save in a fire",
        "a season memory",
        "something round and whole",
        "the last time you felt free",
        "what enough looks like",
        "a person who taught you something",
        "something that happened slowly",
        "the feeling after a hard thing",
        "what you made with your hands recently",
        "a light you keep returning to",
        "something true about today",
        "the way something familiar looked today",
        "what you'd tell your younger self to notice",
        "a river, real or imagined",
        "something that surprised you with its beauty",
        "the feeling of something almost finished",
        "what wonder looks like today",
        "a cat, any cat",
        "the ocean floor in your mind",
        "something simple you did well",
        "what the morning asked of you",
        "a tree in the wind",
        "something you love that no one else notices",
        "the last time you felt completely present",
        "what silence looks like",
        "a meal you'd make for someone you love",
        "something in bloom, somewhere",
        "what the night air feels like",
        "the last song that stayed with you",
        "something you didn't expect to love",
        "where you go when you need to think",
        "what courage looked like today",
        "a field of something",
        "the last time you felt light",
        "what you hope for, quietly",
        "a detail in something ordinary",
        "the moon and what it's doing",
        "something you made peace with",
        "what your hands do when you're calm",
        "a place that healed you",
        "the feeling of rain",
        "what you want more of",
        "something you noticed about the sky today",
        "the last animal you saw",
        "what being known feels like",
        "a plant reaching for light",
        "something you'd revisit",
        "the color of the sea today",
        "what patience sounds like",
        "a shadow in the afternoon",
        "something ancient",
        "the last good walk",
        "what you love about this time of year",
        "a cat at a window",
        "the horizon at dusk",
        "something soft",
        "what a good day looks like",
        "the last time you made someone smile",
        "something you carry that isn't heavy",
        "stars you can't see but know are there",
        "what the dark feels like tonight",
        "a texture you'd want to touch",
        "something that comes back every year",
        "the sea in the morning",
        "what you'd want someone to find",
        "a corner of your home you love",
        "something you watched for a long time",
        "what the light does in late afternoon",
        "a thing that is quietly perfect",
        "the last time nature stopped you",
        "what gratitude looks like in your hands",
        "a smell from outside today",
        "something that connects you to others",
        "the last time you felt at peace",
        "a wish, drawn",
        "the moon in someone else's sky",
        "something unspoken but understood",
        "what you're becoming",
        "the first thing you noticed today",
        "a small world within a bigger one",
        "what love looked like today",
        "the feeling of something familiar",
        "a sound from nature today",
        "what you chose today",
        "something that softened you",
        "the last time you watched the sky",
        "what you built today, even if small",
        "a breath you took",
        "the feeling of clean air",
        "something wild you saw today",
        "what this season is teaching you",
        "a light in a window at night",
        "the road you take every day, seen differently",
        "something tender",
        "what you let in today",
        "a flower past its peak",
        "the sound of water nearby",
        "what you released today",
        "something that will outlast you",
        "the quiet middle of the night",
        "what a new day looks like",
        "a cat finding warmth",
        "the color of the clouds today",
        "something you did for the first time",
        "what belonging to a place feels like",
        "a view from higher up",
        "the last time you felt wonder",
        "something cracked and still beautiful",
        "the sea at low tide",
        "something in the corner of your eye",
        "what you noticed on your way somewhere",
        "a night sky you want to remember",
        "something that asks nothing of you",
        "the last gift of the day",
        "what your heart looked like today",
        "a color you've been seeing everywhere",
        "something that deserves a drawing",
        "the feeling before sleep",
        "a hill and the sky above it",
        "what you'd draw if no one would see it",
        "something from the earth",
        "the light on water",
        "what you're grateful your eyes can see",
        "a moment between moments",
        "something that grounds you to now",
        "the last time you felt enough",
        "what the dark brings that the day doesn't",
        "a mark the world made on you",
        "something you loved before you could name it",
        "the last time the sky surprised you",
        "what you want to carry into tomorrow",
        "something that felt like grace",
        "a small corner of nature, just yours",
        "what today gave you",
        "the moon, again, always",
        "something that made the world feel big",
        "what you noticed that no one else did",
        "the last thing that made you stop",
        "something worth returning to",
        "what today meant"
    ]
    static func prompt(for date: Date = Date()) -> String? {
        let day = Calendar.current.ordinality(of: .day, in: .year, for: date) ?? 1
        return all[(day - 1) % all.count]
    }
}

// MARK: - Stroke Renderer

private func smoothPath(_ pts: [CGPoint]) -> Path {
    var p = Path()
    guard !pts.isEmpty else { return p }
    p.move(to: pts[0])
    guard pts.count > 1 else { return p }
    for i in 1..<pts.count - 1 {
        let mid = CGPoint(x: (pts[i].x + pts[i+1].x)/2, y: (pts[i].y + pts[i+1].y)/2)
        p.addQuadCurve(to: mid, control: pts[i])
    }
    p.addLine(to: pts[pts.count - 1])
    return p
}

private func shifted(_ pts: [CGPoint], dx: CGFloat, dy: CGFloat) -> [CGPoint] {
    pts.map { CGPoint(x: $0.x + dx, y: $0.y + dy) }
}

// Dispatch to per-tool renderer
private func drawPath(_ pts: [CGPoint], color: Color, tool: DrawingTool,
                      ctx: inout GraphicsContext, bgColor: Color = paperColor,
                      lineWidth: CGFloat? = nil) {
    guard !pts.isEmpty else { return }
    let w = lineWidth ?? tool.lineWidth
    let c = tool == .eraser ? bgColor : color
    switch tool {
    case .pen:   renderPen(pts, color: c, width: w, ctx: &ctx)
    case .pencil: renderPencil(pts, color: c, width: w, ctx: &ctx)
    case .crayon: renderCrayon(pts, color: c, width: w, ctx: &ctx)
    case .eraser: renderPen(pts, color: c, width: w, ctx: &ctx)
    }
}

// Pen — clean, opaque ink line
private func renderPen(_ pts: [CGPoint], color: Color, width: CGFloat, ctx: inout GraphicsContext) {
    let style = StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
    if pts.count == 1 {
        let r = width / 2
        ctx.fill(Path(ellipseIn: CGRect(x: pts[0].x-r, y: pts[0].y-r, width: r*2, height: r*2)),
                 with: .color(color))
        return
    }
    ctx.stroke(smoothPath(pts), with: .color(color), style: style)
}

// Pencil — multi-pass graphite grain, desaturated toward gray
private func renderPencil(_ pts: [CGPoint], color: Color, width: CGFloat, ctx: inout GraphicsContext) {
    // Shift toward graphite
    let ui = UIColor(color)
    var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
    ui.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
    let graphite = Color(UIColor(hue: h, saturation: s * 0.22, brightness: min(b, 0.80), alpha: a))

    // Five overlapping passes at sub-pixel offsets — simulates graphite grain
    let passes: [(CGFloat, CGFloat, Double, CGFloat)] = [
        ( 0.0,  0.0, 0.55, 1.00),
        (-0.7,  0.4, 0.22, 0.75),
        ( 0.8, -0.5, 0.18, 0.65),
        (-0.4, -0.7, 0.14, 0.55),
        ( 0.5,  0.7, 0.10, 0.45),
    ]
    for (dx, dy, alpha, wf) in passes {
        let pts2 = shifted(pts, dx: dx, dy: dy)
        if pts2.count == 1 {
            let r = (width * wf) / 2
            ctx.fill(Path(ellipseIn: CGRect(x: pts2[0].x-r, y: pts2[0].y-r, width: r*2, height: r*2)),
                     with: .color(graphite.opacity(alpha)))
        } else {
            ctx.stroke(smoothPath(pts2), with: .color(graphite.opacity(alpha)),
                       style: StrokeStyle(lineWidth: width * wf, lineCap: .round, lineJoin: .round))
        }
    }
}

// Crayon — waxy base coat + grain streaks within the stroke area
private func renderCrayon(_ pts: [CGPoint], color: Color, width: CGFloat, ctx: inout GraphicsContext) {
    let cap: CGFloat = min(width, 44)

    // Base waxy coat
    if pts.count == 1 {
        let r = width / 2
        ctx.fill(Path(ellipseIn: CGRect(x: pts[0].x-r, y: pts[0].y-r, width: r*2, height: r*2)),
                 with: .color(color.opacity(0.50)))
    } else {
        ctx.stroke(smoothPath(pts), with: .color(color.opacity(0.50)),
                   style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    // Wax grain — thin lines at varying offsets inside the stroke
    let grain: [(CGFloat, CGFloat, Double)] = [
        (-cap*0.30,  0,        0.13),
        (-cap*0.15,  0,        0.10),
        ( cap*0.15,  0,        0.10),
        ( cap*0.30,  0,        0.13),
        ( 0,        -cap*0.25, 0.09),
        ( 0,         cap*0.25, 0.09),
        (-cap*0.22,  cap*0.18, 0.07),
        ( cap*0.22, -cap*0.18, 0.07),
    ]
    for (dx, dy, alpha) in grain {
        let pts2 = shifted(pts, dx: dx, dy: dy)
        if pts2.count == 1 {
            let r: CGFloat = 1.8
            ctx.fill(Path(ellipseIn: CGRect(x: pts2[0].x-r, y: pts2[0].y-r, width: r*2, height: r*2)),
                     with: .color(color.opacity(alpha)))
        } else {
            ctx.stroke(smoothPath(pts2), with: .color(color.opacity(alpha)),
                       style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
        }
    }
}

// MARK: - Thumbnail Renderer

@MainActor
func renderThumbnail(strokes: [CodableStroke], size: CGFloat) -> UIImage? {
    struct V: View {
        let s: [CodableStroke]; let sz: CGFloat
        var body: some View {
            ZStack {
                paperColor
                Canvas { ctx, _ in for stroke in s { drawPath(stroke.cgPoints, color: stroke.drawColor, tool: stroke.drawingTool, ctx: &ctx) } }
                    .drawingGroup()
            }.frame(width: sz, height: sz)
        }
    }
    let r = ImageRenderer(content: V(s: strokes, sz: size)); r.scale = 1.0
    return r.uiImage?.preparingThumbnail(of: CGSize(width: 150, height: 150))
}

// MARK: - Cover Renderer

@MainActor
func renderCoverImage(strokes: [CodableStroke], size: CGFloat, name: String) -> UIImage? {
    struct V: View {
        let s: [CodableStroke]; let sz: CGFloat; let name: String
        var body: some View {
            ZStack {
                LinearGradient(colors: [coverTopColor, coverBotColor], startPoint: .topLeading, endPoint: .bottomTrailing)
                if s.isEmpty {
                    Text(name).font(.system(size: 40, weight: .black, design: .rounded)).foregroundColor(.white)
                } else {
                    Canvas { ctx, _ in for stroke in s { drawPath(stroke.cgPoints, color: stroke.drawColor, tool: stroke.drawingTool, ctx: &ctx, bgColor: .clear) } }
                        .drawingGroup()
                }
            }.frame(width: sz, height: sz)
        }
    }
    let r = ImageRenderer(content: V(s: strokes, sz: size, name: name)); r.scale = UIScreen.main.scale
    return r.uiImage
}

// MARK: - Share Helper

@MainActor
func shareCanvas(strokes: [CodableStroke], size: CGFloat) {
    struct V: View {
        let s: [CodableStroke]; let sz: CGFloat
        var body: some View {
            ZStack {
                paperColor
                Canvas { ctx, _ in for stroke in s { drawPath(stroke.cgPoints, color: stroke.drawColor, tool: stroke.drawingTool, ctx: &ctx) } }
                    .drawingGroup()
            }.frame(width: sz, height: sz)
        }
    }
    let r = ImageRenderer(content: V(s: strokes, sz: size)); r.scale = UIScreen.main.scale
    guard let img = r.uiImage else { return }
    let av = UIActivityViewController(activityItems: [img], applicationActivities: nil)
    guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
          let root = scene.keyWindow?.rootViewController else { return }
    var top = root
    while let presented = top.presentedViewController { top = presented }
    av.popoverPresentationController?.sourceView = top.view
    top.present(av, animated: true)
}

// MARK: - Root

struct ContentView: View {
    @AppStorage("hasCompletedOnboarding") private var done = false
    @State private var flipAngle: Double = 0
    @State private var phase: OpenPhase = .cover
    @State private var coverImage: UIImage?

    enum OpenPhase { case cover, pages, done }

    var body: some View {
        if !done {
            OnboardingView { coverImage = CoverStore.load(); done = true }
        } else {
            ZStack {
                MainAppView()
                switch phase {
                case .cover:
                    SplashView(flipAngle: flipAngle, coverImage: coverImage ?? CoverStore.load())
                        .ignoresSafeArea()
                case .pages:
                    PageFlipSequenceView { withAnimation(.easeIn(duration: 0.2)) { phase = .done } }
                        .ignoresSafeArea()
                case .done:
                    EmptyView()
                }
            }
            .ignoresSafeArea()
            .onAppear {
                DoodleStore.migrateIfNeeded()
                coverImage = CoverStore.load()
                // Cover flip: 0.5s — then hand off to page flip
                withAnimation(.easeInOut(duration: 0.5)) { flipAngle = -180 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.52) { phase = .pages }
            }
        }
    }
}

// MARK: - Page Flip Sequence

struct PageFlipSequenceView: View {
    let onComplete: () -> Void

    @State private var pages: [UIImage] = []
    @State private var currentIndex: Int = 0
    @State private var pageOpacity: Double = 1

    private let side: CGFloat = UIScreen.main.bounds.width - 40

    var body: some View {
        ZStack {
            Color(red: 0.96, green: 0.93, blue: 1.0)

            if !pages.isEmpty, currentIndex < pages.count {
                VStack(spacing: 0) {
                    ZStack { bindingGrad; CoilView(count: 13, width: side) }
                        .frame(width: side, height: 42)
                    Image(uiImage: pages[currentIndex])
                        .resizable()
                        .aspectRatio(1, contentMode: .fill)
                        .frame(width: side, height: side)
                        .clipped()
                }
                .background(
                    ZStack(alignment: .bottomTrailing) {
                        RoundedRectangle(cornerRadius: 3).fill(Color(red: 0.84, green: 0.82, blue: 0.78)).offset(x: 4, y: 4)
                        RoundedRectangle(cornerRadius: 3).fill(Color(red: 0.90, green: 0.88, blue: 0.84)).offset(x: 2, y: 2)
                    }
                )
                .shadow(color: .black.opacity(0.22), radius: 18, x: 0, y: 8)
                .opacity(pageOpacity)
            }
        }
        .onAppear { loadAndFlip() }
    }

    private func loadAndFlip() {
        // Collect dates that have thumbnails, excluding today, sorted oldest→newest
        let fm = FileManager.default
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        guard let files = try? fm.contentsOfDirectory(atPath: docs.path) else { onComplete(); return }

        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        let cal = Calendar.current
        let dates = files
            .filter { $0.hasPrefix("thumb_") && $0.hasSuffix(".jpg") }
            .compactMap { name -> Date? in
                let s = name.replacingOccurrences(of: "thumb_", with: "").replacingOccurrences(of: ".jpg", with: "")
                return f.date(from: s)
            }
            .filter { !cal.isDateInToday($0) }
            .sorted()

        guard !dates.isEmpty else { onComplete(); return }

        // Sample at most 14 pages so each gets ~70ms at 1s total — fast enough to feel like flipping
        let maxPages = 14
        let sampled: [Date] = dates.count <= maxPages ? dates : {
            let step = Double(dates.count - 1) / Double(maxPages - 1)
            return (0..<maxPages).map { dates[min(Int(Double($0) * step), dates.count - 1)] }
        }()

        pages = sampled.compactMap { DoodleStore.loadThumb(for: $0) }
        guard !pages.isEmpty else { onComplete(); return }

        let perPage: Double = min(1.0 / Double(pages.count), 0.12) // max 120ms each, total ≤ 1.0s
        flip(index: 0, perPage: perPage)
    }

    private func flip(index: Int, perPage: Double) {
        guard index < pages.count else {
            withAnimation(.easeIn(duration: 0.15)) { pageOpacity = 0 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { onComplete() }
            return
        }
        // Brief white flash between pages to simulate paper catching light
        withAnimation(.easeOut(duration: perPage * 0.25)) { pageOpacity = 0.55 }
        DispatchQueue.main.asyncAfter(deadline: .now() + perPage * 0.25) {
            currentIndex = index
            withAnimation(.easeIn(duration: perPage * 0.25)) { pageOpacity = 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + perPage * 0.75) {
                flip(index: index + 1, perPage: perPage)
            }
        }
    }
}

// MARK: - Onboarding

struct OnboardingView: View {
    @AppStorage("promptsEnabled") private var promptsEnabled = true
    @AppStorage("notifHour") private var notifHour = 9
    @AppStorage("notifMinute") private var notifMinute = 0
    @AppStorage("notifEnabled") private var notifEnabled = false
    @State private var page = 0
    @State private var showCoverDraw = false
    let onFinish: () -> Void

    var body: some View {
        ZStack {
            Color(red: 0.96, green: 0.93, blue: 1.0).ignoresSafeArea()
            Group {
                switch page {
                case 0: welcomePage
                case 1: promptsPage
                default: notifPage
                }
            }
            .transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading)))
            .animation(.spring(response: 0.4), value: page)
        }
        .fullScreenCover(isPresented: $showCoverDraw) {
            CoverDrawView(journalName: "Doodle A Day") { onFinish() }
        }
    }

    private func next() { withAnimation { page += 1 } }

    var welcomePage: some View {
        VStack(spacing: 40) {
            Spacer()
            VStack(spacing: 0) {
                CoilView(count: 8, width: 200).frame(height: 36)
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(LinearGradient(colors: [coverTopColor, coverBotColor], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .shadow(color: .black.opacity(0.18), radius: 14, y: 8)
                    VStack(spacing: 8) {
                        Image(systemName: "pencil").font(.system(size: 40, weight: .light)).foregroundColor(.white.opacity(0.85))
                        Text("doodle\na day").font(.system(size: 26, weight: .black, design: .rounded))
                            .multilineTextAlignment(.center).foregroundColor(.white)
                    }
                }.frame(width: 200, height: 200)
            }
            VStack(spacing: 10) {
                Text("One drawing. Every day.").font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundColor(Color(red: 0.2, green: 0.12, blue: 0.38))
                Text("Build a tiny creative habit,\none doodle at a time.")
                    .font(.system(size: 16)).foregroundColor(.secondary).multilineTextAlignment(.center)
            }
            Spacer()
            primaryBtn("Get Started", action: next)
        }.padding(.horizontal, 32).padding(.bottom, 48)
    }

    var promptsPage: some View {
        VStack(spacing: 36) {
            Spacer()
            VStack(spacing: 16) {
                Image(systemName: "sparkles").font(.system(size: 48, weight: .light)).foregroundColor(accentPurple)
                Text("Daily Prompts").font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(Color(red: 0.2, green: 0.12, blue: 0.38))
                Text("A new idea every day — \"cat\", \"golden hour\". The same prompt lands on the same date every year, so you can see how your style grows.")
                    .font(.system(size: 15)).foregroundColor(.secondary).multilineTextAlignment(.center)
            }
            HStack(spacing: 12) {
                ForEach(["cat","cloud","moon"], id: \.self) { p in
                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 8).fill(paperColor).frame(width: 74, height: 74)
                            .shadow(color: .black.opacity(0.08), radius: 6)
                        Text(p).font(.system(size: 12, weight: .semibold)).foregroundColor(accentPurple)
                    }
                }
            }
            Spacer()
            VStack(spacing: 10) {
                primaryBtn("Yes, give me prompts") { promptsEnabled = true; next() }
                ghostBtn("I'll draw freely") { promptsEnabled = false; next() }
            }
        }.padding(.horizontal, 32).padding(.bottom, 48)
    }

    var notifPage: some View {
        VStack(spacing: 36) {
            Spacer()
            VStack(spacing: 16) {
                Image(systemName: "bell").font(.system(size: 48, weight: .light)).foregroundColor(accentPurple)
                Text("Daily Reminder").font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(Color(red: 0.2, green: 0.12, blue: 0.38))
                Text("A gentle nudge to keep your streak alive.").font(.system(size: 15)).foregroundColor(.secondary)
            }
            VStack(spacing: 4) {
                Text("Remind me at").font(.system(size: 14)).foregroundColor(.secondary)
                DatePicker("", selection: Binding(
                    get: { Calendar.current.date(from: DateComponents(hour: notifHour, minute: notifMinute)) ?? Date() },
                    set: { d in
                        notifHour = Calendar.current.component(.hour, from: d)
                        notifMinute = Calendar.current.component(.minute, from: d)
                    }), displayedComponents: .hourAndMinute)
                .labelsHidden().datePickerStyle(.wheel).frame(maxHeight: 140)
            }
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 16).fill(paperColor))
            .padding(.horizontal, 32)
            Spacer()
            VStack(spacing: 10) {
                primaryBtn("Enable Reminders") {
                    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
                        DispatchQueue.main.async {
                            notifEnabled = granted
                            if granted { scheduleNotification(hour: notifHour, minute: notifMinute) }
                            showCoverDraw = true
                        }
                    }
                }
                ghostBtn("Skip for now") { showCoverDraw = true }
            }
        }.padding(.horizontal, 32).padding(.bottom, 48)
    }

    @ViewBuilder func primaryBtn(_ t: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(.system(size: 17, weight: .semibold)).foregroundColor(.white)
                .frame(maxWidth: .infinity).padding(.vertical, 15)
                .background(RoundedRectangle(cornerRadius: 16).fill(accentPurple))
        }
    }
    @ViewBuilder func ghostBtn(_ t: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(.system(size: 16)).foregroundColor(.secondary).padding(.vertical, 8)
        }
    }
}

// MARK: - Cover Draw View

struct CoverDrawView: View {
    let journalName: String; let onDone: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var strokes: [CodableStroke] = []
    @State private var currentPoints: [CGPoint] = []
    @State private var selectedTool: DrawingTool = .pen
    @State private var selectedColor: Color = .white
    @State private var selectedPalIdx = 0
    @State private var isSaving = false
    private let palette: [Color] = [
        .white, Color(red: 1.0, green: 0.92, blue: 0.35), Color(red: 0.38, green: 1.0, blue: 0.82),
        Color(red: 1.0, green: 0.50, blue: 0.52), Color(red: 0.45, green: 1.0, blue: 0.55),
        Color(red: 0.35, green: 0.80, blue: 1.0), Color(red: 1.0, green: 0.60, blue: 0.25),
        Color(red: 0.20, green: 0.20, blue: 0.30)
    ]
    private var side: CGFloat { UIScreen.main.bounds.width - 64 }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                Spacer(minLength: 12)
                Text("Draw anything — it shows on your cover when the app opens")
                    .font(.system(size: 12)).foregroundColor(.secondary).multilineTextAlignment(.center)
                    .padding(.horizontal, 32).padding(.bottom, 10)
                ZStack {
                    LinearGradient(colors: [coverTopColor, coverBotColor], startPoint: .topLeading, endPoint: .bottomTrailing)
                    if strokes.isEmpty {
                        Text("tap & draw").font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.5))
                    }
                    Canvas { ctx, _ in
                        for s in strokes { drawPath(s.cgPoints, color: s.drawColor, tool: s.drawingTool, ctx: &ctx, bgColor: .clear) }
                        if !currentPoints.isEmpty { drawPath(currentPoints, color: selectedColor, tool: selectedTool, ctx: &ctx, bgColor: .clear) }
                    }
                    .drawingGroup()
                    .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
                        .onChanged { v in currentPoints.append(v.location) }
                        .onEnded { _ in
                            guard !currentPoints.isEmpty else { return }
                            strokes.append(CodableStroke(points: currentPoints, color: selectedColor, tool: selectedTool))
                            currentPoints = []
                        })
                }
                .frame(width: side, height: side).clipShape(RoundedRectangle(cornerRadius: 8))
                .shadow(color: .black.opacity(0.22), radius: 16, y: 8)
                Spacer(minLength: 20)
                VStack(spacing: 10) {
                    HStack(spacing: 8) {
                        ForEach(0..<palette.count, id: \.self) { i in
                            let active = selectedPalIdx == i && selectedTool != .eraser
                            Button {
                                selectedPalIdx = i; selectedColor = palette[i]
                                if selectedTool == .eraser { selectedTool = .pen }
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            } label: {
                                ZStack {
                                    Circle().fill(palette[i]).frame(width: 28, height: 28)
                                    if active { Circle().strokeBorder(.white.opacity(0.8), lineWidth: 2).frame(width: 28, height: 28) }
                                    if i == 0 { Circle().strokeBorder(Color(.systemGray4), lineWidth: 1).frame(width: 28, height: 28) }
                                }
                                .scaleEffect(active ? 1.12 : 1.0).animation(.spring(response: 0.2), value: active)
                            }
                        }
                    }
                    HStack(spacing: 4) {
                        ForEach([DrawingTool.pen, .pencil, .eraser], id: \.self) { t in
                            let on = selectedTool == t
                            Button { selectedTool = t; UIImpactFeedbackGenerator(style: .light).impactOccurred() } label: {
                                VStack(spacing: 2) {
                                    Image(systemName: t.icon).font(.system(size: 17, weight: on ? .semibold : .regular))
                                        .foregroundColor(on ? accentPurple : .gray).frame(width: 46, height: 32)
                                        .background(RoundedRectangle(cornerRadius: 8).fill(on ? accentPurple.opacity(0.12) : .clear))
                                    Text(t.label).font(.system(size: 9, weight: on ? .medium : .regular))
                                        .foregroundColor(on ? accentPurple : Color(.systemGray2))
                                }
                            }
                        }
                        Divider().frame(height: 26).padding(.horizontal, 4)
                        Button { if !strokes.isEmpty { strokes.removeLast() } } label: {
                            VStack(spacing: 2) {
                                Image(systemName: "arrow.uturn.backward").font(.system(size: 17)).foregroundColor(.gray)
                                    .frame(width: 46, height: 32)
                                Text("Undo").font(.system(size: 9)).foregroundColor(Color(.systemGray2))
                            }
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 14)
                .background(RoundedRectangle(cornerRadius: 24).fill(.white).shadow(color: .black.opacity(0.08), radius: 18, y: -3))
                .padding(.horizontal, 16)
                Spacer(minLength: 20)
            }
            .background(Color(red: 0.96, green: 0.93, blue: 1.0))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Your Cover").font(.system(size: 16, weight: .semibold))
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        isSaving = true
                        Task { @MainActor in
                            if let img = renderCoverImage(strokes: strokes, size: side, name: journalName) { CoverStore.save(img) }
                            isSaving = false; dismiss(); onDone()
                        }
                    } label: {
                        if isSaving { ProgressView().tint(accentPurple) }
                        else { Text("Done").font(.system(size: 16, weight: .semibold)).foregroundColor(accentPurple) }
                    }.disabled(isSaving)
                }
            }
        }
    }
}

// MARK: - Coil View

struct CoilView: View {
    let count: Int; let width: CGFloat
    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { _ in
                Spacer()
                ZStack {
                    Ellipse().fill(Color.black.opacity(0.14)).frame(width: 16, height: 19).offset(y: 2)
                    Ellipse()
                        .fill(LinearGradient(colors: [Color(red: 0.82, green: 0.88, blue: 1.0), Color(red: 0.48, green: 0.62, blue: 0.94)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 16, height: 19)
                    Ellipse().fill(Color(red: 0.72, green: 0.72, blue: 0.78).opacity(0.9)).frame(width: 8, height: 11)
                    Ellipse().fill(Color.white.opacity(0.7)).frame(width: 5, height: 6).offset(x: -3, y: -4)
                }
                Spacer()
            }
        }.frame(width: width)
    }
}

// MARK: - Notebook Frame

struct NotebookFrame<Content: View>: View {
    let width: CGFloat; let contentHeight: CGFloat; let coilCount: Int
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(spacing: 0) {
            ZStack { bindingGrad; CoilView(count: coilCount, width: width) }.frame(width: width, height: 42)
            ZStack(alignment: .topLeading) {
                paperColor
                content()
                PaperGrain().allowsHitTesting(false)
                LinearGradient(colors: [Color.black.opacity(0.09), Color.clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 18).allowsHitTesting(false)
            }
            .frame(width: width, height: contentHeight).clipped()
        }
        .background(
            ZStack(alignment: .bottomTrailing) {
                RoundedRectangle(cornerRadius: 3).fill(Color(red: 0.84, green: 0.82, blue: 0.78)).offset(x: 4, y: 4)
                RoundedRectangle(cornerRadius: 3).fill(Color(red: 0.90, green: 0.88, blue: 0.84)).offset(x: 2, y: 2)
            }
        )
        .shadow(color: .black.opacity(0.22), radius: 18, x: 0, y: 8)
    }
}

// MARK: - Splash View

struct SplashView: View {
    let flipAngle: Double; let coverImage: UIImage?
    private var side: CGFloat { min(UIScreen.main.bounds.width - 40, 340) }
    var body: some View {
        ZStack {
            Color(red: 0.96, green: 0.93, blue: 1.0)
            VStack(spacing: 0) {
                ZStack { bindingGrad; CoilView(count: 11, width: side) }.frame(width: side, height: 44)
                ZStack(alignment: .topLeading) {
                    ForEach([3, 2, 1], id: \.self) { i in
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color(red: 0.88+Double(i)*0.02, green: 0.85+Double(i)*0.02, blue: 0.80+Double(i)*0.02))
                            .frame(width: side, height: side).offset(x: CGFloat(i)*1.5, y: CGFloat(i)*1.5)
                    }
                    Group {
                        if let img = coverImage {
                            Image(uiImage: img).resizable().aspectRatio(contentMode: .fill)
                        } else {
                            ZStack {
                                LinearGradient(colors: [coverTopColor, coverBotColor], startPoint: .topLeading, endPoint: .bottomTrailing)
                                VStack(alignment: .leading) {
                                    Spacer()
                                    Text(CoverStore.journalName)
                                        .font(.system(size: 38, weight: .black, design: .rounded))
                                        .foregroundColor(.white).padding(.leading, 24).padding(.bottom, 24)
                                }
                            }
                        }
                    }
                    .frame(width: side, height: side).clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).fill(LinearGradient(colors: [.white.opacity(0.1), .clear], startPoint: .topLeading, endPoint: .center)))
                    .shadow(color: .black.opacity(0.28), radius: 20, x: -4, y: 10)
                }.frame(width: side, height: side)
            }
        }
        .rotation3DEffect(.degrees(flipAngle), axis: (x: 1, y: 0, z: 0), anchor: UnitPoint(x: 0.5, y: 0.04), perspective: 0.38)
        .opacity(flipAngle < -86 ? 0 : 1)
    }
}

// MARK: - Memories Row (year-over-year)

struct MemoriesRow: View {
    let today: Date
    @State private var memories: [(date: Date, thumb: UIImage?)] = []
    @State private var selectedMemory: Date? = nil

    var body: some View {
        Group {
            if !memories.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("on this day")
                        .font(.system(size: 10, weight: .semibold)).foregroundColor(.secondary)
                        .padding(.leading, 20)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(memories, id: \.date) { mem in
                                Button { selectedMemory = mem.date } label: {
                                    VStack(spacing: 4) {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 6).fill(paperColor)
                                            if let img = mem.thumb {
                                                Image(uiImage: img).resizable().aspectRatio(1, contentMode: .fill)
                                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                            } else {
                                                Image(systemName: "pencil").font(.system(size: 14))
                                                    .foregroundColor(accentPurple.opacity(0.5))
                                            }
                                        }
                                        .frame(width: 56, height: 56)
                                        .shadow(color: .black.opacity(0.1), radius: 4)
                                        Text(yearAgoLabel(mem.date))
                                            .font(.system(size: 9, weight: .medium)).foregroundColor(.secondary)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                }
                .padding(.top, 4)
            }
        }
        .onAppear { loadMemories() }
        .sheet(item: $selectedMemory) { date in DayDetailView(date: date) }
    }

    private func loadMemories() {
        let cal = Calendar.current
        var result: [(date: Date, thumb: UIImage?)] = []
        for yearsBack in 1...5 {
            var comps = cal.dateComponents([.month, .day], from: today)
            comps.year = cal.component(.year, from: today) - yearsBack
            guard let past = cal.date(from: comps), DoodleStore.hasDoodle(for: past) else { continue }
            result.append((date: past, thumb: DoodleStore.loadThumb(for: past)))
        }
        memories = result
    }

    private func yearAgoLabel(_ date: Date) -> String {
        let yrs = Calendar.current.component(.year, from: Date()) - Calendar.current.component(.year, from: date)
        return yrs == 1 ? "1 year ago" : "\(yrs) years ago"
    }
}

// MARK: - Main App View

struct MainAppView: View {
    @State private var showArchive = false
    @State private var showSettings = false
    @State private var streak = 0
    @State private var todayStrokes: [CodableStroke] = []
    private let side = UIScreen.main.bounds.width - 40

    var body: some View {
        NavigationStack {
            DrawingView(viewingDate: Date(), isEditable: true, onStrokesChange: { todayStrokes = $0 })
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            showArchive = true
                        } label: {
                            Image(systemName: "calendar")
                                .font(.system(size: 16, weight: .medium)).foregroundColor(accentPurple)
                        }
                    }
                    ToolbarItem(placement: .principal) {
                        VStack(spacing: 1) {
                            Text(todayLabel)
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundColor(Color(red: 0.22, green: 0.12, blue: 0.40))
                            if streak > 0 {
                                Text("\(streak) day\(streak == 1 ? "" : "s") straight")
                                    .font(.system(size: 10, weight: .medium)).foregroundColor(.secondary)
                            }
                        }
                    }
                    ToolbarItemGroup(placement: .navigationBarTrailing) {
                        Button {
                            let strokes = todayStrokes.isEmpty ? DoodleStore.load(for: Date()) : todayStrokes
                            Task { @MainActor in shareCanvas(strokes: strokes, size: side) }
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 16, weight: .medium)).foregroundColor(accentPurple)
                        }
                        Button { showSettings = true } label: {
                            Image(systemName: "gearshape.fill")
                                .font(.system(size: 16)).foregroundColor(Color(.systemGray3))
                        }
                    }
                }
                .navigationDestination(isPresented: $showArchive) { ArchiveView() }
                .sheet(isPresented: $showSettings, onDismiss: { streak = DoodleStore.streak() }) { SettingsView() }
        }
        .onAppear { streak = DoodleStore.streak() }
    }

    private var todayLabel: String {
        let f = DateFormatter(); f.dateFormat = "EEEE, MMM d"; return f.string(from: Date())
    }
}

// MARK: - Drawing View

struct DrawingView: View {
    @AppStorage("promptsEnabled") private var promptsEnabled = true
    let viewingDate: Date; let isEditable: Bool
    var onStrokesChange: (([CodableStroke]) -> Void)? = nil

    @State private var strokes: [CodableStroke] = []
    @State private var currentPoints: [CGPoint] = []
    @State private var selectedTool: DrawingTool = .pen
    @State private var selectedColor: Color = Color(red: 0.08, green: 0.08, blue: 0.12)
    @State private var sizeMultiplier: CGFloat = 1.0
    @State private var bloomPos: CGPoint? = nil
    @State private var bloomScale: CGFloat = 0.1
    @State private var bloomOpacity: Double = 0.0

    private var side: CGFloat { UIScreen.main.bounds.width - 40 }
    private var currentWidth: CGFloat { selectedTool.lineWidth * sizeMultiplier }

    var body: some View {
        VStack(spacing: 0) {
            // Year-over-year memories
            if isEditable { MemoriesRow(today: viewingDate) }

            if promptsEnabled, let p = DailyPrompts.prompt(for: viewingDate) {
                PromptBanner(prompt: p, date: viewingDate, isToday: isEditable)
                    .padding(.top, 8).padding(.horizontal, 20)
            }
            Spacer(minLength: 12)

            NotebookFrame(width: side, contentHeight: side, coilCount: 13) {
                // Completed strokes — composited for performance
                Canvas { ctx, _ in
                    for s in strokes { drawPath(s.cgPoints, color: s.drawColor, tool: s.drawingTool, ctx: &ctx, lineWidth: s.effectiveWidth) }
                }
                .drawingGroup()
                // Live stroke — direct render for responsiveness
                Canvas { ctx, _ in
                    if !currentPoints.isEmpty {
                        drawPath(currentPoints, color: selectedTool == .eraser ? paperColor : selectedColor,
                                 tool: selectedTool, ctx: &ctx, lineWidth: currentWidth)
                    }
                }
                if !isEditable { Color.black.opacity(0.04).allowsHitTesting(false) }
                if let pos = bloomPos {
                    Circle().fill(accentPurple.opacity(0.22)).frame(width: 60, height: 60)
                        .scaleEffect(bloomScale).opacity(bloomOpacity).position(pos).allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .gesture(isEditable ? drawGesture : nil)
            .padding(.horizontal, 20)

            if !isEditable {
                Text("past doodle · read only").font(.system(size: 11)).foregroundColor(.secondary).padding(.top, 8)
            }
            Spacer(minLength: 12)

            if isEditable {
                // Undo pill — only shown when there's something to undo
                if !strokes.isEmpty {
                    Button {
                        strokes.removeLast()
                        DoodleStore.save(strokes, for: viewingDate)
                        onStrokesChange?(strokes)
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.uturn.backward")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Undo")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .foregroundColor(accentPurple)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            Capsule()
                                .fill(.white)
                                .shadow(color: .black.opacity(0.1), radius: 8, y: 2)
                        )
                    }
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
                    .padding(.bottom, 8)
                }

                DrawingToolbar(
                    selectedTool: $selectedTool,
                    selectedColor: $selectedColor,
                    sizeMultiplier: $sizeMultiplier,
                    onSelectTool: { t in UIImpactFeedbackGenerator(style: .light).impactOccurred(); selectedTool = t },
                    onUndo: {
                        if !strokes.isEmpty {
                            strokes.removeLast()
                            DoodleStore.save(strokes, for: viewingDate)
                            onStrokesChange?(strokes)
                        }
                    }
                )
                .padding(.horizontal, 16).padding(.bottom, 36)
            }
        }
        .background(Color(red: 0.96, green: 0.93, blue: 1.0))
        .onAppear { strokes = DoodleStore.load(for: viewingDate) }
        .onChange(of: viewingDate) { _, d in strokes = DoodleStore.load(for: d) }
    }

    private var drawGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { v in
                if currentPoints.isEmpty && strokes.isEmpty {
                    bloomPos = v.location; bloomScale = 0.1; bloomOpacity = 0.4
                    withAnimation(.easeOut(duration: 0.55)) { bloomScale = 2.8; bloomOpacity = 0 }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { bloomPos = nil; bloomScale = 0.1 }
                }
                currentPoints.append(v.location)
            }
            .onEnded { _ in
                guard !currentPoints.isEmpty else { return }
                let c = selectedTool == .eraser ? paperColor : selectedColor
                withAnimation(.spring(response: 0.3)) {
                    strokes.append(CodableStroke(points: currentPoints, color: c, tool: selectedTool, widthOverride: currentWidth))
                }
                currentPoints = []
                DoodleStore.save(strokes, for: viewingDate)
                onStrokesChange?(strokes)
                let snap = strokes; let sz = side
                Task { @MainActor in
                    if let img = renderThumbnail(strokes: snap, size: sz),
                       let data = img.jpegData(compressionQuality: 0.75) {
                        DoodleStore.saveThumb(data, for: viewingDate)
                    }
                }
            }
    }
}

// MARK: - Archive View

struct ArchiveView: View {
    @State private var displayMonth: Date = {
        Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: Date()))!
    }()
    @State private var selectedDay: Date? = nil
    private let cal = Calendar.current
    private var nbWidth: CGFloat { UIScreen.main.bounds.width - 40 }
    private var cellSize: CGFloat { (nbWidth - 48) / 7 }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                if DoodleStore.firstDoodleDate() == nil {
                    // Empty state — shown inside the notebook frame
                    NotebookFrame(width: nbWidth, contentHeight: 320, coilCount: 13) {
                        VStack(spacing: 16) {
                            Spacer()
                            Image(systemName: "pencil").font(.system(size: 44, weight: .light)).foregroundColor(accentPurple.opacity(0.6))
                            Text("Your first doodle\ngoes here")
                                .font(.system(size: 20, weight: .bold, design: .rounded))
                                .multilineTextAlignment(.center)
                                .foregroundColor(Color(red: 0.3, green: 0.18, blue: 0.52))
                            Text("Head back and draw something today!")
                                .font(.system(size: 14)).foregroundColor(.secondary).multilineTextAlignment(.center)
                                .padding(.horizontal, 32)
                            Spacer()
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, 20)
                } else {
                    NotebookFrame(width: nbWidth, contentHeight: calendarHeight, coilCount: 13) {
                        VStack(spacing: 0) {
                            HStack {
                                Button { changeMonth(-1) } label: {
                                    Image(systemName: "chevron.left").font(.system(size: 15, weight: .semibold))
                                        .foregroundColor(accentPurple).frame(width: 36, height: 36)
                                }
                                Spacer()
                                Text(monthYearLabel)
                                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                                    .foregroundColor(Color(red: 0.22, green: 0.12, blue: 0.40))
                                Spacer()
                                Button { changeMonth(1) } label: {
                                    Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold))
                                        .foregroundColor(isFutureMonth ? Color(.systemGray3) : accentPurple)
                                        .frame(width: 36, height: 36)
                                }.disabled(isFutureMonth)
                            }
                            .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 6)

                            HStack(spacing: 0) {
                                ForEach(["S","M","T","W","T","F","S"], id: \.self) { d in
                                    Text(d).font(.system(size: 11, weight: .medium)).foregroundColor(.secondary)
                                        .frame(width: cellSize)
                                }
                            }.padding(.bottom, 6)

                            LazyVGrid(columns: Array(repeating: GridItem(.fixed(cellSize), spacing: 0), count: 7), spacing: 4) {
                                ForEach(Array(gridDays.enumerated()), id: \.offset) { _, date in
                                    if let date {
                                        DayCell(date: date, size: cellSize - 4)
                                            .onTapGesture {
                                                guard DoodleStore.hasDoodle(for: date) || cal.isDateInToday(date) else { return }
                                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                                selectedDay = date
                                            }
                                    } else {
                                        Color.clear.frame(width: cellSize - 4, height: cellSize - 4)
                                    }
                                }
                            }
                            .padding(.horizontal, 6).padding(.bottom, 12)
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
            .padding(.top, 16).padding(.bottom, 32)
        }
        .background(Color(red: 0.96, green: 0.93, blue: 1.0))
        .navigationTitle("Your Sketches")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selectedDay) { DayDetailView(date: $0) }
    }

    private func changeMonth(_ d: Int) {
        UISelectionFeedbackGenerator().selectionChanged()
        if let next = cal.date(byAdding: .month, value: d, to: displayMonth) { displayMonth = next }
    }
    private var isFutureMonth: Bool {
        let now = cal.date(from: cal.dateComponents([.year, .month], from: Date()))!
        return displayMonth >= now
    }
    private var monthYearLabel: String {
        let f = DateFormatter(); f.dateFormat = "MMMM yyyy"; return f.string(from: displayMonth)
    }
    private var gridDays: [Date?] {
        let start = cal.date(from: cal.dateComponents([.year, .month], from: displayMonth))!
        let range = cal.range(of: .day, in: .month, for: displayMonth)!
        let weekday = cal.component(.weekday, from: start) - 1
        var days: [Date?] = Array(repeating: nil, count: weekday)
        for d in range { if let date = cal.date(byAdding: .day, value: d-1, to: start) { days.append(date) } }
        while days.count % 7 != 0 { days.append(nil) }
        return days
    }
    private var calendarHeight: CGFloat {
        44 + 24 + CGFloat(gridDays.count / 7) * (cellSize + 4) + 28
    }
}

// MARK: - Day Cell

struct DayCell: View {
    let date: Date; let size: CGFloat
    @State private var thumb: UIImage? = nil
    private let cal = Calendar.current
    var isToday: Bool  { cal.isDateInToday(date) }
    var isFuture: Bool { date > Date() }
    var hasDoodle: Bool { DoodleStore.hasDoodle(for: date) }
    var dayNum: Int { cal.component(.day, from: date) }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4)
                .fill(isToday ? accentPurple.opacity(0.07) : Color.clear)
                .frame(width: size, height: size)
            if let img = thumb {
                Image(uiImage: img).resizable().aspectRatio(1, contentMode: .fill)
                    .frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: 4))
            } else if hasDoodle {
                Image(systemName: "pencil").font(.system(size: 10)).foregroundColor(accentPurple.opacity(0.45))
            } else if !isFuture {
                Circle().fill(Color(.systemGray4).opacity(0.5)).frame(width: 4, height: 4)
            }
            // Day number
            VStack { HStack { Spacer()
                Text("\(dayNum)").font(.system(size: 8, weight: .medium))
                    .foregroundColor(isToday ? accentPurple : .secondary).padding(2)
            }; Spacer() }
            if isToday {
                RoundedRectangle(cornerRadius: 4).strokeBorder(accentPurple, lineWidth: 1.5).frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
        .onAppear { thumb = DoodleStore.loadThumb(for: date) }
    }
}

// MARK: - Day Detail View

struct DayDetailView: View {
    let date: Date
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                Spacer(minLength: 12)
                DrawingView(viewingDate: date, isEditable: false)
                Spacer(minLength: 12)
            }
            .background(Color(red: 0.96, green: 0.93, blue: 1.0))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(dateLabel).font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundColor(Color(red: 0.22, green: 0.12, blue: 0.40))
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(.system(size: 16, weight: .semibold)).foregroundColor(accentPurple)
                }
            }
        }
    }
    private var dateLabel: String {
        let f = DateFormatter(); f.dateFormat = "EEEE, MMM d, yyyy"; return f.string(from: date)
    }
}

extension Date: @retroactive Identifiable {
    public var id: TimeInterval { timeIntervalSinceReferenceDate }
}

// MARK: - Paper Grain

struct PaperGrain: View {
    var body: some View {
        Canvas { ctx, size in
            var rng: UInt64 = 9876543210
            func rand() -> Double {
                rng = rng &* 6364136223846793005 &+ 1442695040888963407
                return Double(rng >> 33) / Double(UInt32.max)
            }
            var x: CGFloat = 0
            while x < size.width {
                var y: CGFloat = 0
                while y < size.height {
                    let v = rand()
                    if v < 0.20 { ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.4, height: 1.4)),
                                           with: .color(Color(red: 0.55, green: 0.40, blue: 0.25).opacity(v * 0.22))) }
                    y += 2.4
                }
                x += 2.4
            }
        }
        .blendMode(.multiply).opacity(0.55)
    }
}

// MARK: - Prompt Banner

struct PromptBanner: View {
    let prompt: String; let date: Date; let isToday: Bool
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "pencil").font(.system(size: 13)).foregroundColor(accentPurple.opacity(0.7))
            VStack(alignment: .leading, spacing: 2) {
                Text(isToday ? "today's prompt" : "prompt for this day")
                    .font(.system(size: 10, weight: .medium)).foregroundColor(.secondary)
                Text(prompt).font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundColor(Color(red: 0.30, green: 0.16, blue: 0.52))
            }
            Spacer()
            Text(dayLabel).font(.system(size: 11, design: .monospaced)).foregroundColor(.secondary)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 12).fill(paperColor).shadow(color: .black.opacity(0.07), radius: 6, y: 2))
    }
    private var dayLabel: String { let f = DateFormatter(); f.dateFormat = "MMM d"; return f.string(from: date) }
}

// MARK: - Drawing Toolbar

struct DrawingToolbar: View {
    @Binding var selectedTool: DrawingTool
    @Binding var selectedColor: Color
    @Binding var sizeMultiplier: CGFloat
    let onSelectTool: (DrawingTool) -> Void
    let onUndo: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            // Tools row
            HStack(spacing: 0) {
                Button(action: onUndo) {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(Color(.systemGray2))
                        .frame(width: 42, height: 42)
                }
                Color.gray.opacity(0.2).frame(width: 1, height: 26).padding(.horizontal, 8)
                ForEach([DrawingTool.pen, .pencil, .crayon, .eraser], id: \.self) { t in
                    toolBtn(t)
                }
                Spacer()
                ColorPickerCircle(selectedColor: $selectedColor, selectedTool: $selectedTool)
            }

            // Size slider
            HStack(spacing: 8) {
                Image(systemName: "circle.fill")
                    .font(.system(size: 5))
                    .foregroundColor(Color(.systemGray3))
                Slider(value: $sizeMultiplier, in: 0.3...3.0)
                    .tint(accentPurple)
                Image(systemName: "circle.fill")
                    .font(.system(size: 13))
                    .foregroundColor(Color(.systemGray3))
            }
            .padding(.horizontal, 4)
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 28).fill(.white).shadow(color: .black.opacity(0.08), radius: 22, y: -3))
    }

    @ViewBuilder
    private func toolBtn(_ t: DrawingTool) -> some View {
        let on = selectedTool == t
        Button { onSelectTool(t) } label: {
            VStack(spacing: 3) {
                Image(systemName: t.icon)
                    .font(.system(size: 19, weight: on ? .semibold : .regular))
                    .foregroundColor(on ? accentPurple : Color(.systemGray2))
                    .frame(width: 44, height: 34)
                    .background(RoundedRectangle(cornerRadius: 9).fill(on ? accentPurple.opacity(0.1) : .clear))
                Text(t.label)
                    .font(.system(size: 9, weight: on ? .medium : .regular))
                    .foregroundColor(on ? accentPurple : Color(.systemGray3))
            }
            .animation(.spring(response: 0.2), value: on)
        }
    }
}

// MARK: - Color Picker Circle

struct ColorPickerCircle: View {
    @Binding var selectedColor: Color
    @Binding var selectedTool: DrawingTool

    var body: some View {
        ZStack {
            // Rainbow ring
            Circle()
                .stroke(
                    AngularGradient(
                        colors: [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .red],
                        center: .center
                    ),
                    lineWidth: 2.5
                )
                .frame(width: 40, height: 40)

            // Current color fill
            Circle()
                .fill(selectedTool == .eraser ? Color(.systemGray5) : selectedColor)
                .frame(width: 30, height: 30)

            // Native picker layered on top — handles tap, opens system color wheel
            ColorPicker("", selection: $selectedColor, supportsOpacity: false)
                .labelsHidden()
                .opacity(0.012) // invisible but fully interactive
                .scaleEffect(2.2) // expands tap target to cover the whole circle
                .onChange(of: selectedColor) { _, _ in
                    if selectedTool == .eraser { selectedTool = .pen }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
        }
        .frame(width: 48, height: 48)
    }
}

// MARK: - Settings View

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("promptsEnabled") private var promptsEnabled = true
    @AppStorage("notifEnabled") private var notifEnabled = false
    @AppStorage("notifHour") private var notifHour = 9
    @AppStorage("notifMinute") private var notifMinute = 0
    @State private var journalName = CoverStore.journalName
    @State private var showCoverDraw = false
    @State private var showClearConfirm = false
    @State private var coverPreview: UIImage? = CoverStore.load()
    private let side = UIScreen.main.bounds.width - 40

    var body: some View {
        NavigationView {
            List {
                Section("Journal") {
                    HStack {
                        Text("Name"); Spacer()
                        TextField("Doodle A Day", text: $journalName).multilineTextAlignment(.trailing)
                            .foregroundColor(.secondary)
                            .onChange(of: journalName) { _, v in CoverStore.journalName = v }
                    }
                    Button { showCoverDraw = true } label: {
                        HStack {
                            Text("Redesign Cover").foregroundColor(.primary); Spacer()
                            if let img = coverPreview {
                                Image(uiImage: img).resizable().aspectRatio(1, contentMode: .fill)
                                    .frame(width: 36, height: 36).clipShape(RoundedRectangle(cornerRadius: 4))
                            }
                            Image(systemName: "chevron.right").font(.system(size: 12)).foregroundColor(.secondary)
                        }
                    }
                }
                Section("Prompts") {
                    Toggle("Daily Prompts", isOn: $promptsEnabled)
                    if promptsEnabled, let p = DailyPrompts.prompt() {
                        HStack { Text("Today"); Spacer(); Text(p).foregroundColor(.secondary) }
                    }
                }
                Section("Reminders") {
                    Toggle("Daily Reminder", isOn: $notifEnabled)
                        .onChange(of: notifEnabled) { _, on in
                            if on {
                                UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { ok, _ in
                                    DispatchQueue.main.async {
                                        notifEnabled = ok
                                        if ok { scheduleNotification(hour: notifHour, minute: notifMinute) }
                                    }
                                }
                            } else {
                                UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
                            }
                        }
                    if notifEnabled {
                        DatePicker("Remind me at", selection: Binding(
                            get: { Calendar.current.date(from: DateComponents(hour: notifHour, minute: notifMinute)) ?? Date() },
                            set: { d in
                                notifHour = Calendar.current.component(.hour, from: d)
                                notifMinute = Calendar.current.component(.minute, from: d)
                                scheduleNotification(hour: notifHour, minute: notifMinute)
                            }), displayedComponents: .hourAndMinute)
                    }
                }
                Section("Today's Canvas") {
                    Button("Clear Today's Drawing", role: .destructive) { showClearConfirm = true }
                    Button("Export as Image") {
                        let strokes = DoodleStore.load(for: Date())
                        Task { @MainActor in shareCanvas(strokes: strokes, size: side) }
                    }
                }
                Section("Stats") {
                    HStack { Text("Streak"); Spacer(); Text("\(DoodleStore.streak()) days").foregroundColor(.secondary) }
                    if let first = DoodleStore.firstDoodleDate() {
                        HStack { Text("Drawing since"); Spacer()
                            Text({ let f = DateFormatter(); f.dateFormat = "MMM d, yyyy"; return f.string(from: first) }())
                                .foregroundColor(.secondary) }
                    }
                }
            }
            .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }.font(.system(size: 16, weight: .semibold)).foregroundColor(accentPurple)
                }
            }
            .confirmationDialog("Clear today's drawing?", isPresented: $showClearConfirm, titleVisibility: .visible) {
                Button("Clear", role: .destructive) { DoodleStore.save([], for: Date()) }
            }
            .fullScreenCover(isPresented: $showCoverDraw, onDismiss: { coverPreview = CoverStore.load() }) {
                CoverDrawView(journalName: journalName) {}
            }
        }
    }
}

#Preview { ContentView() }
