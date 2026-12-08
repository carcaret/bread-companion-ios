extension String {
    /// Sin los espacios (y saltos de línea) del principio y del final, como un token pegado.
    func trimmingWhitespace() -> String {
        String(drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
    }
}
