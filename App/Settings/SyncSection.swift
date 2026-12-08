import Presentation
import SwiftUI
import ViewModels

/// La pantalla «Copia en GitHub» de Ajustes, con su conflicto y su confirmación.
struct SyncScreen: View {
    let sync: SyncModel
    @State private var isConfirmingDownload = false

    var body: some View {
        List {
            SyncSection(sync: sync, isConfirmingDownload: $isConfirmingDownload)
        }
        .syncAlerts(sync, isConfirmingDownload: $isConfirmingDownload)
        .navigationTitle(SyncText.section)
    }
}

/// «Copia en GitHub»: el estado en palabras llanas, lo que se puede pedir (sincronizar ahora,
/// resolver un conflicto o sustituir lo del iPhone por lo de GitHub) y dónde está la copia con el
/// token (que va al Llavero); una vez configurada, eso va plegado en «Conexión», porque se toca una
/// vez. El resultado sale debajo.
struct SyncSection: View {
    @Bindable var sync: SyncModel
    @Binding var isConfirmingDownload: Bool
    @State private var showsConnection = false

    var body: some View {
        Section {
            HStack(alignment: .firstTextBaseline) {
                Text(SyncText.status)
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Text(sync.statusText)
                        .foregroundStyle(sync.hasConflict || sync.statusDetail != nil ? .orange : .secondary)
                        .accessibilityIdentifier(AccessibilityID.syncStatus)
                    if let detail = sync.statusDetail {
                        Text(detail)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                            .accessibilityIdentifier(AccessibilityID.syncStatusDetail)
                    }
                }
            }
            .frame(minHeight: TouchTarget.minimum)
            if !sync.isConfigured {
                connection
            } else {
                button(SyncText.syncNow, systemImage: "arrow.triangle.2.circlepath", id: AccessibilityID.syncNow) {
                    await sync.syncNow()
                }
                .disabled(sync.isWorking)
                if sync.hasConflict {
                    button(SyncText.resolveConflict, systemImage: "exclamationmark.triangle", id: AccessibilityID.syncResolve) {
                        sync.resolveConflict()
                    }
                    .disabled(sync.isWorking)
                }
                Button(role: .destructive) {
                    isConfirmingDownload = true
                } label: {
                    Label(SyncText.download, systemImage: "icloud.and.arrow.down")
                        .frame(minHeight: TouchTarget.minimum)
                }
                .disabled(sync.isWorking)
                .accessibilityIdentifier(AccessibilityID.syncDownload)
                DisclosureGroup(SyncText.connection, isExpanded: $showsConnection) {
                    connection
                }
                .frame(minHeight: TouchTarget.minimum)
            }
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                if let message = sync.message {
                    Text(message)
                        .foregroundStyle(.primary)
                        .accessibilityIdentifier(AccessibilityID.syncMessage)
                }
                Text(SyncText.footer)
            }
        }
    }

    /// Dónde está la copia, el token y «Guardar y conectar».
    @ViewBuilder private var connection: some View {
        field(SyncText.repository, text: $sync.repository, prompt: SyncText.repository, id: AccessibilityID.syncRepository)
        field(SyncText.branch, text: $sync.branch, prompt: SyncText.branchPrompt, id: AccessibilityID.syncBranch)
        field(SyncText.path, text: $sync.path, prompt: SyncText.pathPrompt, id: AccessibilityID.syncPath)
        LabeledContent(SyncText.token) {
            SecureField(SyncText.token, text: $sync.token, prompt: Text(SyncText.tokenPrompt))
                .multilineTextAlignment(.trailing)
                .textContentType(.password)
                .accessibilityIdentifier(AccessibilityID.syncToken)
        }
        .frame(minHeight: TouchTarget.minimum)
        button(SyncText.save, systemImage: "checkmark.icloud", id: AccessibilityID.syncSave) {
            await sync.configure()
        }
        .disabled(!sync.canSave || sync.isWorking)
    }

    /// Un campo de texto con su nombre delante, sin mayúsculas ni correcciones (son nombres de GitHub).
    private func field(_ title: String, text: Binding<String>, prompt: String, id: String) -> some View {
        LabeledContent(title) {
            TextField(title, text: text, prompt: Text(prompt))
                .multilineTextAlignment(.trailing)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier(id)
        }
        .frame(minHeight: TouchTarget.minimum)
    }

    private func button(_ title: String, systemImage: String, id: String, action: @escaping @MainActor () async -> Void) -> some View {
        Button {
            Task { await action() }
        } label: {
            Label(title, systemImage: systemImage)
                .frame(minHeight: TouchTarget.minimum)
        }
        .accessibilityIdentifier(id)
    }
}

extension View {
    /// El conflicto y la confirmación de «Sustituir por los datos de GitHub». Alertas: se abren desde
    /// un botón de la sección y no salen de nada concreto (como en gym).
    func syncAlerts(_ sync: SyncModel, isConfirmingDownload: Binding<Bool>) -> some View {
        modifier(SyncAlerts(sync: sync, isConfirmingDownload: isConfirmingDownload))
    }
}

private struct SyncAlerts: ViewModifier {
    @Bindable var sync: SyncModel
    @Binding var isConfirmingDownload: Bool

    func body(content: Content) -> some View {
        content
            .alert(SyncText.conflictTitle, isPresented: $sync.isConflictPresented) {
                Button(SyncText.keepLocal) { Task { await sync.keepLocal() } }
                // Lo de este iPhone se pierde: en rojo.
                Button(SyncText.keepRemote, role: .destructive) { Task { await sync.keepRemote() } }
                Button(SyncText.cancel, role: .cancel) { sync.cancelConflict() }
            } message: {
                Text(SyncText.conflictMessage)
            }
            .alert(SyncText.downloadTitle, isPresented: $isConfirmingDownload) {
                Button(SyncText.downloadConfirm, role: .destructive) { Task { await sync.download() } }
                Button(SyncText.cancel, role: .cancel) {}
            } message: {
                Text(SyncText.downloadMessage)
            }
    }
}
