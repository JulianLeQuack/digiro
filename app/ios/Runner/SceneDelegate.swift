import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  // Deckende Ansicht beim Wechsel in den Hintergrund, damit die App-Vorschau
  // keine Kontodaten zeigt (REQ-002 K4).
  private var abdeckung: UIView?

  override func sceneWillResignActive(_ scene: UIScene) {
    if abdeckung == nil, let fenster = window {
      let ansicht = UIView(frame: fenster.bounds)
      ansicht.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      ansicht.backgroundColor = .systemBackground
      fenster.addSubview(ansicht)
      abdeckung = ansicht
    }
    super.sceneWillResignActive(scene)
  }

  override func sceneDidBecomeActive(_ scene: UIScene) {
    abdeckung?.removeFromSuperview()
    abdeckung = nil
    super.sceneDidBecomeActive(scene)
  }
}
