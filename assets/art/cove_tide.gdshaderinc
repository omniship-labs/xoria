// The pirate cove's tide: the water creeps up the beaches and back over a
// couple of minutes. It only rises from the water's rest level (0 at low
// tide), so the troughs of the swell never drop below the floating island's
// top, and the rafts keep their decks clear at high tide.
const float COVE_TIDE_RANGE = 0.05;   // metres, low to high
const float COVE_TIDE_PERIOD = 120.0; // seconds, low to low

float cove_tide(float time) {
	return COVE_TIDE_RANGE * (0.5 - 0.5 * cos(6.2831853 * time / COVE_TIDE_PERIOD));
}
