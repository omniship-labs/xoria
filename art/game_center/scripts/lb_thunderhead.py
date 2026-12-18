from lbkit import *
O = OUT_L + "/"
TH = (S*0.72, S*0.28, 1.15, (66, 70, 90, 255), (30, 32, 44, 255), "dazed")
STORM = ("PW_SLANT", 0.48, 0.5, 0.95, 0.005, "storm")
board(STORM, "log_x", TH, "stars", "star", O + "wins_expert.png", fog=((60, 66, 86), 170))
board(STORM, "log_x", TH, "calendar", "weekly", O + "wins_expert.weekly.png", fog=((60, 66, 86), 170))
board(STORM, "log_x", TH, "stopwatch", "stopwatch", O + "fewest_moves_expert.png", fog=((60, 66, 86), 170))
print("ok")
