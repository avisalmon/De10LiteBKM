"""Snake's pictures -> the Verilog sprite table, the palette and a preview picture.

    python assets/make_sprites.py        (from projects/snake)

Our own pixel art: eight fruits, the bonus star, a heart and an empty heart (the lives), the smiling sun of the
score bar and the snake's head (looking, blinking, dizzy). Every picture is 16 x 16 with 16 colours; each character
below is one pixel and names its colour.
Writes:
  src/snake_sprites.sv       snake_sprite_rom (slot, row -> 16 pixels of 4 bits) and snake_palette (4 bits -> RGB)
  assets/sprites_preview.png every picture, magnified on the grass colour, to check by eye
"""
from pathlib import Path

HERE = Path(__file__).resolve().parent.parent

# ---------------------------------------------------------------- the palette: character -> (index, 12-bit RGB)
PALETTE = [(".", None,  "transparent"), ("k", 0x212, "outline"),   ("r", 0xE23, "red"),      ("R", 0xA12, "dark red"),
           ("o", 0xF82, "orange"),      ("O", 0xC51, "dark orange"), ("y", 0xFE3, "yellow"), ("Y", 0xFFA, "pale yellow"),
           ("g", 0x4C3, "green"),       ("G", 0x282, "dark green"), ("b", 0x952, "brown"),   ("p", 0x93C, "purple"),
           ("P", 0xC7E, "light purple"), ("i", 0xF9B, "pink"),      ("w", 0xFFF, "white"),   ("l", 0xBE4, "lime")]
INDEX = {ch: n for n, (ch, _, _) in enumerate(PALETTE)}

