extends "res://werk_art.gd"

# Free practice keeps the training grounds but omits the lesson boards.
func board(_s: float, _side: float, _caption: String, _wide = 1.6, _h = 1.0, _color = NAVY, _ink = IVORY):
    pass

func sign_text(word: String, x, y, z, h, w, c = IVORY):
    if word.is_valid_int() or word.replace(" ", "") in ["SYNCRO","EXPERIENCE","SYNCROEXPERIENCE","4×4"]:
        super.sign_text(word, x, y, z, h, w, c)

func signs():
    direction_board(road.GATE_START - 6.0, -1.0)
    direction_board(road.GATE_START + road.GATE_STEP - 6.0, 1.0)
    p._emit(self)
