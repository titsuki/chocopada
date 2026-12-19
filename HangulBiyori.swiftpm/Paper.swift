import SwiftUI
import PencilKit

@MainActor struct Paper: UIViewRepresentable {
    let study: Study
    let index: Int
    let version: Int
    let pencilOnly: Bool

    func makeCoordinator() -> Coordinator { Coordinator(study, index) }

    func makeUIView(context: Context) -> PKCanvasView {
        let v = PKCanvasView()
        v.backgroundColor = .clear
        v.isOpaque = false
        v.overrideUserInterfaceStyle = .light
        v.isScrollEnabled = false
        v.bounces = false
        v.alwaysBounceVertical = false
        v.alwaysBounceHorizontal = false
        v.minimumZoomScale = 1
        v.maximumZoomScale = 1
        v.showsVerticalScrollIndicator = false
        v.showsHorizontalScrollIndicator = false
        v.tool = PKInkingTool(.pen, color: .black, width: 6)
        v.drawingPolicy = pencilOnly ? .pencilOnly : .anyInput
        v.delegate = context.coordinator
        v.accessibilityLabel = index == 0 ? "左の手書きマス" : "右の手書きマス"
        return v
    }

    let side: CGFloat

    func updateUIView(_ v: PKCanvasView, context: Context) {
        let c = context.coordinator
        let policy: PKCanvasViewDrawingPolicy = pencilOnly ? .pencilOnly : .anyInput
        if v.drawingPolicy != policy { v.drawingPolicy = policy }
        guard c.lastVersion != version || abs(side - c.lastWidth) > 0.5 else { return }
        c.lastVersion = version
        c.lastWidth = side
        c.replacing = true
        c.accepting = false
        let scale = max(1,side) / max(1,study.widths[index])
        v.drawing = study.ink[index].transformed(using: CGAffineTransform(scaleX: scale,y: scale))
        c.replacing = false
    }

    @MainActor final class Coordinator: NSObject, PKCanvasViewDelegate {
        weak var study: Study?
        let index: Int
        var lastVersion = -1
        var lastWidth: CGFloat = 0
        var replacing = false
        var accepting = false
        init(_ study: Study,_ index: Int) {
            self.study = study
            self.index = index
        }
        func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
            accepting = true
            study?.startStroke(index)
        }
        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            guard accepting, !replacing, let study, study.inkVersion[index] == lastVersion else { return }
            study.stroke(canvasView.drawing,at: index,width: max(1,lastWidth))
        }
        func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) {
            guard let study, !replacing, study.inkVersion[index] == lastVersion else { return }
            study.stroke(canvasView.drawing,at: index,width: max(1,lastWidth))
            study.endStroke(index)
        }
    }
}

@MainActor struct InkSquare: View {
    @ObservedObject var study: Study
    let index: Int
    let side: CGFloat
    var body: some View {
        let selected = study.round.active == index
        ZStack {
            RoundedRectangle(cornerRadius: 19).fill(Color.white)
            Path { path in
                path.move(to: CGPoint(x:0, y:side/2))
                path.addLine(to:CGPoint(x:side, y:side/2))
                path.move(to:CGPoint(x:side/2,y:0))
                path.addLine(to:CGPoint(x:side/2,y:side))
            }
            .stroke(Color.hair, style: StrokeStyle(lineWidth:1.4,dash:[5,5]))
            Text("\(index+1)").font(.caption.bold()).foregroundStyle(selected ? .white : Color.secondary)
                .frame(width:25,height:25).background(selected ? Color.royal : Color.mist, in:Circle())
                .padding(12).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
            if study.round.hint && selected && study.round.letter < study.answer.count {
                Text(String(study.answer[study.round.letter])).font(.system(size: side*0.76)).foregroundStyle(Color.hair)
            }
            Paper(study:study,index:index,version:study.inkVersion[index],pencilOnly:study.state.pen,side:side)
                .frame(width:side,height:side)
                .allowsHitTesting(selected || (!study.exam && study.state.delay > 0) || study.ink[1-index].strokes.isEmpty)
        }
        .frame(width:side,height:side)
        .clipShape(RoundedRectangle(cornerRadius:19))
        .overlay(RoundedRectangle(cornerRadius:19).stroke(selected ? Color.royal : Color.hair,lineWidth:selected ? 2.6 : 1.8).allowsHitTesting(false))
    }
}
