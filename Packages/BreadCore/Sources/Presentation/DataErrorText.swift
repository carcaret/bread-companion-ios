/// Cuando los datos guardados en el iPhone no se pueden leer: la app no sale vacía como si no
/// hubiera nada, lo dice y no los toca. Y si un cambio no se pudo guardar, también lo dice.
public enum DataErrorText {
    public static let loadTitle = "No se pudieron leer los datos"
    public static let loadMessage = "Tus datos siguen en este iPhone y no se han tocado. Prueba otra vez; si sigue igual, no crees nada nuevo hasta resolverlo."
    public static let retry = "Reintentar"
    /// Un cambio que no se pudo guardar: el aviso, con el error y «Vale».
    public static let saveTitle = "No se pudo guardar"
    public static let ok = "Vale"
}
