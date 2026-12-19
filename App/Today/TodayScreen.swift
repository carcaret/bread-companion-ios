import Domain
import Presentation
import SwiftUI
import ViewModels

/// La pestaña «Hoy»: la horneada en curso con sus pasos. Solo pinta `TodayModel`; sin horneada,
/// ofrece empezar un pan.
struct TodayScreen: View {
    let model: TodayModel
    /// Para el aviso de guardado dentro de las hojas.
    let app: AppModel
    let guide: GuideModel
    /// Un «Nuevo plan» nuevo cada vez que se abre (`CompositionRoot.newPlan`).
    let newPlan: @MainActor () -> NewPlanModel
    /// Si hay una hoja abierta, para que la raíz no enseñe a la vez el aviso de guardado.
    @Binding var isPresenting: Bool
    @State private var expanded: Set<StepID> = []
    @State private var sheet: TodaySheet?
    /// La entrada de la guía abierta desde un paso («Ver en la guía»).
    @State private var guideEntryID: String?
    /// El de la hoja de «Nuevo plan» abierta.
    @State private var newPlanModel: NewPlanModel?
    /// Cada «Copiar» cuenta: el aviso «Copiado» dura 2 s desde el último.
    @State private var copies = 0
    @State private var showsCopied = false
    /// La hoja abierta espera a que se cierre el aviso de que no se pudo guardar, que sale encima de
    /// ella: cerrarla a la vez lo dejaría sin sitio donde salir.
    @State private var closesAfterSaveError = false
    /// La confirmación de «Cancelar este pan».
    @State private var isConfirmingCancel = false
    /// La espera en la que se ha tocado «Sin horno», mientras se pregunta si solo ella o todo el pan.
    @State private var withoutOvenLightStep: StepID?

    var body: some View {
        // Las filas, la cabecera y «Terminar» dependen de la hora, que no avisa al cambiar: se
        // vuelven a pintar cada minuto.
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            if model.bake != nil {
                content
            } else {
                EmptyToday {
                    newPlanModel = newPlan()
                    sheet = .newPlan
                }
            }
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .sheet(item: sheetBinding) { sheet in
            sheetContent(sheet).saveErrorAlert(app)
        }
        .navigationDestination(item: $guideEntryID) { id in
            if let entry = guide.entry(id: id) {
                GuideEntryView(entry: entry)
            }
        }
        .overlay(alignment: .bottom) {
            if showsCopied { copiedNotice }
        }
        // Una sola pregunta para toda la pantalla: la de la espera en que se tocó «Sin horno».
        .confirmationDialog(TodayText.withoutOvenLightTitle,
                            isPresented: Binding(presentedWhile: { withoutOvenLightStep != nil },
                                                 onDismiss: { withoutOvenLightStep = nil }),
                            titleVisibility: .visible, presenting: withoutOvenLightStep) { id in
            Button(TodayText.withoutOvenLightThisStep) { Task { await model.withoutOvenLight(id, wholeBake: false) } }
                .accessibilityIdentifier(AccessibilityID.withoutOvenLightThisStep)
            Button(TodayText.withoutOvenLightWholeBake) { Task { await model.withoutOvenLight(id, wholeBake: true) } }
                .accessibilityIdentifier(AccessibilityID.withoutOvenLightWholeBake)
            Button(TodayText.cancel, role: .cancel) {}
        }
        .onChange(of: currentSheet != nil, initial: true) { _, isOpen in
            isPresenting = isOpen
        }
        .onChange(of: app.saveError == nil) { _, isClear in
            if isClear, closesAfterSaveError {
                closesAfterSaveError = false
                sheet = nil
            }
        }
        // Con algo en el horno con la luz, lo que marca el termómetro, cada minuto mientras se ve la
        // pantalla; al cambiar la horneada (un paso marcado), en el momento.
        .task(id: model.bake) {
            while !Task.isCancelled {
                await model.refreshOven()
                try? await Task.sleep(for: .seconds(60))
            }
        }
        .task(id: copies) {
            guard copies > 0 else { return }
            // Otro «Copiar» cancela esta espera: el aviso sigue hasta 2 s después del último.
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            withAnimation { showsCopied = false }
        }
    }

