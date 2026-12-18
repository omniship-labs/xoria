from lbkit import *
O = OUT_L + "/"
WISP = (S*0.72, S*0.26, 0.7, (250, 252, 255, 255), (160, 172, 196, 255), "happy")
MIST = (S*0.72, S*0.27, 1.0, (242, 246, 252, 255), (150, 160, 182, 255), "squint")
NIMB = (S*0.72, S*0.27, 1.05, (176, 182, 198, 255), (90, 96, 112, 255), "pout")
board(("PW_TIE", 0.5, 0.55, 0.7, 0.005), "log_x", WISP, "stopwatch", "stopwatch", O + "fewest_moves_beginner.png")
board(("PW_SLANT", 0.48, 0.5, 0.95, 0.005), "log_o", MIST, "stopwatch", "stopwatch", O + "fewest_moves_casual.png", fog=((214, 220, 228), 150))
board(("CF", 0.6, 0.45, 0.8, 0.005), "slate_x", NIMB, "stopwatch", "stopwatch", O + "fewest_moves_strong.png")
print("ok")
