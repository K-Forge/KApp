import SwiftUI

/// The university's notices, under the day. Nothing reads them yet, and it says so instead of drawing examples.
struct UniversityNotices: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Avisos de la universidad").font(KFont.text(.title3, weight: .semibold)).foregroundStyle(KColor.text)
                .accessibilityAddTraits(.isHeader)
                .clearsInicioBar()
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "megaphone")
                    .font(.system(.title3)).foregroundStyle(KColor.brandText)
                    .accessibilityHidden(true)
                Text(AlertsSheet.message).font(KType.body).foregroundStyle(KColor.textSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .kCard(elevated: true)
            .clearsInicioBar()
        }
        .padding(.top, 28)
    }
}

/// One tile of the services' grid.
struct InicioService: Identifiable {
    /// An SF Symbol.
    let icon: String
    let title: String
    let color: Color
    let action: () -> Void
    var id: String { title }
}

/// Everything that can be done from Inicio, at the end of the page: two tiles a row, one with very large text.
struct ServiceGrid: View {
    let services: [InicioService]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Servicios").font(KFont.text(.title3, weight: .semibold)).foregroundStyle(KColor.text)
                .accessibilityAddTraits(.isHeader)
                .clearsInicioBar()
            // Not lazy: a lazy grid leaves the tiles below the screen out of the page, unknown to VoiceOver and to the
            // page's own measure of itself.
            let columns = typeSize.isAccessibilitySize ? 1 : 2
            Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                ForEach(Array(stride(from: 0, to: services.count, by: columns)), id: \.self) { start in
                    GridRow {
                        ForEach(services[start..<min(start + columns, services.count)], content: tile)
                    }
                }
            }
        }
        .padding(.top, 28)
    }

    private func tile(_ service: InicioService) -> some View {
        Button(action: service.action) {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: service.icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(service.color)
                    .frame(width: 44, height: 44)
                    .background(service.color.opacity(0.15), in: Circle())
                    .accessibilityHidden(true)
                Text(service.title).font(KFont.text(.callout, weight: .bold)).foregroundStyle(KColor.text)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .kCard(elevated: true)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .clearsInicioBar()
    }
}
