// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantGames
import RadiantGeometry
import SwiftUI

/// What the Inspector says about the selected faces, or all of the selected brushes, and lets change.
struct FaceDetails: View {
    /// The map as it is drawn.
    let scene: MapScene

    /// What the panels show.
    let panels: PanelState

    var body: some View {
        let facts = FaceFacts(tools)
        if facts.isEmpty {
            Text("Choose the Faces tool and click a face, or select a brush.")
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text(facts.title).font(.headline)
            if let texture = facts.texture { TextureHeading(texture: texture.value, scene: scene, panels: panels) }
            if !facts.numbers.isEmpty { placement(facts) }
            placingButtons(facts)
            turningButtons
            if !settings.isEmpty { numbers(facts) }
            if !facts.flags.isEmpty { SurfaceFlags(tools: tools, facts: facts) }
        }
    }

    /// The map's tools.
    private var tools: EditorTools { scene.tools }

    /// The numbers of a texture's place on a face.
    ///
    /// - Parameter facts: What is known about the faces.
    /// - Returns: The fields.
    private func placement(_ facts: FaceFacts) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 6, verticalSpacing: 6) {
            GridRow {
                Text("Shift")
                field(.shiftX, "X", "Shift across", facts)
                field(.shiftY, "Y", "Shift down", facts)
            }
            GridRow {
                Text("Scale")
                field(.scaleX, "X", "Scale across", facts, step: 0.05)
                field(.scaleY, "Y", "Scale down", facts, step: 0.05)
            }
            GridRow {
                Text("Angle")
                field(.angle, "°", "Angle", facts)
            }
        }
    }

    /// Makes the field of a number.
    ///
    /// - Parameters:
    ///   - number: The number.
    ///   - symbol: What stands before it.
    ///   - name: Its name for VoiceOver.
    ///   - facts: What is known about the faces.
    ///   - step: How far an arrow key changes it.
    /// - Returns: The field.
    private func field(
        _ number: TextureNumber, _ symbol: String, _ name: LocalizedStringKey, _ facts: FaceFacts, step: Double = 1
    ) -> some View {
        NumberField(symbol: symbol, name: name, value: facts.numbers[number]?.value, step: step) { value in
            if let value { tools.setTexture(number, to: value) }
        }
    }

    /// The commands that place a texture by themselves.
    ///
    /// - Parameter facts: What is known about the faces.
    /// - Returns: The buttons.
    private func placingButtons(_ facts: FaceFacts) -> some View {
        HStack(spacing: 6) {
            Button("Fit") { tools.fitTexture() }.help("Make the picture as large as the face")
            Menu("Align") { AlignButtons(tools: tools) }
                .help("Move the picture to an edge of the face")
                .disabled(facts.count == 0)
            Button("Reset") { tools.resetTexture() }
                .help("Take away shift and angle, and use the game’s usual scale")
                .disabled(facts.count == 0)
        }
        .buttonStyle(.bordered)
        .buttonSizing(.flexible)
    }

    /// The commands that turn a texture over, and the panel to place it by hand.
    private var turningButtons: some View {
        HStack(spacing: 6) {
            Button("Rotate 90°") { tools.turnTexture() }.help("Turn the picture a quarter clockwise")
            Menu("Flip") { TextureFlipButtons(tools: tools) }.help("Mirror the picture")
            Button("UV Editor") { panels.showsUV.toggle() }.help("Show or hide the picture with the face on it")
        }
        .buttonStyle(.bordered)
        .buttonSizing(.flexible)
    }

    /// The numbers that the open game keeps on faces.
    private var settings: [(setting: FaceSetting, title: LocalizedStringKey)] {
        let features = scene.session.profile.features
        var settings: [(FaceSetting, LocalizedStringKey)] = []
        if features.contains(.faceLighting) { settings.append((.density, "Lightmap Density")) }
        if features.contains(.faceSubdivision) { settings.append((.subdivision, "Subdivision")) }
        if features.contains(.faceLighting) || features.contains(.faceLightValue) { settings.append((.light, "Light")) }
        return settings
    }

    /// The fields of those numbers.
    ///
    /// An empty one leaves the number to the texture.
    ///
    /// - Parameter facts: What is known about the faces.
    /// - Returns: The fields.
    private func numbers(_ facts: FaceFacts) -> some View {
        VStack(spacing: 6) {
            ForEach(settings, id: \.setting) { setting, title in
                HStack {
                    Text(title)
                    Spacer()
                    let answer = facts.settings[setting]
                    NumberField(
                        symbol: "", name: title, value: answer?.value ?? nil,
                        prompt: answer == .mixed ? "Mixed" : "Texture’s", canBeEmpty: true
                    ) { tools.setSetting(setting, to: $0) }
                    .frame(width: 96)
                }
            }
            if scene.session.profile.features.contains(.faceLighting) { lightColor(facts) }
        }
    }
}

