/// Cuando los datos guardados en el iPhone no se pueden leer: la app no sale vacía como si no
/// hubiera nada, lo dice y no los toca.
public enum DataErrorText {
    public static let loadTitle = "No se pudieron leer los datos"
    public static let loadMessage = "Tus datos siguen en este iPhone y no se han tocado. Prueba otra vez; si sigue igual, no crees nada nuevo hasta resolverlo."
    public static let retry = "Reintentar"
}