# ---------------------------------------------------------------- the art, rows top to bottom; slot = position
SPRITES = [
    ("apple", [
        "................",
        ".........k.kk...",
        "........kbkggk..",
        ".......kbggggk..",
        "....kkkkbggkk...",
        "..kkrrrrrrrrkk..",
        ".krrrwrrrrrrrrk.",
        ".krrwwrrrrrrrrk.",
        "krrrwrrrrrrrrrrk",
        "krrrrrrrrrrrrRRk",
        "krrrrrrrrrrrRRRk",
        ".krrrrrrrrRRRRk.",
        ".krrrrrrRRRRRRk.",
        "..krrrrRRRRRRk..",
        "...kkRRRRRRkk...",
        ".....kkkkkk....."]),
    ("banana", [
        "................",
        "..............k.",
        ".............kbk",
        ".k..........kbbk",
        "kbk........kyybk",
        "kbbk.....kkyyyk.",
        "kbyykk.kkyyyyOk.",
        "kOyyyykYYyyyyOk.",
        ".kyyyyYYyyyyOk..",
        ".kOyyyyyyyyOk...",
        "..kOyyyyyyOOk...",
        "..kOOOyyOOOk....",
        "...kkOOOOkk.....",
        ".....kkkk.......",
        "................",
        "................"]),
    ("cherries", [
        "..........kk....",
        ".........kggkk..",
        "........kGggggk.",
        ".......kGkGkkk..",
        "......kGkkGk....",
        "......kGk.kGk...",
        ".....kGk..kGk...",
        "....kkGk.kkkk...",
        "...krrk.krrrrk..",
        "..krrrrkrwrrrrk.",
        ".krrwrrrrrrrrRk.",
        ".krrrrrRrrrrRRk.",
        ".krrrrRRkrrRRk..",
        "..krrRRk.kkkk...",
        "...kkkk.........",
        "................"]),
    ("orange", [
        "..........kk....",
        ".........kggk...",
        ".......kkgggk...",
        ".....kkogggk....",
        "....kooooook....",
        "...kooooooook...",
        "..koooYooooook..",
        "..kooYoooooOok..",
        ".koooooooooooOk.",
        ".koooooooOooOOk.",
        "..kooooooooOOk..",
        "..kooooOooOOOk..",
        "...koooooOOOk...",
        "....koooOOOk....",
        ".....kkOOkk.....",
        ".......kk......."]),
    ("strawberry", [
        "................",
        ".......kk.......",
        "....kkkgGkkk....",
        "...kggkggkggk...",
        "...kggggggggk...",
        "..krrggggggrrk..",
        "..krrrrrrrrrrk..",
        ".krrrrrrYrrrrrk.",
        "..krrYrrrrrYrk..",
        "..krrrrrrrrrRk..",
        "...krrrrYrRRk...",
        "....krYrrRYk....",
        ".....krrRRk.....",
        "......kRYk......",
        ".......kk.......",
        "................"]),
    ("grapes", [
        "................",
        "........kkkk....",
        ".......kbgggk...",
        "...kkk.kbggkk...",
        "..kpppkppkpppk..",
        ".kpPpppPpkpPpk..",
        ".kpppkpppkpppk..",
        "..kpkppkkppkk...",
        "...kpPpppPpk....",
        "...kpppkpppk....",
        "....kpkppkk.....",
        ".....kpPppk.....",
        ".....kpppk......",
        ".....kppkk......",
        "......kk........",
        "................"]),
    ("pear", [
        ".........k......",
        "........kbkk....",
        ".......kbgggk...",
        "......kkbgkk....",
        ".....kllllk.....",
        "....kllllllk....",
        "....kllYlllk....",
        "....kllllllk....",
        "...kllYlllllk...",
        "...kllYlllllk...",
        "...kllllllllk...",
        "...kllllllggk...",
        "...klllllgggk...",
        "....kllggggk....",
        ".....kggggk.....",
        "......kkkk......"]),
    ("watermelon", [
        "................",
        "................",
        "................",
        "................",
        ".kkkkkkkkkkkkkk.",
        "kGlrrrrrrrrrrlGk",
        "kGlrrrrrrrrrrlGk",
        ".kGrrkrrrrrkrGk.",
        ".kGlrrrrkrrrlGk.",
        "..kGlrrrrrrlGk..",
        "...kGGlklkGGk...",
        "....kkGGGGkk....",
        "......kkkk......",
        "................",
        "................",
        "................"]),
    ("star", [
        "................",
        ".......kk.......",
        "......kyyk......",
        "......kyyk......",
        "......kyyk......",
        ".kkkkkyyyykkkkk.",
        "kyyyyyyyyyyyyyyk",
        ".kyyyyyyyyyyyyk.",
        "..kkyykyykyykk..",
        "....kyyyyyyk....",
        "....kiykkoik....",
        "...kyyyoooook...",
        "...kyookkoook...",
        "...kokk..kkok...",
        "....k......k....",
        "................"]),
    ("heart", [
        "................",
        "................",
        "....kkk..kkk....",
        "...krrrkkrrrk...",
        "..krrrrrrrrrrk..",
        ".krrwwrrrrrrrrk.",
        ".krrwrrrrrrrrrk.",
        ".krrrrrrrrrrrRk.",
        "..krrrrrrrrrRk..",
        "...krrrrrrRRk...",
        "....krrrRRRk....",
        ".....krRRRk.....",
        "......kRRk......",
        ".......kk.......",
        "................",
        "................"]),
    ("heart_empty", [
        "................",
        "................",
        "....kkk..kkk....",
        "...k...kk...k...",
        "..k..........k..",
        ".k............k.",
        ".k............k.",
        ".k............k.",
        "..k..........k..",
        "...k........k...",
        "....k......k....",
        ".....k....k.....",
        "......k..k......",
        ".......kk.......",
        "................",
        "................"]),
    ("sun", [
        ".....k....k.....",
        "....kok..kok....",
        "....kookkook....",
        ".....kkyykk.....",
        ".kk.kyyyyyyk.kk.",
        "kookyyyyyyyykook",
        ".kokyykyykyykok.",
        "..kyyykyykyyyk..",
        "..kyyyyyyyyyok..",
        ".kokyiyyyyiokok.",
        "kookyykyykookook",
        ".kk.kyykkook.kk.",
        ".....kkyokk.....",
        "....kookkook....",
        "....kok..kok....",
        ".....k....k....."]),
    # the snake's head, facing right (the screen turns it): the round head is columns 0..13, centred one pixel behind
    # the picture's centre; the tongue ('r', shown only when it flicks) is columns 14..15
    ("head", [
        "................",
        "....kkkkkk......",
        "..kkyyykkkkk....",
        ".kyyyykwwwwkk...",
        "kyYYyykwwkkkyk..",
        "kyYyyykwwkkkyk..",
        "kyyyyyykkkkyyk.r",
        "kyyyyyyyyyyyykr.",
        "kyyyyyyyyyyyykr.",
        "kyyyyyykkkkyyk.r",
        "kyyyyykwwkkkyk..",
        "kyyyyykwwkkkyk..",
        ".kyyyykwwwwkk...",
        "..kkyyykkkkk....",
        "....kkkkkk......",
        "................"]),
    ("head_blink", [
        "................",
        "....kkkkkk......",
        "..kkyyyyyykk....",
        ".kyyyyyyyyyyk...",
        "kyYYyyyyyyyyyk..",
        "kyYyyykkkkkyyk..",
        "kyyyyyyyyyyyyk.r",
        "kyyyyyyyyyyyykr.",
        "kyyyyyyyyyyyykr.",
        "kyyyyyyyyyyyyk.r",
        "kyyyyykkkkkyyk..",
        "kyyyyyyyyyyyyk..",
        ".kyyyyyyyyyyk...",
        "..kkyyyyyykk....",
        "....kkkkkk......",
        "................"]),
    ("head_oops", [
        "................",
        "....kkkkkk......",
        "..kkyyyyyykk....",
        ".kyyyykyykyyk...",
        "kyYYyyykkyyyyk..",
        "kyYyyyykkyyyyk..",
        "kyyyyykyykyyyk..",
        "kyyyyyyyyyyyyk..",
        "kyyyyyyyyyyyyk..",
        "kyyyyykyykyyyk..",
        "kyyyyyykkyyyyk..",
        "kyyyyyykkyyyyk..",
        ".kyyyykyykyyk...",
        "..kkyyyyyykk....",
        "....kkkkkk......",
        "................"]),
]
SLOTS = {name: n for n, (name, _) in enumerate(SPRITES)}
FRUITS = ["apple", "banana", "cherries", "orange", "strawberry", "grapes", "pear", "watermelon"]


