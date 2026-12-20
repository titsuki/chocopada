"""Bundle the local promo editor as a single offline HTML file."""
import base64
import wave
from pathlib import Path

here = Path(__file__).resolve().parent
out = here.parent / "dist" / "ChocoPada-Studio.html"
out.parent.mkdir(exist_ok=True)
page = (here / "studio.html").read_text(encoding="utf-8")
with wave.open(str(here / "annyeonghaseyo.wav"), "rb") as greeting:
    if (greeting.getframerate(), greeting.getnchannels(), greeting.getsampwidth()) != (48000, 1, 2):
        raise ValueError("Expected mono 48 kHz 16-bit speech")
    pcm = base64.b64encode(greeting.readframes(greeting.getnframes())).decode("ascii")
demo = (here / "demo.js").read_text(encoding="utf-8").replace("__SPEECH_PCM__", pcm)
page = page.replace('<script src="demo.js"></script>', f"<script>{demo}</script>")
for name, path in {
    "duck.png": here / "duck.png",
    "Seoul.png": here.parent / "ChocoPada.swiftpm/Resources/Seoul.png",
    "ChocoPada.png": here.parent / "ChocoPada.swiftpm/Resources/ChocoPada.png",
}.items():
    data = base64.b64encode(path.read_bytes()).decode("ascii")
    page = page.replace(f'src="{name}"', f'src="data:image/png;base64,{data}"')
out.write_text(page, encoding="utf-8")
print(out)
