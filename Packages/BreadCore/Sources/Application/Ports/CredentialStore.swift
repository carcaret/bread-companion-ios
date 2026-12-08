/// Puerto: dónde se guarda un token, el de GitHub o el de Home Assistant (en el iPhone, el Llavero;
/// nunca en un fichero).
public protocol CredentialStore: Sendable {
    func token() async throws -> String?
    /// `nil` lo borra.
    func setToken(_ token: String?) async throws
}
