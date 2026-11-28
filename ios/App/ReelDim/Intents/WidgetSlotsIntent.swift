import AppIntents
import ReelDimCore
import ReelDimEngine
import WidgetKit

/// One thing a widget tile can show, as offered in "Edit Widget". `id` is a `WidgetSlot` code, or "follow" for
/// "use what the app's own widget screen says".
struct WidgetSlotChoice: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "위젯 꾸미기"
    static let defaultQuery = WidgetSlotQuery()
    static let followId = "follow"

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    /// nil = follow the app's layout.
    var slot: WidgetSlot? { WidgetSlot(code: id) }

    static var follow: WidgetSlotChoice { WidgetSlotChoice(id: followId, name: String(localized: "앱에서 꾸민 대로")) }

    static func name(of slot: WidgetSlot) -> String {
        switch slot {
        case .auto: String(localized: "알아서 채우기")
        case .all: String(localized: "전체 켜고 끄기")
        case .quiet: String(localized: "외출 모드")
        case .add: String(localized: "앱 추가")
        case .empty: String(localized: "비워 두기")
        case .app(let id): id
        }
    }

    /// Everything on offer: the fixed choices, then the user's apps in list order.
    static func choices() -> [WidgetSlotChoice] {
        var result = [follow] + [WidgetSlot.auto, .all, .quiet, .add, .empty].map { WidgetSlotChoice(id: $0.code, name: name(of: $0)) }
        if let engine = try? Engine.requireShared(), let state = (try? engine.store.loadState()) ?? nil {
            result += state.settings.targets.map {
                // The home screen icon's name carries a " 🌙" marker; it means nothing in this list.
                WidgetSlotChoice(id: WidgetSlot.app($0.id).code, name: $0.label.replacingOccurrences(of: " 🌙", with: ""))
            }
        }
        return result
    }
}

struct WidgetSlotQuery: EntityQuery {
    /// An app that is no longer in the list resolves to nothing, which means "follow the app".
    func entities(for identifiers: [String]) async throws -> [WidgetSlotChoice] {
        let choices = WidgetSlotChoice.choices()
        return identifiers.compactMap { id in choices.first { $0.id == id } }
    }

    func suggestedEntities() async throws -> [WidgetSlotChoice] { WidgetSlotChoice.choices() }

    func defaultResult() async -> WidgetSlotChoice? { .follow }
}

/// "Edit Widget": this one widget's own tiles. Every tile starts as "same as in the app", so a widget nobody
/// edited looks exactly like the app's layout.
struct WidgetSlotsIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "위젯 꾸미기"
    static let description = IntentDescription("칸마다 넣을 것을 고를 수 있어요.")

    @Parameter(title: "칸 \(1)") var slot1: WidgetSlotChoice?
    @Parameter(title: "칸 \(2)") var slot2: WidgetSlotChoice?
    @Parameter(title: "칸 \(3)") var slot3: WidgetSlotChoice?
    @Parameter(title: "칸 \(4)") var slot4: WidgetSlotChoice?
    @Parameter(title: "칸 \(5)") var slot5: WidgetSlotChoice?
    @Parameter(title: "칸 \(6)") var slot6: WidgetSlotChoice?
    @Parameter(title: "칸 \(7)") var slot7: WidgetSlotChoice?
    @Parameter(title: "칸 \(8)") var slot8: WidgetSlotChoice?

    /// The small widget has four tiles, so it offers four.
    static var parameterSummary: some ParameterSummary {
        When(widgetFamily: .equalTo, .systemSmall) {
            Summary {
                \.$slot1
                \.$slot2
                \.$slot3
                \.$slot4
            }
        } otherwise: {
            Summary {
                \.$slot1
                \.$slot2
                \.$slot3
                \.$slot4
                \.$slot5
                \.$slot6
                \.$slot7
                \.$slot8
            }
        }
    }

    var overrides: [WidgetSlot?] {
        [slot1, slot2, slot3, slot4, slot5, slot6, slot7, slot8].map { $0?.slot }
    }
}
