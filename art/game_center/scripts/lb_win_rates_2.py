from lbkit import *
O = OUT_L + "/"
TH = (S*0.72, S*0.28, 1.15, (66, 70, 90, 255), (30, 32, 44, 255), "dazed", 0.35)
MIR = (S*0.72, S*0.27, 1.0, (98, 100, 116, 255), (50, 50, 64, 255), "mirrow", 0.5)
STORM = ("PW_SLANT", 0.48, 0.5, 0.95, 0.005, "storm")
board(STORM, "log_x", TH, "meter", "percent", O + "win_rate_expert.png", fog=((60, 66, 86), 170))
board(("SR", 0.36, 0.42, 0.62, 0.005), "ice_o", MIR, "meter", "percent", O + "win_rate_mirrow.png", fog=((214, 224, 238), 90))
board(("SR", 0.36, 0.42, 0.62, 0.005), "ice_o", MIR, "stopwatch", "stopwatch", O + "fewest_moves_mirrow.png", fog=((214, 224, 238), 90))
print("ok")
