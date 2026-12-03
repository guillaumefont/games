#!/usr/bin/env python3
"""Story audio and portraits (story overhaul phase 4). Nothing here ships except what it writes into the project.

  parse     aurite-front/story/c1.md .. c3.md  ->  godot/story/script.json (episodes, segments, lines, line keys)
  voice     every line of the script, one Kokoro voice per speaker  ->  godot/voice/story/<key>.ogg
            plus godot/story/lipsync.json: per line its length and a mouth-opening track (25 per second, 0..9)
  portrait  one fixed reference image per on-screen speaker (anchors and briefers) and its blink frame
            ->  godot/art/story/<who>.png, <who>_blink.png. The face is animated live by shaders/portrait.gdshader.

The voices are Kokoro-82M (Apache 2.0) through kokoro-onnx (MIT); the portraits are DreamShaper 8 and its inpainting
twin (CreativeML OpenRAIL-M: use is allowed commercially, the model may not be used for the uses its licence lists).
No credit is needed for either (Guillaume: only where a licence requires it).

Setup (once, outside the repo; CPU is enough, a portrait takes about two minutes):
  python3 -m venv av && . av/bin/activate
  pip install kokoro-onnx soundfile numpy torch diffusers transformers accelerate safetensors opencv-python-headless
  curl -LO https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/kokoro-v1.0.onnx
  curl -LO https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/voices-v1.0.bin
Run from godot/:
  python3 tools/story_av.py parse
  python3 tools/story_av.py voice --model <dir with the two Kokoro files> [--only I-1,II-3] [--who roe,quill] [--missing]
      [--engine chatterbox --kinds news,brief]   (pip install chatterbox-tts==0.1.7 torch==2.6.0 torchaudio==2.6.0;
      about 8 s of CPU per second of speech, every line checked by Whisper base.en)
  python3 tools/story_av.py portrait --yunet <face_detection_yunet_2023mar.onnx from OpenCV Zoo> [--who roe] [--keep]
"""
import argparse, json, os, re, subprocess, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(HERE)
SRC = os.path.join(os.path.dirname(PROJ), "story")
SR = 24000
FPS = 25

# --- speakers: Kokoro voice, speed, ffmpeg chain (None = the Cantor's layered graph), display name
RADIO = "highpass=f=300,lowpass=f=3600,acrusher=bits=11:mix=0.2,acompressor=threshold=-20dB:ratio=5"
STUDIO = "highpass=f=110,lowpass=f=9500,acompressor=threshold=-20dB:ratio=3"
COMMS = "highpass=f=240,lowpass=f=6800,acompressor=threshold=-18dB:ratio=4,aecho=0.8:0.5:20:0.15"
PHONE = "highpass=f=380,lowpass=f=3100,acrusher=bits=10:mix=0.25,acompressor=threshold=-22dB:ratio=6"
SPEAKERS = {
    "ROE":      ("am_michael", 0.95, STUDIO, "Halden Roe"),
    "QUILL":    ("af_heart", 1.02, "highpass=f=200,lowpass=f=5200,acompressor=threshold=-20dB:ratio=4", "Marta Quill"),
    "DACE":     ("bm_lewis", 0.92, COMMS, "Marshal Dace"),
    "HARROW":   ("bf_isabella", 1.0, COMMS, "Ilse Harrow"),
    "BRANN":    ("bm_george", 0.9, "asetrate=24000*0.94,aresample=24000,atempo=1.04," + RADIO, "Forgemaster Brann"),
    "VEY":      ("bf_alice", 1.04, RADIO, "Kestrel Vey"),
    "CANTOR":   ("af_nicole", 0.8, None, "The Cantor"),
    "PRISONER": ("am_eric", 0.85, "highpass=f=150,lowpass=f=5000", "Prisoner"),
    "DRILLER":  ("am_adam", 0.95, RADIO, "Driller"),
    "OLD WOMAN": ("bf_emma", 0.82, "asetrate=24000*0.96,aresample=24000,atempo=1.0,highpass=f=150", "Old woman"),
    "MARR":     ("af_sarah", 1.0, RADIO, "Sela Marr"),
    # Campaign II: the Valley Wire's callers, on a phone line into the pirate set
    "SMITH":    ("bm_daniel", 0.95, PHONE, "A smith"),
    "DRIVER":   ("am_fenrir", 1.0, PHONE, "A truck driver"),
    "FARMER":   ("am_puck", 0.95, PHONE, "A farmer"),
    "MECHANIC": ("bf_lily", 1.0, PHONE, "A mechanic"),
    # the newsreel's voice: an old optical soundtrack, narrow and warm, a little saturated
    "NARRATOR": ("am_onyx", 0.9, "highpass=f=160,lowpass=f=5200,acompressor=threshold=-22dB:ratio=4,"
                 "asoftclip=type=tanh,aecho=0.8:0.6:35:0.12", "Narrator"),
}
# the lower third under a speaker's first shot (news and briefings)
ROLES = {"ROE": "Meridian News", "MARR": "Meridian News · with the fleet", "QUILL": "The Valley Wire",
         "DACE": "Marshal of the Directorate", "BRANN": "Forgemaster of the Pact", "CANTOR": "The Choir",
         "SMITH": "On the line · Kettleford", "DRIVER": "On the line · the Ironpine road", "FARMER": "On the line · below the Rise",
         "MECHANIC": "On the line · the Spires"}
