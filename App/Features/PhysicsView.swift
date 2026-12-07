import CoreMotion
import SpriteKit
import SwiftUI

final class PhysicsScene: SKScene {
    private let motion = CMMotionManager()

    override func didMove(to view: SKView) {
        backgroundColor = .black
        physicsBody = SKPhysicsBody(edgeLoopFrom: frame)
        for _ in 0..<30 {
            addBall(at: CGPoint(x: CGFloat.random(in: 40...(frame.width - 40)),
                                y: CGFloat.random(in: frame.height / 2...(frame.height - 40))))
        }
        motion.startAccelerometerUpdates()
    }

    override func willMove(from view: SKView) {
        motion.stopAccelerometerUpdates()
    }

    override func update(_ currentTime: TimeInterval) {
        guard let a = motion.accelerometerData?.acceleration else { return }
        physicsWorld.gravity = CGVector(dx: a.x * 25, dy: a.y * 25)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { addBall(at: touch.location(in: self)) }
    }

    private func addBall(at point: CGPoint) {
        let radius = CGFloat.random(in: 12...30)
        let ball = SKShapeNode(circleOfRadius: radius)
        ball.fillColor = UIColor(hue: CGFloat.random(in: 0...1), saturation: 0.7, brightness: 1, alpha: 1)
        ball.strokeColor = .clear
        ball.position = point
        let body = SKPhysicsBody(circleOfRadius: radius)
        body.restitution = 0.6
        ball.physicsBody = body
        addChild(ball)
    }
}

struct PhysicsView: View {
    @State private var scene: PhysicsScene = {
        let scene = PhysicsScene()
        scene.size = CGSize(width: 390, height: 780)
        scene.scaleMode = .resizeFill
        return scene
    }()

    var body: some View {
        SpriteView(scene: scene)
            .ignoresSafeArea()
            .overlay(alignment: .top) {
                Text("הטה את הטלפון. געת במסך כדי להוסיף כדורים")
                    .font(.footnote)
                    .padding(6)
                    .background(.black.opacity(0.5), in: Capsule())
            }
            .navigationTitle("פיזיקה")
            .navigationBarTitleDisplayMode(.inline)
    }
}
