from lbkit import *
O = OUT_L + "/"
WISP = (S*0.72, S*0.26, 0.7, (250, 252, 255, 255), (160, 172, 196, 255), "happy", 0.9)
MIST = (S*0.72, S*0.27, 1.0, (242, 246, 252, 255), (150, 160, 182, 255), "squint", 0.75)
NIMB = (S*0.72, S*0.27, 1.05, (176, 182, 198, 255), (90, 96, 112, 255), "pout", 0.6)
board(("PW_TIE", 0.5, 0.55, 0.7, 0.005), "log_x", WISP, "meter", "percent", O + "win_rate_beginner.png")
board(("PW_SLANT", 0.48, 0.5, 0.95, 0.005), "log_o", MIST, "meter", "percent", O + "win_rate_casual.png", fog=((214, 220, 228), 150))
board(("CF", 0.6, 0.45, 0.8, 0.005), "slate_x", NIMB, "meter", "percent", O + "win_rate_strong.png")
print("ok")