    // MARK: - La horneada

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let header = model.header {
                    HeaderCard(header: header)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                }
                Text(TodayText.planSection)
                    .font(.footnote)
                    .textCase(.uppercase)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 32)
                    .padding(.top, 20)
                    .padding(.bottom, 6)
                steps
                    .padding(.horizontal, 16)
                buttons
                    .padding(16)
            }
        }
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(identified(model.rows).enumerated()), id: \.element.id) { index, item in
                if index > 0 { Divider() }
                switch item.row {
                case .day(let text):
                    Text(text)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                        .padding(.bottom, 4)
                        .accessibilityAddTraits(.isHeader)
                case .gap(let text):
                    GapRowView(text: text)
                case .step(let step):
                    stepRow(step)
                }
            }
        }
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 12))
        .clipShape(.rect(cornerRadius: 12))
    }

    /// Cada fila con un id estable: el del paso (así lo desplegado sigue a su paso si el plan
    /// cambia), el texto del día o la posición de un hueco.
    private func identified(_ rows: [TodayModel.Row]) -> [(id: String, row: TodayModel.Row)] {
        rows.enumerated().map { index, row in
            switch row {
            case .day(let text): ("day-\(text)", row)
            case .gap: ("gap-\(index)", row)
            case .step(let step): ("step-\(step.id)", row)
            }
        }
    }

    private func stepRow(_ step: TodayModel.StepRow) -> some View {
        let entry = step.guideEntry.flatMap { guide.entry(id: $0) }
        let openGuide: (() -> Void)? = entry.map { entry in { guideEntryID = entry.id } }
        return StepRowView(
            row: step,
            isExpanded: expanded.contains(step.id),
            toggle: {
                if expanded.contains(step.id) { expanded.remove(step.id) } else { expanded.insert(step.id) }
            },
            markDone: { Task { await model.markDone(step.id) } },
            look: { sheet = .control(step) },
            withoutOvenLight: { withoutOvenLightStep = step.id },
            toOvenLight: { Task { await model.toOvenLight(step.id) } },
            toFridge: { Task { await model.toFridge(step.id) } },
            openGuide: openGuide
        )
    }

    private var buttons: some View {
        VStack(spacing: 12) {
            Button {
                model.copyForClaude()
                copies += 1
                withAnimation { showsCopied = true }
            } label: {
                Label(TodayText.copyForClaude, systemImage: "doc.on.doc").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityIdentifier(AccessibilityID.todayCopy)
            if model.canFinish {
                Button {
                    sheet = .finish
                } label: {
                    Text(TodayText.finish).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier(AccessibilityID.todayFinish)
            }
            Button(role: .destructive) {
                isConfirmingCancel = true
            } label: {
                Text(TodayText.cancelBake).frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityIdentifier(AccessibilityID.todayCancel)
            .alert(TodayText.cancelBakeTitle, isPresented: $isConfirmingCancel) {
                Button(TodayText.cancelBakeConfirm, role: .destructive) {
                    expanded = []
                    Task { await model.cancel() }
                }
                Button(TodayText.keepBake, role: .cancel) {}
            } message: {
                Text(TodayText.cancelBakeMessage)
            }
        }
    }

    private var copiedNotice: some View {
        Label(TodayText.copied, systemImage: "checkmark.circle")
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .capsule)
            .padding(.bottom, 16)
            .transition(.opacity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(TodayText.copied)
            .accessibilityAddTraits(.isStaticText)
            .accessibilityIdentifier(AccessibilityID.todayCopied)
            .onAppear { AccessibilityNotification.Announcement(TodayText.copied).post() }
    }

    // MARK: - Hojas

    /// Una sola hoja a la vez. «Qué ha cambiado» manda sobre las demás: al responder un control que
    /// cambia el plan, la hoja del control se cambia por ella; al cerrarla, el modelo lo sabe.
    /// La hoja que se ve: «Qué ha cambiado» si hay cambios, si no la pedida.
    private var currentSheet: TodaySheet? {
        model.changes != nil ? .changes : sheet
    }

    private var sheetBinding: Binding<TodaySheet?> {
        Binding(
            get: { currentSheet },
            set: { newValue in
                if newValue == nil, model.changes != nil { model.dismissChanges() }
                sheet = newValue == .changes ? nil : newValue
            }
        )
    }

    /// Cierra la hoja tras guardar o, si no se pudo, cuando se cierre el aviso.
    private func close() {
        if app.saveError != nil {
            closesAfterSaveError = true
        } else {
            sheet = nil
        }
    }

    @ViewBuilder
    private func sheetContent(_ sheet: TodaySheet) -> some View {
        switch sheet {
        case .control(let step):
            ControlSheet(row: step) { answer in
                await model.answer(step.id, answer)
                // Ya con los cambios en el modelo: si los hay, la hoja pasa a ser la suya.
                close()
            }
        case .changes:
            if let changes = model.changes {
                ChangesSheet(changes: changes) { model.dismissChanges() }
            }
        case .finish:
            FinishSheet(save: { note in
                await model.finish(note: note)
                close()
            }, cancel: { self.sheet = nil })
        case .newPlan:
            if let newPlanModel {
                NewPlanFlow(model: newPlanModel) { self.sheet = nil }
            }
        }
    }
}

/// Las hojas de «Hoy».
enum TodaySheet: Identifiable, Equatable {
    case control(TodayModel.StepRow)
    case changes
    case finish
    case newPlan

    var id: String {
        switch self {
        case .control(let step): "control-\(step.id.rawValue)"
        case .changes: "changes"
        case .finish: "finish"
        case .newPlan: "new-plan"
        }
    }
}

/// La cabecera: qué pan, cuánto, cuándo está listo y si va en hora.
private struct HeaderCard: View {
    let header: TodayModel.Header

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(header.recipe).font(.headline)
                Text(header.pieces).font(.subheadline).foregroundStyle(.secondary)
                Text(header.ready).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Text(TodayText.status(header.status))
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .foregroundStyle(statusColor)
                .background(statusColor.opacity(0.14), in: .capsule)
                .accessibilityIdentifier(AccessibilityID.todayStatus)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 12))
    }

    private var statusColor: Color {
        header.status == .onTime ? Theme.ok : Theme.warn
    }
}
