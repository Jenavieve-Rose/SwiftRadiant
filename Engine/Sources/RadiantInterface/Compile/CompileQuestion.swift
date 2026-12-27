// SPDX-License-Identifier: GPL-2.0-or-later
import SwiftUI

/// Asks what the compile has to know before it writes a file into the game's folder.
struct CompileQuestion: ViewModifier {
    /// The map's compiles.
    let compile: CompileModel

    func body(content: Content) -> some View {
        content.alert(
            compile.question?.title ?? "", isPresented: isAsking, presenting: compile.question
        ) { question in
            Button(question.action, role: .destructive) { compile.answer(true) }
            Button("Cancel", role: .cancel) { compile.answer(false) }
        } message: {
            Text($0.message)
        }
    }

    /// Whether there is a question.
    ///
    /// Only its buttons take it away, as they also answer it.
    private var isAsking: Binding<Bool> {
        Binding {
            compile.question != nil
        } set: { _ in
        }
    }
}

extension CompileModel.Question {
    /// What is in the way.
    var title: LocalizedStringKey {
        switch self {
        case .replaces(let file, _): "“\(file)” wasn’t made by SwiftRadiant."
        case .hides(let map): "The game has a map named “\(map)”."
        }
    }

    /// What would happen.
    var message: LocalizedStringKey {
        switch self {
        case .replaces(_, let bottle?): "Playing replaces the file in the bottle “\(bottle)”. You can’t undo this."
        case .replaces: "Going on replaces the file in the game’s maps folder. You can’t undo this."
        case .hides:
            """
            The game uses your map in its place for as long as yours is in the maps folder. To keep both, save your map \
            under another name.
            """
        }
    }

    /// What going on is called.
    var action: LocalizedStringKey {
        switch self {
        case .replaces: "Replace"
        case .hides: "Compile Anyway"
        }
    }
}