# ---------------------------------------------------------------- checks and conversion
def check(name, img):
    assert len(img) == 16, f"{name}: {len(img)} rows, want 16"
    for r in img:
        assert len(r) == 16 and set(r) <= set(INDEX), f"{name}: bad row '{r}'"


for _name, _img in SPRITES:
    check(_name, _img)
assert len(SPRITES) <= 16 and [SLOTS[f] for f in FRUITS] == list(range(8)), "fruits are slots 0..7"
assert (SLOTS["star"], SLOTS["heart"], SLOTS["heart_empty"], SLOTS["sun"]) == (8, 9, 10, 11), "the logic expects these"
assert (SLOTS["head"], SLOTS["head_blink"], SLOTS["head_oops"]) == (12, 13, 14), "the screen expects these"


def word(row):
    """16 pixels -> 64 bits: pixel c (c = 0 the leftmost) is bits [4c+3:4c], its palette index."""
    return sum(INDEX[ch] << (4 * c) for c, ch in enumerate(row))


def build_sv():
    out = ["// GENERATED by assets/make_sprites.py: do not edit (edit the art there and run it again).",
           "// Our own pixel art, 16 x 16, 16 colours. Every row: pixel c (0 = the leftmost) is bits [4c+3:4c], a palette",
           "// index; index 0 is transparent.",
           "// ***********************************************", "",
           "// The pictures: " + ", ".join(f"{n} {name}" for n, (name, _) in enumerate(SPRITES)) + ".",
           "module snake_sprite_rom (",
           "\tinput\twire\t[3:0]\t\tslot,",
           "\tinput\twire\t[3:0]\t\trow,",
           "\toutput\tlogic\t[63:0]\t\tbits",
           "\t);",
           "always_comb",
           "\tcase ({slot, row})"]
    for n, (name, img) in enumerate(SPRITES):
        for r, line in enumerate(img):
            out.append(f"\t\t8'd{(n << 4) | r}: bits = 64'h{word(line):016X};\t// {line}" + (f"  {name}" if r == 0 else ""))
    out += ["\t\tdefault: bits = '0;", "\tendcase", "endmodule", "",
            "// The 16 colours (12-bit RGB, 4 bits each); index 0 is transparent and never drawn.",
            "module snake_palette (",
            "\tinput\twire\t[3:0]\t\tidx,",
            "\toutput\tlogic\t[11:0]\t\trgb",
            "\t);",
            "always_comb",
            "\tcase (idx)"]
    for n, (ch, rgb, name) in enumerate(PALETTE):
        out.append(f"\t\t4'd{n}: rgb = 12'h{rgb or 0:03X};\t// '{ch}' {name}")
    out += ["\t\tdefault: rgb = 12'h000;", "\tendcase", "endmodule", ""]
    return "\n".join(out)


def preview(path):
    from PIL import Image, ImageDraw
    s, cell = 6, 18
    im = Image.new("RGB", (len(SPRITES) * cell * s, (cell + 3) * s), (0x88, 0xDD, 0x55))
    d = ImageDraw.Draw(im)
    for n, (name, img) in enumerate(SPRITES):
        x0 = (n * cell + 1) * s
        for r, line in enumerate(img):
            for c, ch in enumerate(line):
                rgb = PALETTE[INDEX[ch]][1]
                if rgb is not None:
                    col = tuple(((rgb >> sh) & 15) * 17 for sh in (8, 4, 0))
                    d.rectangle([x0 + c * s, (r + 1) * s, x0 + c * s + s - 1, (r + 1) * s + s - 1], fill=col)
        d.text((x0, (cell + 0.5) * s), f"{n} {name}", fill=(0x22, 0x33, 0x22))
    im.save(path)


if __name__ == "__main__":
    (HERE / "src").mkdir(exist_ok=True)
    (HERE / "src" / "snake_sprites.sv").write_text(build_sv(), encoding="utf-8", newline="\n")
    preview(HERE / "assets" / "sprites_preview.png")
    print("wrote src/snake_sprites.sv and assets/sprites_preview.png")
