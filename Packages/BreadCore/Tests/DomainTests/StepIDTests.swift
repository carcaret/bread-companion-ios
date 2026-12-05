@testable import Domain
import Foundation
import Testing

/// El id de cada paso: con tipo en el código y, guardado, el mismo texto de siempre
/// ("refresh-1", "control-bulk"…), para que los ficheros de antes se sigan leyendo.
@Suite("Id de los pasos")
struct StepIDTests {
    @Test("cada paso tiene el texto de siempre")
    func rawValues() {
        let ids: [(StepID, String)] = [
            (.refresh(1), "refresh-1"), (.refresh(2), "refresh-2"), (.scald, "scald"), (.preferment, "preferment"),
            (.mix, "mix"), (.rest, "rest"), (.bulk, "bulk"), (.fold(3), "fold-3"), (.shape, "shape"), (.proof, "proof"),
            (.moldProof, "moldProof"), (.preheat, "preheat"), (.bake(piece: 2), "bake-2"), (.oven(piece: 2), "oven-2"),
            (.cool, "cool"), (.control(of: .bulk), "control-bulk"), (.control(of: .refresh(1)), "control-refresh-1"),
            (.control(of: .oven(piece: 2)), "control-oven-2"),
        ]
        for (id, raw) in ids {
            #expect(id.rawValue == raw)
            #expect(StepID(rawValue: raw) == id, "\(raw)")
        }
    }

    @Test("un texto que no es un paso no es un id", arguments: ["", "amasar", "refresh", "refresh-", "refresh-x", "fold-0", "control-", "control-amasar", "bake--1"])
    func invalid(raw: String) {
        #expect(StepID(rawValue: raw) == nil)
    }

    @Test("se guarda como texto, también como clave de un diccionario")
    func codable() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let encoded = try encoder.encode(Wrapper(id: .control(of: .refresh(1)), done: [.mix: 1, .fold(2): 2]))
        #expect(String(decoding: encoded, as: UTF8.self) == #"{"done":{"fold-2":2,"mix":1},"id":"control-refresh-1"}"#)
        #expect(try JSONDecoder().decode(Wrapper.self, from: encoded) == Wrapper(id: .control(of: .refresh(1)), done: [.mix: 1, .fold(2): 2]))
    }

    @Test("un id guardado que no es un paso no se lee")
    func decodeInvalid() {
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(Wrapper.self, from: Data(#"{"id":"amasar","done":{}}"#.utf8)) }
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(Wrapper.self, from: Data(#"{"id":"mix","done":{"amasar":1}}"#.utf8)) }
    }

    @Test("el número de un refresco")
    func refreshNumber() {
        #expect(StepID.refresh(2).refreshNumber == 2)
        #expect(StepID.mix.refreshNumber == nil)
        #expect(StepID.control(of: .refresh(1)).refreshNumber == nil)
    }

    private struct Wrapper: Codable, Equatable {
        let id: StepID
        let done: [StepID: Int]
    }
}
