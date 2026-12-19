"""Build the labelled two-row contact sheet from the six previews."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent
IDS = ("op_olive", "op_tan", "op_grey", "drifter_hoodie", "drifter_tracksuit", "drifter_workwear")


def main():
    sheet = Image.new("RGB", (1787, 966), "#151819")
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.load_default(size=20)
    for i, name in enumerate(IDS):
        x, y = 8 + i % 3 * 593, 8 + i // 3 * 479
        draw.text((x+10, y+7), name, "#e1dbc7", font)
        with Image.open(ROOT / name / f"{name}_preview.png") as preview:
            sheet.paste(preview.resize((585,428), Image.Resampling.LANCZOS), (x,y+40))
    sheet.save(ROOT / "outfits-batch2.jpg", quality=96, subsampling=0)


if __name__ == "__main__":
    main()
