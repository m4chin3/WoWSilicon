import SwiftUI

struct GraphicsSectionView: View {
    @Binding var settings: GraphicsSettings
    var showsWoWSettings: Bool = true
    var isWrath = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {

            GroupBox("Graphics Backend") {
                VStack(alignment: .leading, spacing: 10) {
                    Picker("Graphics Backend", selection: $settings.backend) {
                        ForEach(GraphicsBackend.allCases, id: \.self) { backend in
                            Text(backend.displayName).tag(backend)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .onChange(of: settings.backend) { _, backend in
                        if backend == .d9vk {
                            settings.hdrEnabled = false
                        }
                    }

                    if settings.backend == .d9vk {
                        Picker("Vulkan Driver", selection: $settings.vulkanDriver) {
                            ForEach(VulkanDriver.allCases, id: \.self) { driver in
                                Text(vulkanDriverLabel(driver))
                                    .tag(driver)
                                    .disabled(!isVulkanDriverAvailable(driver))
                            }
                        }
                    }

                    if showsWoWSettings {
                        Toggle("HDR Mode", isOn: $settings.hdrEnabled)
                            .toggleStyle(.switch)
                            .disabled(settings.backend != .mtld3d)
                    }

                    Text(backendHelpText)
                        .font(.caption)
                        .foregroundStyle(backendHelpIsWarning ? .orange : .secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if showsWoWSettings {
                // Display
                GroupBox("Display") {
                    VStack(spacing: 0) {
                        pickerRow("Window Mode", selection: $settings.windowMode, options: WindowMode.allCases, label: \.displayName)
                        Divider()
                        resolutionRow
                        Divider()
                        refreshRateRow
                        Divider()
                        toggleRow("VSync", isOn: $settings.vsync)
                        if isWrath {
                            Divider()
                            fpsLimitRow("Foreground FPS Limit", selection: $settings.maxFPS,
                                        options: GraphicsSettings.commonFPSLimits, gameDefault: 200)
                            Divider()
                            fpsLimitRow("Background FPS Limit", selection: $settings.maxFPSBackground,
                                        options: GraphicsSettings.commonBackgroundFPSLimits, gameDefault: 30)
                        }
                    }
                }

                // Quality
                GroupBox("Quality") {
                    VStack(spacing: 0) {
                        pickerRow("Anti-Aliasing", selection: $settings.multisampling, options: Multisampling.allCases, label: \.displayName)
                        Divider()
                        pickerRow("Texture Filtering", selection: $settings.textureFiltering, options: isWrath ? TextureFiltering.modes : TextureFiltering.legacyChoices, label: \.displayName)
                        Divider()
                        pickerRow("Shadows", selection: $settings.shadowQuality, options: ShadowQuality.allCases, label: \.displayName)
                        Divider()
                        toggleRow("Specular Lighting", isOn: $settings.specular)
                        Divider()
                        toggleRow("Projected Textures", isOn: $settings.projectedTextures)
                    }
                }

                // Distance & Environment
                GroupBox("Distance & Environment") {
                    VStack(spacing: 0) {
                        viewDistanceRow
                        Divider()
                        groundEffectRow
                        Divider()
                        weatherRow
                        Divider()
                        particleRow
                    }
                }
            }
        }
    }

    private var backendHelpText: String {
        if settings.backend == .d9vk && !settings.vulkanDriver.isSupportedOnCurrentMacOS {
            return "KosmicKrisp requires macOS 26 or later. Select MoltenVK to use this profile on the current Mac."
        }
        if !showsWoWSettings {
            return settings.backend == .mtld3d
                ? "Uses the bundled Metal-based Direct3D 9 renderer."
                : (settings.vulkanDriver == .kosmicKrisp
                    ? "Uses the bundled DXVK 3.1 Direct3D 9 renderer."
                    : "Uses the bundled macOS D9VK Direct3D 9 renderer.")
        }
        if settings.backend == .mtld3d {
            return "Experimental Metal backend. Some WoW clients or configurations may have rendering issues or crashes."
        }
        if settings.vulkanDriver == .kosmicKrisp {
            return "DXVK 3.1 through the experimental Metal 4 Vulkan driver. Requires macOS 26 or newer."
        }
        return "Default Vulkan-based backend with broad compatibility. MTLD3D is required for HDR mode."
    }

    private var backendHelpIsWarning: Bool {
        settings.backend == .mtld3d
            || (settings.backend == .d9vk && !settings.vulkanDriver.isSupportedOnCurrentMacOS)
    }

    private func vulkanDriverLabel(_ driver: VulkanDriver) -> String {
        driver.isSupportedOnCurrentMacOS ? driver.displayName : "\(driver.displayName) (macOS 26+)"
    }

    private func isVulkanDriverAvailable(_ driver: VulkanDriver) -> Bool {
        driver.isSupportedOnCurrentMacOS
            && (driver == .moltenVK || BundledWineRuntime.vulkanDriverManifestURL(for: driver) != nil)
    }

    // MARK: - Row builders

    private func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
                .frame(maxWidth: .infinity, alignment: .leading)
            Toggle("", isOn: isOn)
                .toggleStyle(.switch)
                .labelsHidden()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func pickerRow<T: Hashable>(
        _ title: String,
        selection: Binding<T>,
        options: [T],
        label: KeyPath<T, String>
    ) -> some View {
        GraphicsSettingRow(title: title) {
            Picker(title, selection: selection) {
                ForEach(options, id: \.self) { option in
                    Text(option[keyPath: label]).tag(option)
                }
            }
            .labelsHidden()
            .fixedSize()
        }
    }

    private var resolutionRow: some View {
        HStack {
            Text("Resolution")
            Spacer()
            Picker("", selection: $settings.resolution) {
                Text("Default").tag("")
                if !settings.resolution.isEmpty, !GraphicsSettings.commonResolutions.contains(settings.resolution) {
                    Text(settings.resolution).tag(settings.resolution)
                }
                ForEach(GraphicsSettings.commonResolutions, id: \.self) { res in
                    Text(res).tag(res)
                }
            }
            .labelsHidden()
            .fixedSize()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private var refreshRateRow: some View {
        HStack {
            Text("Refresh Rate")
            Spacer()
            Picker("", selection: $settings.refreshRate) {
                if !GraphicsSettings.commonRefreshRates.contains(settings.refreshRate) {
                    Text("\(settings.refreshRate) Hz").tag(settings.refreshRate)
                }
                ForEach(GraphicsSettings.commonRefreshRates, id: \.self) { rate in
                    Text("\(rate) Hz").tag(rate)
                }
            }
            .labelsHidden()
            .fixedSize()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private func fpsLimitRow(
        _ title: String, selection: Binding<Int?>, options: [Int], gameDefault: Int
    ) -> some View {
        GraphicsSettingRow(title: title) {
            Picker(title, selection: selection) {
                Text("Game Default (\(gameDefault))").tag(Int?.none)
                if let limit = selection.wrappedValue, !options.contains(limit) {
                    Text(limit == 0 ? "Unlimited" : "\(limit)").tag(Int?.some(limit))
                }
                ForEach(options, id: \.self) { limit in
                    Text(limit == 0 ? "Unlimited" : "\(limit)").tag(Int?.some(limit))
                }
            }
            .labelsHidden()
            .fixedSize()
        }
    }

    private var viewDistanceRow: some View {
        GraphicsSliderRow(
            title: "View Distance", label: "\(settings.viewDistance)",
            value: Binding(get: { Double(settings.viewDistance) }, set: { settings.viewDistance = Int($0) }),
            range: 177...1277, step: 50
        )
    }

    private var groundEffectRow: some View {
        GraphicsSliderRow(
            title: "Ground Effects", label: groundEffectLabel,
            value: Binding(get: { Double(settings.groundEffectDensity) }, set: { settings.groundEffectDensity = Int($0) }),
            range: 0...3, step: 1
        )
    }

    private var groundEffectLabel: String {
        switch settings.groundEffectDensity {
        case 0: return "Off"
        case 1: return "Low"
        case 2: return "Medium"
        default: return "High"
        }
    }

    private var weatherRow: some View {
        GraphicsSliderRow(
            title: "Weather", label: weatherLabel,
            value: Binding(get: { Double(settings.weatherDensity) }, set: { settings.weatherDensity = Int($0) }),
            range: 0...3, step: 1
        )
    }

    private var weatherLabel: String {
        switch settings.weatherDensity {
        case 0: return "Off"
        case 1: return "Low"
        case 2: return "Medium"
        default: return "High"
        }
    }

    private var particleRow: some View {
        GraphicsSliderRow(
            title: "Particle Density", label: "\(Int(settings.particleDensity * 100))%",
            value: $settings.particleDensity, range: 0...1, step: 0.1
        )
    }
}

struct GraphicsSettingRow<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            content
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
}

struct GraphicsSliderRow<ValueLabel: View>: View {
    let title: String
    let label: String
    let value: Binding<Double>
    let range: ClosedRange<Double>
    let step: Double
    @ViewBuilder let valueLabel: ValueLabel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .frame(maxWidth: .infinity, alignment: .leading)
                valueLabel
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Slider(value: value, in: range, step: step)
                .accessibilityLabel(title)
                .accessibilityValue(label)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

extension GraphicsSliderRow where ValueLabel == Text {
    init(title: String, label: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double) {
        self.init(title: title, label: label, value: value, range: range, step: step) { Text(label) }
    }
}
