import AppIntents
import SwiftUI
import WidgetKit

/// The four controls NestZone offers for Control Center, the Lock Screen and
/// the Action button. All free, none reads anything: each opens the app on a
/// `ControlLink` and the app does the rest (`OpenURLIntent` is a control action itself, so
/// there is no intent of ours in between).
@MainActor private func control(
    _ kind: String,
    _ link: ControlLink.Kind,
    _ name: LocalizedStringResource,
    _ detail: LocalizedStringResource,
    symbol: String
) -> some ControlWidgetConfiguration {
    StaticControlConfiguration(kind: kind) {
        ControlWidgetButton(action: OpenURLIntent(ControlLink.url(link) ?? URL(string: "nestzone://control/add")!)) {
            Label(name, systemImage: symbol)
        }
    }
    .displayName(name)
    .description(detail)
}

private func text(_ key: StaticString, _ value: String.LocalizationValue) -> LocalizedStringResource {
    LocalizedStringResource(key, defaultValue: value, table: "Controls", bundle: .main)
}

struct AddAnythingControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        control(
            "com.walhallaa.NestZone.control.add", .add,
            text("control_add_name", "Add anything"),
            text("control_add_desc", "Jot down a task, a shopping item or a note in one go."),
            symbol: "plus.circle.fill"
        )
    }
}

struct AddToShoppingControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        control(
            "com.walhallaa.NestZone.control.shoppingAdd", .shoppingAdd,
            text("control_shop_add_name", "Add to shopping"),
            text("control_shop_add_desc", "Put something on the shopping list."),
            symbol: "cart.badge.plus"
        )
    }
}

struct GoingShoppingControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        control(
            "com.walhallaa.NestZone.control.shoppingTrip", .shoppingTrip,
            text("control_trip_name", "Going shopping"),
            text("control_trip_desc", "Let the house know you're at the shops and keep the list in front of you."),
            symbol: "cart.fill"
        )
    }
}

struct TonightsDinnerControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        control(
            "com.walhallaa.NestZone.control.dinner", .dinner,
            text("control_dinner_name", "What's for dinner?"),
            text("control_dinner_desc", "Open tonight's dinner."),
            symbol: "fork.knife"
        )
    }
}
