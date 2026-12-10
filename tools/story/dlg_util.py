"""Dialogue helpers shared by the interact lane's story builders.

keep_splits: the story lane splits over-long lines in two at a sentence end (same speaker, French split at the
same point). When a builder regenerates a file, a line whose text is unchanged keeps that split.
split_long: any line still over the box's comfortable length is split the same way (at the sentence end
nearest the middle, the French at the same sentence index).
"""
import re

EN_MAX = 170
FR_MAX = 190
_END = re.compile("[.!?…][\"»”']?(?=\\s+[^\\s»])")


def _sentences(t):
    parts, start = [], 0
    for m in _END.finditer(t):
        parts.append(t[start:m.end()].strip())
        start = m.end()
    parts.append(t[start:].strip())
    return [p for p in parts if p]


def keep_splits(new, old):
    """new/old: {id: {"mode", "lines": [{"who", "en", "fr"}]}}. Returns new with old's splits where the text matches."""
    for k, v in new.items():
        o = old.get(k)
        if not o:
            continue
        ol = o.get("lines", [])
        out, i = [], 0
        for ln in v.get("lines", []):
            # try to match ln against 1..3 consecutive old lines by the same speaker
            done = False
            for n in (2, 3):
                seg = ol[i:i + n] if i + n <= len(ol) else None
                if not seg or any(s.get("who") != ln.get("who") for s in seg):
                    continue
                if " ".join(s["en"] for s in seg) == ln["en"] and " ".join(s["fr"] for s in seg) == ln["fr"]:
                    out.extend(dict(s) for s in seg)
                    i += n
                    done = True
                    break
            if not done:
                out.append(ln)
                if i < len(ol) and ol[i].get("en") == ln.get("en"):
                    i += 1
                else:
                    # resync: find this line further on
                    for j in range(i, len(ol)):
                        if ol[j].get("en", "").startswith(ln.get("en", "")[:20]):
                            i = j + 1
                            break
        v["lines"] = out
    return new


def split_long(d, en_max=EN_MAX, fr_max=FR_MAX):
    for k, v in d.items():
        out = []
        for ln in v.get("lines", []):
            if len(ln["en"]) <= en_max and len(ln["fr"]) <= fr_max:
                out.append(ln)
                continue
            se, sf = _sentences(ln["en"]), _sentences(ln["fr"])
            if len(se) < 2 or len(se) != len(sf):
                out.append(ln)
                continue
            total = len(ln["en"])
            best, cut = None, 1
            acc = 0
            for i in range(1, len(se)):
                acc += len(se[i - 1]) + 1
                score = abs(acc - total / 2)
                if best is None or score < best:
                    best, cut = score, i
            out.append({"who": ln["who"], "en": " ".join(se[:cut]), "fr": " ".join(sf[:cut])})
            out.append({"who": ln["who"], "en": " ".join(se[cut:]), "fr": " ".join(sf[cut:])})
        v["lines"] = out
    return d
