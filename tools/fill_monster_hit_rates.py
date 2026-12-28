#!/usr/bin/env python3
"""Fill missing monster hit rates without reserializing YAML (stdlib only)."""
from decimal import Decimal, ROUND_HALF_UP, localcontext
from pathlib import Path
import re

CONFIG = Path(__file__).resolve().parents[1] / "server/configs/monsters.yaml"
OPENMU_LEVELS = {1: 2, 2: 4, 3: 6, 4: 9, 5: 12, 6: 14, 7: 17, 8: 19}
MARKER = "# Hit-rate fit (tools/fill_monster_hit_rates.py):\n"


def half_up(value):
    return int(value.quantize(Decimal("1"), rounding=ROUND_HALF_UP))


def entries(text):
    starts = list(re.finditer(r"^  - id: .+$", text, re.MULTILINE))
    for index, match in enumerate(starts):
        end = starts[index + 1].start() if index + 1 < len(starts) else len(text)
        block = text[match.start():end]
        fields = dict(re.findall(r"^    (\w+): ([^\n#]+)", block, re.MULTILINE))
        yield match.start(), end, fields


def main():
    text = CONFIG.read_text()
    rows = list(entries(text))
    by_tpl = {int(fields["tplId"]): fields for _, _, fields in rows}
    denominator = sum(level**2 for level in OPENMU_LEVELS.values())
    with localcontext() as ctx:
        ctx.prec = 40
        coefficients = [
            (Decimal(sum(int(by_tpl[tpl][field]) * level
                         for tpl, level in OPENMU_LEVELS.items())) / denominator)
            .quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)
            for field in ("attackRate", "defenseRate")
        ]
        k_a, k_d = coefficients
        training = [fields for _, _, fields in rows
                    if "level" in fields and "damageMax" in fields]
        c = (Decimal(sum(int(m["damageMax"]) * int(m["level"]) for m in training))
             / sum(int(m["level"])**2 for m in training))
        # Insert lines only; retain every original field, comment, and its order.
        for start, end, fields in reversed(rows):
            present = [key in fields for key in ("attackRate", "defenseRate")]
            if all(present):
                continue
            if any(present):
                raise ValueError(f"Partial rate pair: tplId {fields['tplId']}")
            tpl = int(fields["tplId"])
            if tpl in (26, 27) and "damageMax" not in fields:
                ar, dr = 0, 0
            else:
                level = (int(fields["level"]) if "level" in fields else
                         max(1, half_up(Decimal(fields["damageMax"]) / c)))
                ar, dr = half_up(k_a * level), half_up(k_d * level)
            block = text[start:end]
            lines = block.splitlines(keepends=True)
            position = next(i + 1 for i, line in enumerate(lines)
                            if line.startswith("    tplId:"))
            lines[position:position] = [f"    attackRate: {ar}\n", f"    defenseRate: {dr}\n"]
            text = text[:start] + "".join(lines) + text[end:]
        if not text.startswith(MARKER):
            text = (MARKER
                    + f"# tplId 1-8 unchanged; origin LS on OpenMU levels: kA={k_a}, kD={k_d}.\n"
                    + f"# Missing rates = half-up(k * level); c={c:.12f} (damageMax ~ c * level).\n"
                    + "# c uses all explicit level+damageMax rows; absent level uses max(1, half-up(damageMax/c))\n"
                    + "# only for rates (no level added). Gate/crystal without damageMax retain 0/0.\n"
                    + text)
        CONFIG.write_text(text)
        print(f"kA={k_a}, kD={k_d}, c={c}; c training rows={len(training)}")


if __name__ == "__main__":
    main()
