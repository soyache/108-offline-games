import SwiftUI
import UIKit

/// Un dedo sobre la pantalla.
struct TouchPoint: Identifiable, Equatable {
    let id: ObjectIdentifier
    var location: CGPoint
    var began: CGPoint
}

/// Superficie transparente que reporta TODOS los dedos a la vez.
///
/// SwiftUI `DragGesture` sigue un solo dedo; para duelos en los que dos personas tocan
/// al mismo tiempo (Pong, hockey de aire…) usa esto.
///
/// ```swift
/// MultiTouchSurface { touches in engine.touches = touches }
/// ```
struct MultiTouchSurface: UIViewRepresentable {
    var onChange: ([TouchPoint]) -> Void
    var onEnded: ((TouchPoint) -> Void)? = nil

    func makeUIView(context: Context) -> MultiTouchUIView {
        let view = MultiTouchUIView()
        view.onChange = onChange
        view.onEnded = onEnded
        return view
    }

    func updateUIView(_ uiView: MultiTouchUIView, context: Context) {
        uiView.onChange = onChange
        uiView.onEnded = onEnded
    }
}

final class MultiTouchUIView: UIView {
    var onChange: (([TouchPoint]) -> Void)?
    var onEnded: ((TouchPoint) -> Void)?
    private var active: [ObjectIdentifier: TouchPoint] = [:]

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        isExclusiveTouch = false
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) no se usa") }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let p = t.location(in: self)
            active[ObjectIdentifier(t)] = TouchPoint(id: ObjectIdentifier(t), location: p, began: p)
        }
        emit()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            active[ObjectIdentifier(t)]?.location = t.location(in: self)
        }
        emit()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        finish(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        finish(touches)
    }

    private func finish(_ touches: Set<UITouch>) {
        for t in touches {
            if var point = active.removeValue(forKey: ObjectIdentifier(t)) {
                point.location = t.location(in: self)
                onEnded?(point)
            }
        }
        emit()
    }

    private func emit() {
        onChange?(Array(active.values))
    }
}