# the Cantor: a slow whisper with an octave shadow, a faint drone under it (scripts/voice.gd's Choir, slower)
CANTOR = ("[0:a]asplit=3[a][b][c];"
          "[b]asetrate=24000*0.75,aresample=24000,atempo=1.3333,volume=0.55[bl];"
          "[c]asetrate=24000*1.02,aresample=24000,atempo=0.98,highpass=f=1500,volume=0.3,adelay=12[cl];"
          "[a][bl][cl]amix=inputs=3:normalize=0,chorus=0.6:0.8:18|26:0.35|0.25:0.3|0.4:2|1.3,"
          "aecho=0.8:0.5:60|120:0.2|0.1,lowpass=f=6500[v];"
          "sine=f=55:d={d},volume=0.05[s1];sine=f=82.4:d={d},volume=0.035[s2];"
          "[v][s1][s2]amix=inputs=3:normalize=0:duration=first[o]")
NORM = "loudnorm=I=-18:TP=-2:LRA=7"

# --- portraits: prompt, seed, and where the face is on the 512 image (mouth centre, mouth half width, chin, eye box)
NEG = "cartoon, anime, deformed, blurry, extra fingers, text, watermark, hands, sunglasses, hat, profile view"
PORTRAITS = {
    "roe": {"seed": 11, "prompt": "studio portrait of a male television news anchor, 50 years old, silver side-parted "
            "hair, navy suit and tie, calm confident smile, looking straight into camera, front facing, news studio "
            "background with blue screens, soft key light, photorealistic, 35mm, sharp focus"},
    "quill": {"seed": 21, "blink_seed": 77, "prompt": "portrait of a woman radio journalist, 35 years old, short dark curly hair, headphones "
              "around her neck, worn green field jacket, determined half smile, looking straight into camera, front "
              "facing, cluttered pirate radio room, warm lamp light, photorealistic, 35mm, sharp focus"},
    "dace": {"seed": 31, "prompt": "portrait of a stern military marshal, 60 years old, grey crew cut, clean shaven, "
             "small scar on his cheek, steel grey dress uniform with brass insignia and high collar, cold eyes, looking "
             "straight into camera, front facing, dark command room with blue screens, photorealistic, 35mm, sharp focus"},
    "brann": {"seed": 41, "prompt": "portrait of an old foundry master, 65 years old, short grey stubble, soot on his face, "
              "leather apron over a wool shirt, tired fierce eyes, looking straight into camera, front facing, forge "
              "glow behind him, warm orange light, photorealistic, 35mm, sharp focus"},
    "cantor": {"seed": 51, "prompt": "portrait of a pale woman miner, 30 years old, short dark hair, dust on her skin, "
               "small violet crystals growing on her cheek and temple, calm unblinking stare, looking straight into "
               "camera, front facing, dark mine tunnel lit by violet crystal light, eerie, photorealistic, 35mm"},
}

