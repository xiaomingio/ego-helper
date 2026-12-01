// 文件说明: 提供原生菜单内的连续宽度调节及当前宽度读数。
// 宽度由 SpaceModel 保存，窗口边缘拖动由 PanelController 处理。
import AppKit
import SwiftUI

struct PanelWidthControl: View {
    @ObservedObject var model: SpaceModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.text("宽度 \(Int(model.panelWidth)) pt")).font(.system(size: 12))
            WidthSlider(model: model).frame(height: 22)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}


private struct WidthSlider: NSViewRepresentable {
    @ObservedObject var model: SpaceModel

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeNSView(context: Context) -> NSSlider {
        let slider = NSSlider()
        slider.cell = WidthSliderCell()
        slider.minValue = Double(SpaceModel.widthRange.lowerBound)
        slider.maxValue = Double(SpaceModel.widthRange.upperBound)
        slider.isContinuous = true
        slider.numberOfTickMarks = 0
        slider.target = context.coordinator
        slider.action = #selector(Coordinator.change(_:))
        slider.setAccessibilityLabel(L10n.text("浮层宽度"))
        return slider
    }

    func updateNSView(_ slider: NSSlider, context: Context) {
        slider.setAccessibilityLabel(L10n.text("浮层宽度"))
        slider.doubleValue = Double(model.panelWidth)
    }

    @MainActor
    final class Coordinator: NSObject {
        let model: SpaceModel
        init(model: SpaceModel) { self.model = model }
        @objc func change(_ sender: NSSlider) { model.setPanelWidth(CGFloat(sender.doubleValue)) }
    }
}

private final class WidthSliderCell: NSSliderCell {
    override func drawKnob(_ knobRect: NSRect) {
        let rect = knobRect.insetBy(dx: 1, dy: 1)
        let knob = NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2)
        let dark = controlView?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        NSColor(white: dark ? 0.85 : 1, alpha: 1).setFill()
        knob.fill()
        NSColor(white: dark ? 0.2 : 0.65, alpha: 1).setStroke()
        knob.lineWidth = 0.5
        knob.stroke()
    }
}
