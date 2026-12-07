import io
import os
import sys
import wave
from unittest.mock import patch
from fastapi.testclient import TestClient

ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "../.."))
BACKEND_DIR = os.path.join(ROOT_DIR, "backend")
if BACKEND_DIR not in sys.path:
    sys.path.insert(0, BACKEND_DIR)

from app.main import app  # noqa: E402


def _make_silence_wav(duration_sec: float = 0.25, sample_rate: int = 16000) -> bytes:
    buf = io.BytesIO()
    with wave.open(buf, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sample_rate)
        wf.writeframes(b"\x00\x00" * int(duration_sec * sample_rate))
    return buf.getvalue()


def test_transcribe_speech_english_and_tamil_unicode():
    wav_data = _make_silence_wav()
    client = TestClient(app)

    with patch(
        "app.api.v1.speech.sr.Recognizer.recognize_google",
        return_value="அனுமதியற்ற நபர் நுழைவு",
    ) as mock_google:
        res = client.post(
            "/api/v1/speech/transcribe",
            files={"file": ("voice.wav", wav_data, "audio/wav")},
            data={"language": "ta-IN", "allow_fallback": "true"},
        )
    assert res.status_code == 200
    body = res.json()
    assert body["text"] == "அனுமதியற்ற நபர் நுழைவு"
    assert body["language"] == "ta-IN"
    assert body["no_speech"] is False
    mock_google.assert_called_once()


def test_transcribe_speech_rejects_empty_or_corrupt_audio():
    client = TestClient(app)

    empty_res = client.post(
        "/api/v1/speech/transcribe",
        files={"file": ("empty.wav", b"", "audio/wav")},
        data={"language": "en-IN"},
    )
    assert empty_res.status_code == 400

    corrupt_res = client.post(
        "/api/v1/speech/transcribe",
        files={"file": ("bad.wav", b"not-a-wav-file", "audio/wav")},
        data={"language": "en-IN"},
    )
    assert corrupt_res.status_code == 400
