//
//  Text.swift
//  PlumaPlot
//

import Foundation

nonisolated extension StringProtocol {
    /// Nothing to read, just spaces at most.
    var isBlank: Bool { allSatisfy(\.isWhitespace) }
}

nonisolated extension String {
    /// Also with invisible characters, such as spaces without width.
    var isBlankName: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// With a number after it if it is one of the names already.
    func madeUnique(among names: [String]) -> String {
        var name = self, number = 2
        while names.contains(name) {
            name = "\(self) \(number)"
            number += 1
        }
        return name
    }
}