SEG = re.compile(r"^\*\*(?P<label>[^*]+)\*\*\s*(?:\((?P<meta>.*)\))?\s*$")
EP = re.compile(r"^###\s+(?P<id>[IV]+-\d+)\s+·\s+(?P<title>.+)$")
# a line: "- WHO: words" or "- WHO (tags): words". Tags, comma separated: sign-off (the news's closing line), beat (a
# new beat starts here: a longer pause before it and a new camera), hold (a long pause after it), field (shown over the
# battlefield footage), dead (dead air after it), show: <what> (briefing: the tactical map, revealing land / posts / goals / g1.. / route / all)
LINE = re.compile(r"^-\s+(?P<who>[A-Z][A-Z ]*?)(?:\s+\((?P<tag>[a-z0-9 :,-]+)\))?:\s+(?P<say>.+)$")
KINDS = {"news": "news", "overheard": "news", "briefing": "brief", "the cantor": "brief", "play": "play",
         "twist": "twist", "after": "after", "ending": "ending", "warning": "note", "scenes": "scenes",
         "objectives": "goals", "newsreel": "reel",
         "opening": "reel"}   # a campaign opening's voice-over (II-0, III-0): spoken in a cutscene, keyed like the newsreel
# segments spoken in cutscenes (news, briefing, the prologue's newsreel) number their own lines: <ep>_n01, _b01, _r01.
# Every other line counts on its own (<ep>_01 ...), so rewriting a broadcast never moves a key a mission speaks.
OWN = {"news": "n", "brief": "b", "reel": "r"}


def split_meta(meta):
    """'Meridian News · clock: 06:00 · headline: X · ticker: a · b' or 'Marshal Dace · map: Gull Strand' -> fields.
    The text before the first field is the source; a dot-separated item with no field name of its own continues the
    field before it (the ticker's items, a room caption's parts, a headline's aside)."""
    out = {"src": ""}; cur = None
    for tok in meta.split(" · "):
        m = re.match(r"^(ticker|map|headline|edition|clock|room|op|wire):\s+(.*)$", tok.strip())
        if m:
            cur = m[1]; out[cur] = [m[2].strip()] if cur == "ticker" else m[2].strip(); continue
        if cur is None: out["src"] = (out["src"] + " · " + tok).strip(" ·")
        elif cur == "ticker": out["ticker"].append(tok.strip())
        elif cur == "room": out["room"] += " · " + tok.strip()
        elif cur == "headline": out["aside"] = (out.get("aside", "") + " · " + tok.strip()).strip(" ·")
    return out


