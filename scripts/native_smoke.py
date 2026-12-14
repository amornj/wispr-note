#!/usr/bin/env python3
"""Real model checks through the exact C bridges used by the iPhone app."""
import ctypes
import json
from pathlib import Path
import platform
import subprocess
import sys
import wave
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
lock = json.loads((ROOT / "models.lock.json").read_text())

def build(component, key, name):
    output = ROOT / ".build/smoke" / name
    subprocess.run(["cmake","-S",str(ROOT/"Native"/component),"-B",str(output),"-DCMAKE_BUILD_TYPE=Release",f'-DWN_VENDOR={ROOT / "Vendor" / lock["runtimes"][key]["directory"]}'],check=True)
    subprocess.run(["cmake","--build",str(output),"--config","Release","--target",name,"-j","4"],check=True)
    extension = ".dylib" if platform.system()=="Darwin" else ".so"
    path = output / f"lib{name}{extension}"
    if platform.system()=="Windows": path = output / "Release" / (name+".dll")
    if platform.system()=="Darwin": path = next(output.rglob(name+".framework"))/name
    return ctypes.CDLL(str(path))

speech = build("Speech","speech","WNSpeech")
speech.wn_speech_open.argtypes=[ctypes.c_char_p]; speech.wn_speech_open.restype=ctypes.c_void_p
speech.wn_speech_decode.argtypes=[ctypes.c_void_p,ctypes.POINTER(ctypes.c_float),ctypes.c_int32]; speech.wn_speech_decode.restype=ctypes.c_char_p
speech.wn_speech_close.argtypes=[ctypes.c_void_p]; speech.wn_speech_error.restype=ctypes.c_char_p
models = ROOT / "WisprNote/Resources/Models"
handle = speech.wn_speech_open(str(models/lock["speech"]["output"]).encode())
assert handle, speech.wn_speech_error()
texts=[]
try:
    for filename in ("thai.wav","english.wav"):
        with wave.open(str(ROOT/"Tests/Fixtures"/filename)) as audio:
            assert audio.getframerate()==16000 and audio.getnchannels()==1 and audio.getsampwidth()==2
            samples=np.frombuffer(audio.readframes(audio.getnframes()),dtype="<i2").astype(np.float32)/32768
        result=speech.wn_speech_decode(handle,samples.ctypes.data_as(ctypes.POINTER(ctypes.c_float)),len(samples))
        assert result, speech.wn_speech_error()
        text=result.decode().strip(); assert text
        if filename=="thai.wav": assert any("\u0e00"<=c<="\u0e7f" for c in text), text
        else: assert "meeting" in text.lower() or "friday" in text.lower(), text
        texts.append(text)
finally: speech.wn_speech_close(handle)

translation=build("Translation","translation","WNTranslation")
translation.wn_translation_open.argtypes=[ctypes.c_char_p]; translation.wn_translation_open.restype=ctypes.c_void_p
translation.wn_translation_run.argtypes=[ctypes.c_void_p,ctypes.c_char_p,ctypes.c_int]; translation.wn_translation_run.restype=ctypes.c_char_p
translation.wn_translation_close.argtypes=[ctypes.c_void_p]; translation.wn_translation_error.restype=ctypes.c_char_p
handle=translation.wn_translation_open(str(models/lock["translation"]["output"]).encode())
assert handle, translation.wn_translation_error()
try:
    for source,english in [("วันนี้อากาศดีมาก",1),("The meeting is scheduled for Friday morning.",0)]:
        result=translation.wn_translation_run(handle,source.encode(),english)
        assert result, translation.wn_translation_error()
        result=result.decode().strip(); assert result
        assert (any("\u0e00"<=c<="\u0e7f" for c in result)) == (not english), result
        if english: assert "weather" in result.lower(), result
        else: assert "ประชุม" in result and "ศุกร์" in result, result
    translation.wn_translation_cancel()
    assert translation.wn_translation_run(handle,b"Hello",0) is None
finally: translation.wn_translation_close(handle)
print("Real OpenThai Thai/English and ChindaMT two-direction checks passed.")
