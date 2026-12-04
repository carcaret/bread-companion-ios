import Presentation
import SwiftUI
import ViewModels

/// Una horneada pasada: cuándo y cuánto, la nota y, por cada control, lo previsto frente a lo real.
struct BakeDetail: View {
    let detail: HistoryModel.Detail

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(detail.title).font(.title3.weight(.semibold))
                    Text(detail.subtitle).font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
            Section(HistoryText.noteSection) {
                Text(detail.note ?? HistoryText.noNote)
                    .foregroundStyle(detail.note == nil ? .secondary : .primary)
            }
            Section(HistoryText.controlsSection) {
                if detail.controls.isEmpty {
                    Text(HistoryText.noControls).foregroundStyle(.secondary)
                }
                ForEach(Array(detail.controls.enumerated()), id: \.offset) { _, control in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(control.step)
                            Text(control.times).font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Text(control.answer)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.control)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .navigationTitle(detail.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
