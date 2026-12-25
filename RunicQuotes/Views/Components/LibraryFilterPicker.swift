//
//  LibraryFilterPicker.swift
//  RunicQuotes
//
//  Created by Claude on 25.12.26.
//

import SwiftUI

/// A menu leaves room for full-size labels when segments would become too narrow.
struct LibraryFilterPicker<Selection: Hashable, Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    @Binding var selection: Selection
    @ViewBuilder let content: () -> Content

    var body: some View {
        let picker = Picker(self.title, selection: self.$selection, content: self.content)
        if self.typeSize.isAccessibilitySize {
            picker.pickerStyle(.menu)
        } else {
            picker.pickerStyle(.segmented)
        }
    }
}
