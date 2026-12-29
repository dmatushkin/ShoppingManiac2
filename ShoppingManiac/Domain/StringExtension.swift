//
//  StringExtension.swift
//  ShoppingManiac2
//
//  Created by Dmitry Matyushkin on 10.10.2021.
//

import Foundation

extension String {

    nonisolated var nilIfEmpty: String? {
        return self.isEmpty ? nil : self
    }

    nonisolated var shoppingNormalizedName: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Persistent catalog keys must be identical across devices and language changes.
    nonisolated var shoppingCanonicalName: String {
        let name = shoppingNormalizedName
        let folded = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        // A name made entirely of combining marks must not become the empty store selection.
        return (folded.nilIfEmpty ?? name).lowercased()
    }
}
