import SwiftUI

/// What Inicio's top opens (#496): the K and the bell.
enum TopSheet: String, Identifiable {
    case now, alerts
    var id: String { rawValue }
}

/// The K's sheet: what is happening now, said in full, and the way to the class when there is one.
struct NowSheet: View {
    let text: NowText
    var hasRoute = false
    /// Nil for a role with no map.
    var onDirections: ((ClassOccurrence) -> Void)?
    /// This build has somewhere to read events from.
    var readsEvents = false

    static let noEventsSource = "Todavía no leemos los eventos de la universidad en esta app."
    static let noEventNow = "No hay eventos en este momento."

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(text.headline)
                    .font(KFont.text(.title, weight: .bold))
                    .foregroundStyle(KColor.text)
                    .accessibilityAddTraits(.isHeader)
                if let subject = text.subject {
                    Text(subject).font(KType.subject).foregroundStyle(KColor.text)
                }
                if !text.facts.isEmpty { NowFacts(facts: text.facts) }
                if text.time == nil, let place = text.place {
                    Text(place).font(KType.body).foregroundStyle(KColor.textSoft)
                }
                if let after = text.after {
                    Text(after).font(KType.body).foregroundStyle(KColor.textSoft)
                }
                if text.goes, let target = text.target, let onDirections {
                    PrimaryButton(title: NowBlock.directionsTitle(hasRoute: hasRoute), systemImage: "location.fill", height: 54, radius: 27) { onDirections(target) }
                        .padding(.top, 8)
                }
                // With an event already said above, this section would contradict it.
                if !text.hasEvent {
                    Text("Ahora en la universidad")
                        .font(KType.section).foregroundStyle(KColor.text)
                        .padding(.top, 14)
                    // Without a source the sheet does not pretend there is one.
                    Text(readsEvents ? Self.noEventNow : Self.noEventsSource)
                        .font(KType.body).foregroundStyle(KColor.textSoft)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
    }
}

/// The bell's sheet. There are no notices on this phone yet, and it says so instead of drawing examples.
struct AlertsSheet: View {
    static let message = "Todavía no recibes notificaciones en esta app. Cuando las haya, las verás aquí."

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Notificaciones").font(KFont.text(.title, weight: .bold)).foregroundStyle(KColor.text).accessibilityAddTraits(.isHeader)
                Text(Self.message).font(KType.body).foregroundStyle(KColor.textSoft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
    }
}

/// The bell of Inicio's top, for notifications: no badge, because nothing counts them yet.
struct BellButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "bell")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(KColor.text)
                .frame(width: 48, height: 48)
                .background(KColor.surface, in: Circle())
                .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Notificaciones")
    }
}
