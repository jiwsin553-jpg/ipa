"""Import the 4th edition of TACO (NEPA/UNICAMP, 2011) with pdfplumber."""

import argparse
import json
import re
from pathlib import Path

import pdfplumber


MACROS = {"kcal": 430, "protein": 494, "fat": 532, "carbs": 612, "fiber": 648}
MICROS = {
    "Manganês (mg)": 148, "Fósforo (mg)": 200, "Ferro (mg)": 240, "Sódio (mg)": 281,
    "Potássio (mg)": 331, "Cobre (mg)": 373, "Zinco (mg)": 407, "Retinol (µg)": 445,
    "Vitamina A RE (µg)": 482, "Vitamina A RAE (µg)": 520, "Tiamina (mg)": 563,
    "Riboflavina (mg)": 611, "Piridoxina (mg)": 664, "Niacina (mg)": 708, "Vitamina C (mg)": 752,
}
NUMBER = re.compile(r"^\d+(?:,\d+)?$")


def lines(page):
    words = sorted(page.extract_words(y_tolerance=2), key=lambda word: word["top"])
    rows = []
    for word in words:
        if not rows or word["top"] - rows[-1][0]["top"] > 2.2:
            rows.append([])
        rows[-1].append(word)
    for row in rows:
        yield [(word["text"], (word["x0"] + word["x1"]) / 2)
               for word in sorted(row, key=lambda word: word["x0"])]


def value(row, center, tolerance=13):
    cells = [(abs(x - center), text) for text, x in row if abs(x - center) <= tolerance]
    if not cells:
        return None
    text = min(cells)[1]
    return float(text.replace(",", ".")) if NUMBER.fullmatch(text) else None


def food_number(row):
    text, x = row[0]
    return int(text) if text.isdigit() and 75 < x < 110 and 0 < int(text) <= 597 else None


def import_foods(pdf):
    foods = {}
    category = ""
    for first_page, second_page in zip(pdf.pages[28:68:2], pdf.pages[29:68:2]):
        page_items = {}
        for row in lines(first_page):
            number = food_number(row)
            if number is None:
                if row[0][1] < 126 and row[-1][1] < 365 and len(row) > 1:
                    heading = " ".join(text for text, _ in row)
                    if not heading.startswith(("Tabela", "Número", "Alimento", "continua", "conclus")):
                        category = heading
                continue
            name = " ".join(text for text, x in row[1:] if x < 375)
            if number == 472:
                name = "Cana, aguardente"
            if not name:
                continue
            nutrients = {key: v for key, x in MACROS.items() if (v := value(row, x)) is not None}
            if "kcal" not in nutrients:
                continue
            minerals = {key: v for key, x in {"Cálcio (mg)": 716, "Magnésio (mg)": 752}.items()
                        if (v := value(row, x)) is not None}
            assert number not in foods, number
            page_items[number] = foods[number] = {
                "id": f"taco-{number}", "name": name, "category": category, "basis": "g",
                "nutrients": nutrients, "portions": [], "source": "TACO · NEPA/UNICAMP",
                "updated": "2011", "micronutrients": minerals,
            }
        for row in lines(second_page):
            item = page_items.get(food_number(row))
            if item:
                for key, center in MICROS.items():
                    v = value(row, center)
                    if v is not None:
                        if key == "Sódio (mg)":
                            item["nutrients"]["sodium"] = v
                        item["micronutrients"][key] = v

    for page in pdf.pages[70:100:2]:
        for row in lines(page):
            item = foods.get(food_number(row))
            saturated = value(row, 401)
            if item and saturated is not None:
                item["nutrients"]["saturatedFat"] = saturated

    assert foods[3]["nutrients"]["kcal"] == 128
    assert foods[7]["nutrients"]["fiber"] == 9.1
    assert foods[1]["micronutrients"]["Fósforo (mg)"] == 106
    assert foods[472]["nutrients"]["kcal"] == 216
    assert set(range(1, 598)) - foods.keys() == {450, 457, 458, 516, 517, 591}
    return list(foods.values())


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("pdf", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    with pdfplumber.open(args.pdf) as pdf:
        foods = import_foods(pdf)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(foods, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
    print(f"{len(foods)} alimentos importados.")


if __name__ == "__main__":
    main()