extension FaceDetails {
    /// The colour of the light that the faces give off.
    ///
    /// - Parameter facts: What is known about the faces.
    /// - Returns: The colour's name with a well, and a button that leaves it to the texture.
    private func lightColor(_ facts: FaceFacts) -> some View {
        HStack {
            Text("Light Color")
            Spacer()
            let own = facts.lightColor?.value ?? nil
            // A colour comes a moment after it was chosen, when other faces can be selected already.
            let (faces, objects) = (tools.session.settledFaces, tools.session.settledSelection)
            if own != nil || facts.lightColor == .mixed {
                Button("Use the Texture’s", systemImage: "arrow.uturn.backward") { tools.setLightColor(nil) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(PanelButtonStyle())
                    .help("Leave the color to the texture")
            } else {
                Text("Texture’s")
            }
            ColorKeyWell(
                name: "Light Color",
                text: own.map { "\(min(1, $0.x)) \(min(1, $0.y)) \(min(1, $0.z))" } ?? "1 1 1"
            ) { text in
                guard let color = ColorText(text) else { return }
                tools.setLightColor(
                    [Double(color.red), Double(color.green), Double(color.blue)], of: faces, in: objects)
            }
        }
    }
}

/// The commands that move a texture to an edge of its face.
struct AlignButtons: View {
    /// The map's tools, or `nil` while no map is in front.
    let tools: EditorTools?

    var body: some View {
        Button("Left", systemImage: "align.horizontal.left") { tools?.alignTexture(.left) }
        Button("Right", systemImage: "align.horizontal.right") { tools?.alignTexture(.right) }
        Button("Top", systemImage: "align.vertical.top") { tools?.alignTexture(.top) }
        Button("Bottom", systemImage: "align.vertical.bottom") { tools?.alignTexture(.bottom) }
        Button("Center", systemImage: "align.horizontal.center") { tools?.alignTexture(.center) }
    }
}

/// The commands that mirror a texture.
struct TextureFlipButtons: View {
    /// The map's tools, or `nil` while no map is in front.
    let tools: EditorTools?

    var body: some View {
        Button("Horizontally") { tools?.flipTexture(isVertical: false) }
        Button("Vertically") { tools?.flipTexture(isVertical: true) }
    }
}

/// The picture and the name of the faces' texture, which open the browser.
private struct TextureHeading: View {
    /// The texture's name, or `nil` when the faces have different ones.
    let texture: String?

    /// The map as it is drawn, which has the picture.
    let scene: MapScene

    /// What the panels show.
    let panels: PanelState

    /// The picture, once it is there.
    @State private var thumbnail: TextureThumbnail?

    var body: some View {
        Button {
            panels.browserTab = .textures
            panels.showsBrowser = true
        } label: {
            HStack(spacing: 8) {
                ZStack {
                    Rectangle().fill(.primary.opacity(0.12))
                    if case .picture(let image, _, _) = thumbnail, texture != nil {
                        Image(decorative: image, scale: 1).resizable().interpolation(.medium).scaledToFit()
                    }
                }
                .frame(width: 56, height: 56)
                .clipShape(.rect(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 1) {
                    Text(texture ?? "Several Textures").fontWeight(.medium).lineLimit(2).truncationMode(.head)
                    if case .picture(_, let width, let height) = thumbnail, texture != nil {
                        Text("\(width) × \(height)").font(.callout).monospacedDigit()
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(PanelRowStyle(padding: 4, height: nil))
        .help("Show the textures")
        .task(id: texture) {
            guard let texture else { return }
            let picture = await scene.thumbnail(ofTexture: texture)
            if !Task.isCancelled { thumbnail = picture }
        }
    }
}

/// The surface flags of the faces, each to turn on or off.
private struct SurfaceFlags: View {
    /// The map's tools.
    let tools: EditorTools

    /// What is known about the faces.
    let facts: FaceFacts

    /// Whether the flags that are off everywhere are shown too.
    @State private var showsAll = false

    var body: some View {
        let flags = tools.session.profile.surfaceFlags
        let shown = showsAll ? flags : flags.filter { facts.flags[$0.bits] != .same(false) }
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Surface Flags").fontWeight(.semibold).accessibilityAddTraits(.isHeader)
                Spacer()
                Button(showsAll ? "Show Fewer" : "Show All") { showsAll.toggle() }.buttonStyle(.link)
            }
            if shown.isEmpty { Text("None") }
            ForEach(shown) { flag in
                FlagToggle(name: flag.name, help: flag.help, value: facts.flags[flag.bits] ?? .mixed) {
                    tools.setFlag(flag.bits, isOn: $0)
                }
            }
        }
        .toggleStyle(.checkbox)
    }
}

extension FaceFacts {
    /// How many faces and patches there are.
    var title: String {
        let faces = count == 1 ? "1 Face" : "\(count.formatted()) Faces"
        let patches = patchCount == 1 ? "1 Patch" : "\(patchCount.formatted()) Patches"
        return patchCount == 0 ? faces : count == 0 ? patches : "\(faces), \(patches)"
    }
}
