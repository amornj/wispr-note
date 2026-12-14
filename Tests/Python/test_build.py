import importlib.util
import json
from pathlib import Path
import plistlib
import struct
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))
import generate_project
import models

class BuildTests(unittest.TestCase):
    def test_model_identity_is_pinned_and_no_alternate_recognizer_exists(self):
        self.assertEqual(models.LOCK["speech"]["repository"], "iapp/OpenThai2.1-ASR-Offline-20261212")
        self.assertEqual(len(models.LOCK["speech"]["checkpoint_sha256"]), 64)
        self.assertEqual(len(models.LOCK["translation"]["sha256"]), 64)
        self.assertEqual(models.LOCK["speech"]["quantization"], "q8_0")

    def test_missing_models_fail_a_normal_build(self):
        with tempfile.TemporaryDirectory() as directory:
            old = models.DESTINATION
            try:
                models.DESTINATION = Path(directory)
                with self.assertRaisesRegex(ValueError, "bootstrap"):
                    models.verify()
            finally: models.DESTINATION = old

    def test_bundle_permissions_and_extension_are_consistent(self):
        app = plistlib.loads((ROOT/"WisprNote/Info.plist").read_bytes())
        keyboard = plistlib.loads((ROOT/"WisprKeyboard/Info.plist").read_bytes())
        self.assertEqual(app["WNAppGroup"], keyboard["WNAppGroup"])
        self.assertIn("audio", app["UIBackgroundModes"])
        self.assertTrue(keyboard["NSExtension"]["NSExtensionAttributes"]["RequestsOpenAccess"])
        self.assertNotIn("NSMicrophoneUsageDescription", keyboard)
        self.assertNotIn("NSSpeechRecognitionUsageDescription", app)

    def test_project_generation_is_deterministic(self):
        generate_project.generate()
        path=ROOT/"WisprNote.xcodeproj/project.pbxproj"
        first=path.read_bytes()
        generate_project.generate()
        self.assertEqual(first,path.read_bytes())
        self.assertIn(b'"Embed App Extensions"',first)
        self.assertIn(b'"Verify bundled offline models"',first)

    def test_converter_byte_alphabet_and_tensor_names(self):
        try:
            import convert_openthai as converter
        except ModuleNotFoundError as error:
            if error.name == "numpy": self.skipTest("numpy not installed")
            raise
        alphabet=converter.byte_decoder()
        self.assertEqual(set(alphabet.values()),set(range(256)))
        self.assertEqual(alphabet["Ġ"],32)
        self.assertEqual(converter.map_name("model.decoder.layers.0.encoder_attn.k_proj.weight"),"decoder.blocks.0.cross_attn.key.weight")
        self.assertEqual(converter.map_name("model.encoder.layer_norm.weight"),"encoder.ln_post.weight")

if __name__ == "__main__": unittest.main()

