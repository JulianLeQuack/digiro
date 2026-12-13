package eu.digiro.digiro

import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity

// FlutterFragmentActivity: der Biometrie-Dialog braucht eine FragmentActivity.
// FLAG_SECURE: keine Bildschirmfotos und keine Kontodaten in der App-Vorschau
// (REQ-002 K4).
class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        window.setFlags(
            WindowManager.LayoutParams.FLAG_SECURE,
            WindowManager.LayoutParams.FLAG_SECURE,
        )
        super.onCreate(savedInstanceState)
    }
}
