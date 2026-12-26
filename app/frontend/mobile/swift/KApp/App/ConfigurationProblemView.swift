import SwiftUI

/// What the app shows instead of starting when the build's server configuration is half there or malformed.
/// Going on against the mocks would look like a working app that never reaches the server.
struct ConfigurationProblemView: View {
    let message: String

    var body: some View {
        ScrollView {
            content
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.largeTitle)
                .foregroundStyle(KColor.error)
                .accessibilityHidden(true)
            Text("Esta compilación no está bien configurada")
                .font(KType.section)
            Text(message)
                .font(KType.body)
            Text("Corrige Config/Server.local.xcconfig y vuelve a compilar.")
                .font(KType.meta)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
