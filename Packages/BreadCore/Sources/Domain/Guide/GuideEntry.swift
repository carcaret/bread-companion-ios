/// Una entrada de la guía: un término o una idea, explicada en pocas frases. Los pasos del plan
/// enlazan a ella por su `id` (ver `StepText.guideEntry`).
public struct GuideEntry: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    /// La sección donde se agrupa: «Términos», «Ideas» o «Después del horno».
    public let section: String
    public let title: String
    public let body: String

    public init(id: String, section: String, title: String, body: String) {
        self.id = id
        self.section = section
        self.title = title
        self.body = body
    }
}