def parse():
    camps = []
    for n in (1, 2, 3):
        cur_camp = None; ep = None; seg = None
        for raw in open(os.path.join(SRC, "c%d.md" % n), encoding="utf-8"):
            l = raw.rstrip("\n")
            if l.startswith("## "):
                cur_camp = {"title": l[3:].strip(), "eps": []}; camps.append(cur_camp); continue
            m = EP.match(l)
            if m:
                ep = {"id": m["id"], "title": m["title"].strip(), "place": "", "segs": []}; cur_camp["eps"].append(ep); seg = None
                continue
            if ep is None: continue
            if l.startswith("*") and not l.startswith("**") and not ep["place"]:
                ep["place"] = l.strip("* "); continue
            m = SEG.match(l)
            if m:
                label = m["label"].strip(); low = label.lower()
                kind = "act" if low.startswith("act") else KINDS.get(low, "play")
                seg = {"kind": kind, "label": label, "meta": (m["meta"] or "").strip(), "lines": [], "notes": []}
                seg.update(split_meta(seg["meta"]))
                ep["segs"].append(seg); continue
            if seg is None or not l.startswith("- "): continue
            m = LINE.match(l)
            if m and seg["kind"] != "scenes":
                # keys count the lines in order; a news sign-off ("- ROE (sign-off): ...") has its own key, so adding
                # one never moves the keys after it (missions speak lines by key)
                pre = ep["id"].replace("-", "_").lower()
                own = OWN.get(seg["kind"], "")
                i = sum(1 for s in ep["segs"] for x in s["lines"] if OWN.get(s["kind"], "") == own) + 1
                ln = {"who": m["who"].strip(), "say": m["say"].strip(), "key": "%s_%s%02d" % (pre, own, i)}
                for t in filter(None, (x.strip() for x in (m["tag"] or "").split(","))):
                    if t == "sign-off": ln["end"] = True
                    elif t.startswith("show:"): ln["show"] = t[5:].strip()
                    else: ln[t] = True
                seg["lines"].append(ln)
            else:
                seg["notes"].append(l[2:].strip())
    for c in camps:
        for e in c["eps"]:
            for s in e["segs"]:
                for ln in s["lines"]:
                    assert ln["who"] in SPEAKERS, ln
                    assert len(ln["say"]) <= 64, ln
    out = os.path.join(PROJ, "story", "script.json"); os.makedirs(os.path.dirname(out), exist_ok=True)
    json.dump({"camps": camps, "names": {k: v[3] for k, v in SPEAKERS.items()}, "roles": ROLES}, open(out, "w"), indent=1, ensure_ascii=False)
    print(out, sum(len(e["eps"]) for e in camps), "episodes")


