import SwiftUI

struct SetupView: View {
    @State private var adding = false

    var body: some View {
        List { TargetsSections(adding: $adding) }
            .listSectionSpacing(.compact)
            .navigationTitle(String(localized: "단축어 추가"))
            .navigationBarTitleDisplayMode(.inline)
            .targetPicker(isPresented: $adding)
    }
}