def mouth_track(audio, sr):
    """Opening of the mouth per video frame, 0..9: loudness plus syllable onsets (louder than the local mean)."""
    import numpy as np
    hop = sr // 100
    env = np.array([np.sqrt(np.mean(audio[i*hop:(i+1)*hop]**2) + 1e-9) for i in range(max(1, len(audio)//hop))])
    db = 20*np.log10(env); lo, hi = np.percentile(db, 30), np.percentile(db, 98)
    e = np.convolve(np.clip((db - lo) / (hi - lo + 1e-6), 0, 1), np.ones(3)/3, "same")
    loc = np.convolve(e, np.ones(15)/15, "same")
    s = np.clip(0.45*e + 1.8*(e - loc), 0, 1) * (e > 0.1)
    n = int(len(audio) / sr * FPS) + 1
    o = np.array([s[int(f*100/FPS):int((f+1)*100/FPS)+1].max() if int(f*100/FPS) < len(s) else 0 for f in range(n)])
    o = np.convolve(o, [0.2, 0.6, 0.2], "same"); o[o < 0.1] = 0
    return [int(round(v * 9)) for v in np.nan_to_num(o)]


# Chatterbox (Resemble AI, MIT) speaks with intonation: it clones each speaker's Kokoro voice from a short reference
# and acts the line. Exaggeration per line: grave lines (hold, dead air, the Cantor) more, sign-offs less.
REF_TEXT = ("Good evening. The weather turned cold over the river this week, and the markets closed early. "
            "We spoke to the people who keep the lights on, and they told us what they need.")


def _acting(seg, ln):
    if ln["who"] == "CANTOR" or ln.get("hold") or ln.get("dead"): return 0.72, 0.4
    if ln.get("end"): return 0.45, 0.5
    if ln["say"].rstrip().endswith(("!", "?")): return 0.65, 0.45
    return 0.55, 0.5


class Expressive:
    """Chatterbox on the CPU, each line checked by Whisper (words must match) and redone with another seed if not."""
    def __init__(self, k, tmp):
        import torch, perth
        if perth.PerthImplicitWatermarker is None: perth.PerthImplicitWatermarker = perth.DummyWatermarker
        from chatterbox.tts import ChatterboxTTS
        from transformers import pipeline
        torch.set_num_threads(os.cpu_count() or 4)
        self.torch, self.k, self.tmp, self.refs = torch, k, tmp, {}
        self.m = ChatterboxTTS.from_pretrained(device="cpu")
        self.asr = pipeline("automatic-speech-recognition", model="openai/whisper-base.en", device="cpu")

    def ref(self, who, v, speed):
        if who not in self.refs:
            import soundfile as sf
            audio, sr = self.k.create(REF_TEXT, voice=v, speed=speed, lang="en-us" if v[0] == "a" else "en-gb")
            self.refs[who] = os.path.join(self.tmp, "ref_%s.wav" % re.sub(r"\W", "_", who)); sf.write(self.refs[who], audio, sr)
        return self.refs[who]

    def say(self, seg, ln, v, speed, key):
        import difflib, numpy as np
        ex, cfg = _acting(seg, ln)
        words = lambda t: re.sub(r"[^a-z0-9 ]", "", t.lower().replace("-", " ")).split()
        best = None
        for attempt in range(4):
            self.torch.manual_seed(sum(map(ord, key)) * 7 + attempt)
            wav = self.m.generate(ln["say"].replace("...", ","), audio_prompt_path=self.ref(ln["who"], v, speed),
                                  exaggeration=ex, cfg_weight=cfg)
            audio = wav.squeeze(0).numpy().astype(np.float32)
            heard = self.asr({"raw": audio, "sampling_rate": self.m.sr})["text"]
            q = difflib.SequenceMatcher(None, words(ln["say"]), words(heard)).ratio()
            if best is None or q > best[0]: best = (q, audio)
            if q >= 0.85: break
        if best[0] < 0.85: print("  low match %.2f: %s" % (best[0], key))
        a = best[1]; loud = np.nonzero(np.abs(a) > 0.02 * np.abs(a).max())[0]   # trim the silence round the line
        if len(loud): a = a[max(0, loud[0] - self.m.sr // 25): loud[-1] + self.m.sr // 8]
        return a, self.m.sr


def voice(a):
    import soundfile as sf
    from kokoro_onnx import Kokoro
    k = Kokoro(os.path.join(a.model, "kokoro-v1.0.onnx"), os.path.join(a.model, "voices-v1.0.bin"))
    kinds = set(filter(None, a.kinds.split(",")))
    script = json.load(open(os.path.join(PROJ, "story", "script.json")))
    lp = os.path.join(PROJ, "story", "lipsync.json")
    lips = json.load(open(lp)) if os.path.exists(lp) else {}
    only = set(filter(None, a.only.split(","))); who = set(filter(None, a.who.upper().split(",")))
    out_dir = os.path.join(PROJ, "voice", "story"); os.makedirs(out_dir, exist_ok=True)
    tmp = tempfile.mkdtemp()
    ex = Expressive(k, tmp) if a.engine == "chatterbox" else None
    for c in script["camps"]:
        for e in c["eps"]:
            if only and e["id"] not in only: continue
            for s in e["segs"]:
                if kinds and s["kind"] not in kinds: continue
                for ln in s["lines"]:
                    if who and ln["who"] not in who: continue
                    if a.missing and os.path.exists(os.path.join(out_dir, ln["key"] + ".ogg")): continue
                    if a.after and os.path.exists(os.path.join(out_dir, ln["key"] + ".ogg")) and \
                            os.path.getmtime(os.path.join(out_dir, ln["key"] + ".ogg")) > a.after: continue   # resume a run
                    v, speed, chain, _ = SPEAKERS[ln["who"]]
                    # delivery: a news greeting a touch brisk, a sign-off or a line that should land a touch slower
                    if s["kind"] == "news" and ln is s["lines"][0]: speed *= 1.03
                    if ln.get("end") or ln.get("hold"): speed *= 0.94
                    if ex:
                        audio, sr = ex.say(s, ln, v, SPEAKERS[ln["who"]][1], ln["key"])
                    else:
                        audio, sr = k.create(ln["say"].replace("...", ","), voice=v, speed=speed,
                                             lang="en-us" if v[0] == "a" else "en-gb")
                    raw = os.path.join(tmp, "raw.wav"); sf.write(raw, audio, sr)
                    dst = os.path.join(out_dir, ln["key"] + ".ogg")
                    if chain is None:
                        d = len(audio) / sr + 0.6
                        fx = ["-filter_complex", CANTOR.replace("{d}", "%.2f" % d).replace("[o]", "[m];[m]" + NORM + ",aresample=24000[o]"), "-map", "[o]"]
                    else:
                        fx = ["-af", chain + "," + NORM + ",aresample=24000"]
                    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", raw, *fx, "-ac", "1", "-ar", str(SR),
                                    "-c:a", "libvorbis", "-q:a", "1", dst], check=True)
                    lips[ln["key"]] = {"len": round(len(audio) / sr, 2), "o": "".join(str(x) for x in mouth_track(audio, sr))}
                    print(dst, flush=True)
                    if ex: json.dump(lips, open(lp, "w"), indent=0, sort_keys=True)   # slow engine: keep progress
    json.dump(lips, open(lp, "w"), indent=0, sort_keys=True)


def portrait(a):
    import torch
    from PIL import Image, ImageDraw, ImageFilter
    from diffusers import StableDiffusionPipeline, StableDiffusionInpaintPipeline, DPMSolverMultistepScheduler
    torch.set_num_threads(os.cpu_count() or 4)
    sched = dict(use_karras_sigmas=True, algorithm_type="dpmsolver++", final_sigmas_type="sigma_min")
    out_dir = os.path.join(PROJ, "art", "story"); os.makedirs(out_dir, exist_ok=True)
    who = set(filter(None, a.who.split(",")))
    gen = inp = None
    fp = os.path.join(PROJ, "story", "faces.json")
    faces = json.load(open(fp)) if os.path.exists(fp) else {}
    for name, p in PORTRAITS.items():
        if who and name not in who: continue
        if gen is None:
            gen = StableDiffusionPipeline.from_pretrained("Lykon/dreamshaper-8", torch_dtype=torch.float32, safety_checker=None)
            gen.scheduler = DPMSolverMultistepScheduler.from_config(gen.scheduler.config, **sched)
            inp = StableDiffusionInpaintPipeline.from_pretrained("Lykon/dreamshaper-8-inpainting", torch_dtype=torch.float32, safety_checker=None)
            inp.scheduler = DPMSolverMultistepScheduler.from_config(inp.scheduler.config, **sched)
        path = os.path.join(out_dir, name + ".png")
        if a.keep and os.path.exists(path):
            img = Image.open(path).convert("RGB")
        else:
            img = gen(p["prompt"], negative_prompt=NEG, num_inference_steps=22, guidance_scale=6.5, width=512, height=512,
                      generator=torch.Generator().manual_seed(p["seed"])).images[0]
            img.save(path)
        fc = landmarks(path, a.yunet)
        assert fc, "no face found in " + path
        faces[name] = fc
        e = fc["eyes"]; pad = (e[3] - e[1]) * 0.4   # a little room above and below so the lids can close
        m = Image.new("L", img.size, 0); ImageDraw.Draw(m).ellipse([e[0], e[1] - pad, e[2], e[3] + pad], fill=255)
        bl = inp(prompt=p.get("blink", "photo of a face, eyes closed, blinking, eyelids down, eyelashes"),
                 negative_prompt=NEG + ", open eyes, iris, pupils, eyeballs", image=img,
                 mask_image=m.filter(ImageFilter.GaussianBlur(3)), num_inference_steps=20, guidance_scale=7.5, strength=1.0, generator=torch.Generator().manual_seed(p.get("blink_seed", p["seed"] + 1))).images[0]
        bl.resize(img.size).save(os.path.join(out_dir, name + "_blink.png"))
        print(name)
        json.dump(faces, open(fp, "w"), indent=1)


def landmarks(path, model):
    """Mouth centre (on the darkest row between the lips), mouth half width, chin and an eye box, from YuNet's five
    face points (OpenCV Zoo, MIT; build time only)."""
    import cv2, numpy as np
    im = cv2.imread(path); H, W = im.shape[:2]
    det = cv2.FaceDetectorYN.create(model, "", (W, H), 0.6)
    _, f = det.detect(im)
    if f is None: return None
    f = max(f, key=lambda r: r[2] * r[3])
    x, y, w, h = f[:4]; re_, le, nose, rm, lm = f[4:14].reshape(5, 2)
    mx = int((rm[0] + lm[0]) / 2); my0 = int((rm[1] + lm[1]) / 2); mw = int(abs(lm[0] - rm[0]) / 2)
    g = cv2.cvtColor(im, cv2.COLOR_BGR2GRAY).astype(float)
    my = min(range(my0 - 8, my0 + 9), key=lambda yy: g[yy, mx - mw // 2: mx + mw // 2].mean())
    ew = abs(le[0] - re_[0]); ey = (re_[1] + le[1]) / 2
    eyes = [int(min(re_[0], le[0]) - ew * 0.5), int(ey - ew * 0.2), int(max(re_[0], le[0]) + ew * 0.5), int(ey + ew * 0.2)]
    return {"mouth": [mx, int(my)], "mouth_w": mw, "jaw": int(min(H - 4, y + h * 0.97)), "eyes": eyes}


def pack():
    """story/*.json -> scripts/story_data.gd (constants: a .gd ships in self-update packs, no export filter needed)."""
    d = os.path.join(PROJ, "story")
    rd = lambda n: json.load(open(os.path.join(d, n))) if os.path.exists(os.path.join(d, n)) else {}
    out = ["extends RefCounted", "## Generated by tools/story_av.py from aurite-front/story/*.md. Do not edit by hand.", ""]
    for name, f in (("SCRIPT", "script.json"), ("LIPS", "lipsync.json"), ("FACES", "faces.json")):
        out.append("const %s := %s" % (name, json.dumps(rd(f), ensure_ascii=False, separators=(", ", ": "))))
    open(os.path.join(PROJ, "scripts", "story_data.gd"), "w", encoding="utf-8").write("\n".join(out) + "\n")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("cmd", choices=["parse", "voice", "portrait"])
    ap.add_argument("--model", default="")
    ap.add_argument("--only", default="")
    ap.add_argument("--who", default="")
    ap.add_argument("--engine", default="kokoro", choices=["kokoro", "chatterbox"],
                    help="voice: chatterbox acts the lines (intonation), cloning each speaker's Kokoro voice")
    ap.add_argument("--kinds", default="", help="voice: only these segment kinds (news,brief,play,...)")
    ap.add_argument("--after", type=float, default=0, help="voice: skip lines whose .ogg is newer than this time (resume)")
    ap.add_argument("--missing", action="store_true", help="voice: only lines with no .ogg yet (new lines added to an episode)")
    ap.add_argument("--keep", action="store_true", help="portrait: keep existing images, redo only the blink frames")
    ap.add_argument("--yunet", default="face_detection_yunet_2023mar.onnx", help="OpenCV Zoo face detector (portrait)")
    a = ap.parse_args()
    {"parse": lambda: parse(), "voice": lambda: voice(a), "portrait": lambda: portrait(a)}[a.cmd]()
    pack()
